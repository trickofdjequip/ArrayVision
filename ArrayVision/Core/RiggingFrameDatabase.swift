import Foundation

enum RiggingPartStyle {
    case bumper
    case bar
}

enum RiggingGeometryKind {
    /// L-Acoustics П-shaped flying bumper: front/rear crossbars + side arms.
    case lacousticsBumper
    /// Plain box (pickup bar, rigging bar, plate bracket).
    case box
    /// d&b audiotechnik A-frame: full-width front bar, tapered side rails,
    /// narrower rear bar and an inner crossbar.
    case dnbAFrame
}

struct RiggingPartSize {
    var width: Double
    var height: Double
    var depth: Double
    var style: RiggingPartStyle = .bar
    var geometry: RiggingGeometryKind = .box
    /// Placement in the rigging stack's local frame: origin at the cabinet
    /// front/top (or front/bottom for a base frame), +Y up, -Z backwards.
    var offsetX: Double = 0
    var offsetY: Double = 0
    var offsetZ: Double = 0
    /// L-Acoustics bumper layout.
    var armWidth: Double = 0.055
    var frontBarDepth: Double = 0.08
    var rearBarDepth: Double = 0.06
    var rearWidth: Double? = nil
    var frontOverhang: Double = 0
    /// d&b A-frame layout (metres).
    var frameRearWidth: Double? = nil
    var frameArmWidth: Double? = nil
    var innerBarWidth: Double? = nil
    var innerBarDepth: Double? = nil
    var innerBarHeight: Double? = nil
    /// Distance of the inner crossbar's centre behind the frame front.
    var innerBarOffset: Double? = nil
    /// `_Inv` frames are mounted with the bumper shifted back over the pickup
    /// bar; the offset is applied while building the geometry.
    var inverted: Bool = false
}

/// Verified flying-frame and bar dimensions. L-Acoustics values come from the
/// decrypted Soundvision `rigging_element_types.xml` /
/// `rigging_element_renderer_types.xml`; d&b dimensions from the rigging
/// manuals and the Pyro/CSK DXF top plates. Frames are drawn as simple beams
/// and bars above the top cabinet (CAD meshes are not embedded).
enum RiggingFrameDatabase {
    static func parts(for rigging: RiggingInfo) -> [RiggingPartSize] {
        let raw = (rigging.frameModel ?? "") + " " + (rigging.frameName ?? "")
        let model = normalize(raw)
        let barModel = rigging.barModel ?? ""
        let barNormalized = normalize(barModel)
        let count = max(1, rigging.barCount ?? 1)
        // `_Inv`/`...Inv` is also parsed by SoundvisionParser into
        // `rigging.inverted`, but infer it from a raw model string too so
        // direct `parts(for:)` calls match the parser.
        let inverted = rigging.inverted || model.hasSuffix("INV")

        // d&b flying frames (ArrayCalc FlyingFrames table).
        if let frames = dnbFrames(model: model) {
            return frames
        }

        if var base = lacousticsBase(model: model, rigging: rigging) {
            // A standalone bar model (RIGBAR, LIFT) is already complete.
            guard base.style == .bumper else { return [base] }
            var result = [base]
            let wantsBar = (rigging.barCount ?? 0) > 0 || !barNormalized.isEmpty ||
                model.contains("MBAR") || model.contains("K2BAR") || model.contains("K3BAR") ||
                (model.contains("MBUMP") && model.contains("HOLE"))
            var resolvedBar = ""
            if wantsBar {
                resolvedBar = resolvedBarName(barModel: barModel,
                                              normalized: barNormalized,
                                              frameModel: rigging.frameModel ?? "",
                                              model: model)
                let hole = normalizedHole(rigging.hole, model: model)
                if let parts = barParts(forFrameModel: model,
                                        barName: resolvedBar,
                                        count: rigging.barCount ?? inferredBarCount(model: model) ?? 1,
                                        inverted: inverted,
                                        hole: hole) {
                    result.append(contentsOf: parts)
                }
            }
            // Soundvision keeps the bumper at the array front for `_Inv`
            // models; the pickup bar carries the config translation instead.
            // K1 is the exception: its inverted frame is shifted forward and
            // its internal crossbars are mirrored.
            if inverted && model.contains("K1BUMP") {
                base.inverted = true
                base.offsetZ = 0.5835
                result[0] = base
            }
            return result
        }

        // Standalone bar without a separate frame (for example K2-BAR only).
        if !barNormalized.isEmpty {
            let resolved = resolvedBarName(barModel: barModel,
                                           normalized: barNormalized,
                                           frameModel: rigging.frameModel ?? "",
                                           model: model)
            return barParts(forFrameModel: "", barName: resolved, count: count,
                            inverted: inverted,
                            hole: normalizedHole(rigging.hole, model: model)) ?? []
        }

        // Direct model match for bar models (A15-RIGBAR, LIFT, ...).
        if let candidate = rigidBarModel(model: model) {
            return [candidate]
        }
        return []
    }

    /// Parts for a single Soundvision `rigging_element` entry from
    /// `RiggingInfo.elements` (secondary bumpers, pull-backs, extra bars).
    static func parts(for element: RiggingElementInfo) -> [RiggingPartSize] {
        let model = element.frameModel ?? element.model
        guard !model.isEmpty || element.barModel != nil else { return [] }
        return parts(for: RiggingInfo(frameModel: model.isEmpty ? nil : model,
                                      hole: element.hole,
                                      framePosition: element.framePosition,
                                      inverted: element.inverted,
                                      barModel: element.barModel,
                                      barCount: element.barCount))
    }

    /// Vertical thickness of the base frame of a Soundvision rigging element.
    /// Kept for callers that only need the frame plate height.
    static func frameHeight(forModel model: String) -> Double {
        let normalized = normalize(model)
        if let frames = dnbFrames(model: normalized) {
            return frames.map(\.height).max() ?? 0
        }
        if let base = lacousticsBase(model: normalized, rigging: RiggingInfo(frameModel: model)) {
            return base.height
        }
        if let bar = rigidBarModel(model: normalized) {
            return bar.height
        }
        return 0
    }

    /// Total vertical stack height of a rigging element including mounted
    /// pickup bars (`max(offsetY + height)` over all parts). Used both by the
    /// Soundvision parser for inter-cabinet/leading gaps and by the 3D view
    /// for the frame base offset so the drawn stack and lifted cabinet agree.
    static func stackHeight(forModel model: String) -> Double {
        let parts = parts(for: RiggingInfo(frameModel: model))
        return stackHeight(forParts: parts)
    }

    static func stackHeight(for rigging: RiggingInfo) -> Double {
        stackHeight(forParts: parts(for: rigging))
    }

    static func stackHeight(forParts parts: [RiggingPartSize]) -> Double {
        parts.map { $0.offsetY + $0.height }.max() ?? 0
    }

    // MARK: - L-Acoustics frames

    private static func lacousticsBase(model: String, rigging: RiggingInfo) -> RiggingPartSize? {
        // Order matters: longer/more specific family names first.
        // dV-BUMP2 contains "BUMP2", so it must be checked before BUMP2.
        if model.contains("DVBUMP2") {
            return bumper(width: 0.693, height: 0.073, depth: 0.541,
                          arm: 0.05, front: 0.06, rear: 0.06)
        }
        if model.contains("DVBUMP") {
            return bumper(width: 1.062, height: 0.081, depth: 0.608,
                          arm: 0.05, front: 0.06, rear: 0.06)
        }
        if model.contains("K3IBUMP") {
            return bumper(width: 0.9128, height: 0.08, depth: 0.52,
                          arm: 0.04, front: 0.06, rear: 0.06)
        }
        if model.contains("K3BUMP") {
            return bumper(width: 0.94, height: 0.115, depth: 0.52,
                          arm: 0.047, front: 0.09, rear: 0.09,
                          offsetZ: 0.00687)
        }
        if model.contains("K2BUMP") {
            return bumper(width: 1.34, height: 0.115, depth: 0.52,
                          arm: 0.047, front: 0.09, rear: 0.09)
        }
        if model.contains("K1BUMP") {
            return bumper(width: 1.327, height: 0.283, depth: 1.266,
                          arm: 0.05, front: 0.14, rear: 0.14,
                          offsetZ: 0.14)
        }
        if model.contains("MBUMPI") {
            let option = optionIndex(model)
            let depth: Double
            switch option {
            case 3: depth = 0.7445
            case 4: depth = 0.796
            case 5: depth = 0.8475
            case 6: depth = 0.899
            case 7: depth = 0.9505
            default: depth = 0.693
            }
            let height = (option >= 2 ? 0.16 : 0.08)
            return bumper(width: 0.706, height: height, depth: depth,
                          arm: 0.05, front: 0.06, rear: 0.06)
        }
        if model.contains("MBUMP") {
            return bumper(width: 0.749, height: 0.08, depth: 0.70,
                          arm: 0.07, front: 0.093, rear: 0.093)
        }
        if model.contains("KARAIIIBUMP") || model.contains("KARAIIBUMP") {
            // KARA IIi bumper (KARAIIi-BUMP).
            return bumper(width: 0.707, height: 0.08, depth: 0.70,
                          arm: 0.025, front: 0.05, rear: 0.05)
        }
        if model.contains("A10IBUMP") {
            return bumper(width: 0.575, height: 0.051, depth: 0.445,
                          arm: 0.05, front: 0.06, rear: 0.06, overhang: 0.03)
        }
        if model.contains("A10BUMP") {
            return bumper(width: 0.554, height: 0.050, depth: 0.500,
                          arm: 0.05, front: 0.06, rear: 0.06, overhang: 0.03)
        }
        if model.contains("A15IBUMP") {
            return bumper(width: 0.7576, height: 0.077, depth: 0.600,
                          arm: 0.05, front: 0.06, rear: 0.06, overhang: 0.03)
        }
        if model.contains("A15BUMP") {
            return bumper(width: 0.750, height: 0.077, depth: 0.600,
                          arm: 0.05, front: 0.06, rear: 0.06, overhang: 0.03)
        }
        if model.contains("A10IRIGBAR") {
            return boxPart(width: 0.607, height: 0.291, depth: 0.010, style: .bar)
        }
        if model.contains("A10RIGBAR") {
            return boxPart(width: 0.566, height: 0.089, depth: 0.018, style: .bar)
        }
        if model.contains("A15IRIGBAR") {
            return boxPart(width: 0.790, height: 0.291, depth: 0.500, style: .bar)
        }
        if model.contains("A15RIGBAR") {
            return boxPart(width: 0.750, height: 0.089, depth: 0.018, style: .bar)
        }
        if model.contains("K2RIGBAR") {
            return boxPart(width: 1.314, height: 0.3475, depth: 0.1994, style: .bar)
        }
        if model.contains("K3IRIGBAR") {
            return boxPart(width: 0.944, height: 0.301, depth: 0.05, style: .bar)
        }
        if model.contains("K3RIGBAR") {
            return boxPart(width: 0.925, height: 0.3502, depth: 0.4, style: .bar)
        }
        if model.contains("KARAIIIRIGBAR") {
            return boxPart(width: 0.74, height: 0.21, depth: 0.05, style: .bar)
        }
        if model.contains("KS21OUTRIG") {
            return bumper(width: 0.762, height: 0.055, depth: 0.900,
                          arm: 0.06, front: 0.06, rear: 0.06)
        }
        if model.contains("K2JACKKS21CHARIOT") {
            return bumper(width: 0.840, height: 0.220, depth: 0.712,
                          arm: 0.07, front: 0.08, rear: 0.08)
        }
        if model.contains("R1048") || model.contains("L2BUMP") {
            return bumper(width: 0.8486, height: 0.100, depth: 0.535,
                          arm: 0.07, front: 0.06, rear: 0.06)
        }
        if model.contains("R1014") || model.contains("L2BAR") {
            // R1014 (L2 pickup bar) spans y -0.081...0.135 in its own
            // renderer; in the L2 cluster it sits 0.1117 above the cabinet
            // top, i.e. 0.0307...0.2461 above the array anchor (Korti DXF).
            return RiggingPartSize(width: 0.065, height: 0.2154, depth: 1.014,
                                   style: .bar, geometry: .box,
                                   offsetX: 0, offsetY: 0.0307, offsetZ: 0.022)
        }
        if model.contains("KIVABUMP") {
            // Legacy KIVA bumper; not present in the current Soundvision
            // resource, retained from the earlier table.
            return bumper(width: 0.525, height: 0.100, depth: 0.400,
                          arm: 0.05, front: 0.06, rear: 0.06)
        }
        if model.contains("KS28BUMP") {
            // KS28-BUMP sits 0.30 m behind the front plane (FOMO DXF
            // 2_KS28_1: Y -399.9..-299.4 mm).
            return boxPart(width: 1.34, height: 0.075, depth: 0.10,
                           style: .bumper, offsetZ: -0.30)
        }
        if model.contains("KBUMP") {
            return bumper(width: 0.866, height: 0.100, depth: 1.000,
                          arm: 0.04, front: 0.10, rear: 0.10,
                          offsetZ: 0.007)
        }
        if model.contains("BUMP2") {
            return bumper(width: 1.262, height: 0.140, depth: 1.100,
                          arm: 0.04, front: 0.04, rear: 0.04,
                          offsetZ: 0.145)
        }
        if model.contains("BUMPSUB") {
            return boxPart(width: 1.42, height: 0.14, depth: 0.04, style: .bumper)
        }
        if model.contains("BUMP31ARCS") {
            return bumper(width: 0.49406, height: 0.103, depth: 0.71595,
                          arm: 0.03, front: 0.04, rear: 0.04)
        }
        if model.contains("BUMP32ARCS") {
            return bumper(width: 0.92914, height: 0.103, depth: 0.68604,
                          arm: 0.03, front: 0.04, rear: 0.04)
        }
        if model.contains("ARCBUMP") {
            return bumper(width: 0.768, height: 0.062, depth: 0.645,
                          arm: 0.038, front: 0.04, rear: 0.04,
                          offsetZ: 0.0015)
        }
        if model.contains("WIFOBUMP") {
            return boxPart(width: 0.733, height: 0.1025, depth: 0.42, style: .bumper)
        }
        if model.contains("FIXBRACKET") || model.contains("TILTBRACKET") || model.contains("ATILT") {
            let width: Double
            let depth: Double
            if model.contains("A15I") || model.contains("KS21I") {
                width = 0.878; depth = 0.444
            } else if model.contains("A10I") {
                width = 0.695; depth = 0.292
            } else if model.contains("KARAIII") {
                width = 0.828; depth = 0.3755
            } else {
                width = 0; depth = 0
            }
            if width > 0 {
                return boxPart(width: width, height: 0.075, depth: depth, style: .bar)
            }
        }
        if model.contains("LIFT") {
            return liftBar(model: model)
        }
        return nil
    }

    private static func liftBar(model: String) -> RiggingPartSize? {
        // A10/A15 LIFT bars. Dimensions from the Soundvision resource; the
        // multi-cabinet variants are wider brackets.
        let table: [String: (Double, Double, Double)] = [
            "A10LIFT": (0.025, 0.139, 0.475),
            "A10ILIFT": (0.025, 0.139, 0.475),
            "A15LIFT": (0.025, 0.139, 0.629),
            "A15ILIFT": (0.025, 0.139, 0.629)
        ]
        if let entry = table[model] {
            return boxPart(width: entry.0, height: entry.1, depth: entry.2, style: .bar)
        }
        // Other LIFT variants are wider multi-element bars; use the family
        // height/depth if an exact row is not listed.
        if model.contains("LIFT") {
            let height = 0.139
            let depth = model.contains("A15") ? 0.629 : 0.475
            let width: Double
            if model.contains("4FOCUS") { width = 1.285 }
            else if model.contains("4WIDE") { width = 1.188 }
            else if model.contains("3FOCUS") { width = 0.862 }
            else if model.contains("3WIDE") { width = 0.840 }
            else if model.contains("2FOCUS") { width = model.contains("A10I") ? 0.356 : 0.444 }
            else if model.contains("2WIDE") { width = 0.435 }
            else { width = 0.4 }
            return boxPart(width: width, height: height, depth: depth, style: .bar)
        }
        return nil
    }

    private static func rigidBarModel(model: String) -> RiggingPartSize? {
        // Models that are themselves a bar/bracket, not a bumper with an
        // optional pickup bar. Standalone pickup bars use the same heights
        // and depths as the mounted versions.
        if model.contains("K2BAR") {
            return boxPart(width: 0.065, height: 0.1345, depth: 1.254, style: .bar)
        }
        if model.contains("K3BAR") {
            return boxPart(width: 0.065, height: 0.123, depth: 1.014, style: .bar)
        }
        if model.contains("MBAR") {
            // `M-BARInv` / `M-BARiInv` contain the `MBARI` prefix too.
            let base = model.replacingOccurrences(of: "INV", with: "")
            let isI = base.contains("MBARI")
            return boxPart(width: 0.024, height: isI ? 0.0752 : 0.0732,
                           depth: 0.954, style: .bar)
        }
        if model.contains("A15IRIGBAR") {
            return boxPart(width: 0.790, height: 0.291, depth: 0.500, style: .bar)
        }
        if model.contains("A15RIGBAR") {
            return boxPart(width: 0.750, height: 0.089, depth: 0.018, style: .bar)
        }
        if model.contains("A10IRIGBAR") {
            return boxPart(width: 0.607, height: 0.291, depth: 0.010, style: .bar)
        }
        if model.contains("A10RIGBAR") {
            return boxPart(width: 0.566, height: 0.089, depth: 0.018, style: .bar)
        }
        if model.contains("K2RIGBAR") {
            return boxPart(width: 1.314, height: 0.3475, depth: 0.1994, style: .bar)
        }
        if model.contains("K3IRIGBAR") {
            return boxPart(width: 0.944, height: 0.301, depth: 0.05, style: .bar)
        }
        if model.contains("K3RIGBAR") {
            return boxPart(width: 0.925, height: 0.3502, depth: 0.4, style: .bar)
        }
        if model.contains("KARAIIIRIGBAR") {
            return boxPart(width: 0.74, height: 0.21, depth: 0.05, style: .bar)
        }
        if model.contains("L2BAR") {
            return boxPart(width: 0.065, height: 0.1345, depth: 1.014, style: .bar)
        }
        return nil
    }

    // MARK: - L-Acoustics bars

    private static func resolvedBarName(barModel: String, normalized: String,
                                        frameModel: String, model: String) -> String {
        if !barModel.isEmpty { return barModel }
        // `MBARInv` contains the `MBARI` prefix; strip the inversion suffix
        // before deciding between the i-series bar and the regular M-BAR.
        let normalizedBase = normalized.replacingOccurrences(of: "INV", with: "")
        let modelBase = model.replacingOccurrences(of: "INV", with: "")
        if normalized.contains("K2BAR") { return "K2-BAR" }
        if normalized.contains("K3BAR") { return "K3-BAR" }
        if normalizedBase.contains("MBARI") { return "M-BARi" }
        if normalized.contains("MBAR") { return "M-BAR" }
        if model.contains("K2BAR") { return "K2-BAR" }
        if model.contains("K3BAR") { return "K3-BAR" }
        if modelBase.contains("MBARI") { return "M-BARi" }
        if model.contains("MBAR") { return "M-BAR" }
        if model.contains("MBUMP") && model.contains("HOLE") { return "M-BAR" }
        if model.contains("L2BAR") || model.contains("R1014") { return "L2-BAR" }
        return barModel
    }

    private static func inferredBarCount(model: String) -> Int? {
        // Composite names such as "2xK2-BAR" or "2M-BAR" in a raw model.
        if model.contains("2X") || model.contains("2M-BAR") || model.contains("2MBAR") {
            return 2
        }
        if model.contains("1X") { return 1 }
        return nil
    }

    private static func normalizedHole(_ hole: String?, model: String) -> String {
        if let hole {
            let value = hole.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if value == "A" || value == "B" { return value }
            if value.hasPrefix("HOLE") {
                let suffix = String(value.dropFirst(4))
                if suffix == "A" || suffix == "B" { return suffix }
            }
        }
        if model.contains("HOLEB") { return "B" }
        if model.contains("HOLEA") { return "A" }
        return "A"
    }

    private static func barParts(forFrameModel model: String, barName: String,
                                 count: Int, inverted: Bool, hole: String) -> [RiggingPartSize]? {
        let bar = normalize(barName)
        // `M-BARInv` also starts with `MBARI`; ignore the inversion suffix
        // when classifying the i-series bar.
        let barBase = bar.replacingOccurrences(of: "INV", with: "")
        let frameIsK2 = model.contains("K2BUMP")
        let frameIsK3 = model.contains("K3BUMP") || model.contains("K3IBUMP")
        let frameIsM = model.contains("MBUMP") && !model.contains("MBUMPI")
        let frameIsA15 = model.contains("A15BUMP")
        let frameIsKARAIIi = model.contains("KARAIIIBUMP") || model.contains("KARAIIBUMP")
        let frameIsL2 = model.contains("R1048") || model.contains("L2BUMP") || model.contains("L2BAR")

        if bar.contains("K2BAR") || (frameIsK2 && bar.isEmpty) {
            // K2-BAR is a 65 mm wide pickup beam above the bumper. The bumper
            // stays at the array front; the bar carries the config translation
            // (HoleA normal/Inv +0.1495/+0.6145, HoleB +0.1195/+0.5845).
            let offsetZ: Double
            if hole == "B" {
                offsetZ = inverted ? 0.5845 : 0.1195
            } else {
                offsetZ = inverted ? 0.6145 : 0.1495
            }
            var parts: [RiggingPartSize] = []
            if count >= 2 {
                for sign in [-1.0, 1.0] {
                    parts.append(barPart(width: 0.065, height: 0.1345, depth: 1.254,
                                         offsetX: sign * 0.652, offsetY: 0.1335,
                                         offsetZ: offsetZ, inverted: inverted))
                }
            } else {
                parts.append(barPart(width: 0.065, height: 0.1345, depth: 1.254,
                                     offsetX: 0, offsetY: 0.1035,
                                     offsetZ: offsetZ, inverted: inverted))
            }
            return parts
        }
        if bar.contains("K3BAR") || (frameIsK3 && bar.isEmpty) {
            let offsetZ: Double
            if hole == "B" {
                offsetZ = inverted ? 0.59137 : 0.12637
            } else {
                offsetZ = inverted ? 0.62137 : 0.15637
            }
            var parts: [RiggingPartSize] = []
            for index in 0..<max(1, count) {
                parts.append(barPart(width: 0.065, height: 0.123, depth: 1.014,
                                     offsetX: 0, offsetY: 0.115 + Double(index) * 0.029,
                                     offsetZ: offsetZ, inverted: inverted))
            }
            return parts
        }
        if frameIsA15 || (bar.contains("MBAR") && model.contains("A15")) {
            // A15/A15i MBAR: 24 mm pickup strip above the bumper. The normal
            // bar sits at +0.064..-0.890; the Inv variant moves it forward
            // (+0.290..-0.664) per Soundvision renderer bounds. A15i uses
            // 0.0752 high M-BARi (checked before the generic 0.0732 M-BAR).
            let isI = model.contains("A15I") || barBase.contains("MBARI")
            let offsetZ: Double = inverted ? 0.290 : 0.064
            return [barPart(width: 0.024, height: isI ? 0.0752 : 0.0732, depth: 0.954,
                            offsetX: 0, offsetY: isI ? 0.08 : 0.079,
                            offsetZ: offsetZ, inverted: false)]
        }
        if barBase.contains("MBARI") || frameIsKARAIIi {
            // KARAIIi-BUMP+MBARi / standalone M-BARi.
            return [barPart(width: 0.024, height: 0.0752, depth: 0.954,
                            offsetX: 0, offsetY: 0.08,
                            offsetZ: 0, inverted: inverted)]
        }
        if frameIsM || bar.contains("MBAR") {
            // M-BUMP + M-BAR: bar translation HoleA normal/Inv
            // +0.028125/+0.254, HoleB 0.0/+0.22591.
            let offsetZ: Double
            if hole == "B" {
                offsetZ = inverted ? 0.22591 : 0.0
            } else {
                offsetZ = inverted ? 0.254 : 0.028125
            }
            var parts: [RiggingPartSize] = []
            if count >= 2 {
                for sign in [-1.0, 1.0] {
                    parts.append(barPart(width: 0.024, height: 0.0732, depth: 0.954,
                                         offsetX: sign * 0.3315, offsetY: 0.0805,
                                         offsetZ: offsetZ, inverted: inverted))
                }
            } else {
                parts.append(barPart(width: 0.024, height: 0.0732, depth: 0.954,
                                     offsetX: 0, offsetY: 0.0805,
                                     offsetZ: offsetZ, inverted: inverted))
            }
            return parts
        }
        if frameIsL2 || bar.contains("L2BAR") || bar.contains("R1014") {
            // Soundvision L2 bar (R1014 + R1048): the pickup beam is 215 mm
            // tall and reaches down over the bumper front — DXF Korti
            // `2_L2_Left`: local Y 0.0307...0.2461, Z +0.022...-0.992.
            return [barPart(width: 0.065, height: 0.2154, depth: 1.014,
                            offsetX: 0, offsetY: 0.0307,
                            offsetZ: 0.022, inverted: inverted)]
        }
        if !bar.isEmpty {
            // Generic pickup bar fallback.
            return [barPart(width: 0.04, height: 0.08, depth: 0.8,
                            offsetX: 0, offsetY: 0.08,
                            offsetZ: 0, inverted: inverted)]
        }
        return nil
    }

    // MARK: - d&b A-frames

    private static func dnbFrames(model: String) -> [RiggingPartSize]? {
        // J Z5300: DXF plan A-shape. front bar 1058 wide, side rails 36.5 mm
        // tapering to a 491 mm rear bar, inner crossbar 985 × 40 × 70.
        if model.contains("JFLYING") || model.contains("Z5300") {
            return [aFrame(width: 1.058, height: 0.120, depth: 1.066,
                           rearWidth: 0.491, armWidth: 0.0365,
                           frontBarDepth: 0.052, rearBarDepth: 0.050,
                           inner: (0.985, 0.040, 0.070, 0.45))]
        }
        // V Z5380: width/height match the DXF top plate; depth kept at
        // 0.762 (DXF 0.782) — the manual's 1263 mm is a different envelope
        // convention and remains unresolved. Other parameters are estimates.
        if model.contains("VFLYING") || model.contains("Z5380") {
            return [aFrame(width: 0.684, height: 0.080, depth: 0.762,
                           rearWidth: 0.330, armWidth: 0.032,
                           frontBarDepth: 0.045, rearBarDepth: 0.040,
                           inner: (0.620, 0.035, 0.050, 0.33))]
        }
        // T Z5370: official 540 W × 456.5 D × 90 H (previous code had W/D swapped).
        if model.contains("TFLYING") || model.contains("Z5370") {
            return [aFrame(width: 0.540, height: 0.090, depth: 0.4565,
                           rearWidth: 0.280, armWidth: 0.030,
                           frontBarDepth: 0.040, rearBarDepth: 0.035,
                           inner: (0.490, 0.030, 0.050, 0.21))]
        }
        // Q Z5159: verified GUF DXF rectangular ladder frame (3 longitudinal
        // plates + 6 crossbars), not an A-frame. Overall 0.604 × 0.080 × 0.674.
        if model.contains("QFLYING") || model.contains("Z5159") {
            return qLadderFrame()
        }
        // Y Z5390: estimated envelope.
        if model.contains("YFLYING") || model.contains("Z5390") {
            return [aFrame(width: 0.608, height: 0.070, depth: 0.792,
                           rearWidth: 0.310, armWidth: 0.030,
                           frontBarDepth: 0.040, rearBarDepth: 0.035,
                           inner: (0.550, 0.030, 0.045, 0.33))]
        }
        // KSL Z5721/Z5722: estimated envelope.
        if model.contains("KSLFLYING") || model.contains("Z5722") || model.contains("Z5721") {
            return [aFrame(width: 0.950, height: 0.121, depth: 0.582,
                           rearWidth: 0.440, armWidth: 0.040,
                           frontBarDepth: 0.050, rearBarDepth: 0.045,
                           inner: (0.860, 0.040, 0.060, 0.25))]
        }
        return nil
    }

    /// d&b Q flying frame from the NSK EXPO GUF DXF: three full-depth
    /// longitudinal plates (x −0.3005 / 0 / +0.3005) plus six 0.296 × 0.040 ×
    /// 0.040 crossbars at x ±0.152, y 0.048..0.008 and three depths.
    private static func qLadderFrame() -> [RiggingPartSize] {
        var parts: [RiggingPartSize] = []
        // Longitudinal plates: width, height, depth, x, y, z-front.
        parts.append(boxPart(width: 0.003, height: 0.080, depth: 0.674,
                             style: .bumper, offsetX: -0.3005))
        parts.append(boxPart(width: 0.008, height: 0.080, depth: 0.674,
                             style: .bumper, offsetX: 0))
        parts.append(boxPart(width: 0.003, height: 0.080, depth: 0.674,
                             style: .bumper, offsetX: 0.3005))
        // Six crossbars: front/middle/rear × left/right.
        for depthOffset in [-0.028, -0.325, -0.615] {
            for x in [-0.152, 0.152] {
                parts.append(boxPart(width: 0.296, height: 0.040, depth: 0.040,
                                     style: .bumper, offsetX: x,
                                     offsetY: 0.008, offsetZ: depthOffset))
            }
        }
        return parts
    }

    // MARK: - Builders

    private static func bumper(width: Double, height: Double, depth: Double,
                               arm: Double, front: Double, rear: Double,
                               overhang: Double = 0,
                               offsetZ: Double = 0) -> RiggingPartSize {
        RiggingPartSize(width: width, height: height, depth: depth,
                        style: .bumper, geometry: .lacousticsBumper,
                        offsetZ: offsetZ,
                        armWidth: arm, frontBarDepth: front, rearBarDepth: rear,
                        frontOverhang: overhang)
    }

    private static func boxPart(width: Double, height: Double, depth: Double,
                                style: RiggingPartStyle,
                                offsetX: Double = 0,
                                offsetY: Double = 0,
                                offsetZ: Double = 0) -> RiggingPartSize {
        RiggingPartSize(width: width, height: height, depth: depth,
                        style: style, geometry: .box,
                        offsetX: offsetX, offsetY: offsetY, offsetZ: offsetZ)
    }

    private static func barPart(width: Double, height: Double, depth: Double,
                                offsetX: Double, offsetY: Double, offsetZ: Double,
                                inverted: Bool) -> RiggingPartSize {
        RiggingPartSize(width: width, height: height, depth: depth,
                        style: .bar, geometry: .box,
                        offsetX: offsetX, offsetY: offsetY, offsetZ: offsetZ,
                        inverted: inverted)
    }

    private static func aFrame(width: Double, height: Double, depth: Double,
                               rearWidth: Double, armWidth: Double,
                               frontBarDepth: Double, rearBarDepth: Double,
                               inner: (width: Double, depth: Double, height: Double, offset: Double)) -> RiggingPartSize {
        RiggingPartSize(width: width, height: height, depth: depth,
                        style: .bumper, geometry: .dnbAFrame,
                        armWidth: armWidth, frontBarDepth: frontBarDepth,
                        rearBarDepth: rearBarDepth, rearWidth: rearWidth,
                        frameRearWidth: rearWidth, frameArmWidth: armWidth,
                        innerBarWidth: inner.width, innerBarDepth: inner.depth,
                        innerBarHeight: inner.height, innerBarOffset: inner.offset)
    }

    private static func optionIndex(_ model: String) -> Int {
        guard let range = model.range(of: "OPTION") else { return 0 }
        let suffix = model[range.upperBound...]
        return Int(suffix.prefix { $0.isNumber }) ?? 0
    }

    private static func normalize(_ value: String) -> String {
        value.uppercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "+", with: "")
    }
}
