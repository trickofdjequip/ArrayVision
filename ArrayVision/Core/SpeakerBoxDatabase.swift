import Foundation

struct SpeakerBoxSize {
    var width: Double
    var height: Double
    var depth: Double
}

enum SpeakerBoxDatabase {
    /// Approximate physical dimensions (width, height, depth) in metres.
    /// The 3D view is a schematic aid; exact CAD meshes are not stored in
    /// either project format.
    static func size(for rawModel: String) -> SpeakerBoxSize {
        let model = normalize(rawModel)

        if model.hasPrefix("K2") { return .init(width: 1.16, height: 0.35, depth: 0.60) }
        if model.hasPrefix("K1") { return .init(width: 1.16, height: 0.40, depth: 0.60) }
        if model.hasPrefix("K3") { return .init(width: 1.00, height: 0.35, depth: 0.55) }
        if model.hasPrefix("KARA") { return .init(width: 0.60, height: 0.20, depth: 0.38) }
        if model.hasPrefix("KIVA") { return .init(width: 0.50, height: 0.16, depth: 0.32) }
        if model.hasPrefix("SYVA") { return .init(width: 1.30, height: 0.25, depth: 0.50) }
        if model.hasPrefix("SB28") { return .init(width: 1.20, height: 0.50, depth: 0.90) }
        if model.hasPrefix("KS28") { return .init(width: 1.20, height: 0.60, depth: 0.90) }
        if model.hasPrefix("SB18") { return .init(width: 0.70, height: 0.50, depth: 0.70) }
        if model.hasPrefix("KS21") { return .init(width: 0.70, height: 0.60, depth: 0.80) }

        if model.hasPrefix("J8") { return .init(width: 0.79, height: 0.31, depth: 0.45) }
        if model.hasPrefix("J12") { return .init(width: 0.79, height: 0.42, depth: 0.45) }
        if model.contains("JSUB") || model.contains("J-SUB") {
            return .init(width: 0.79, height: 0.60, depth: 0.60)
        }
        if model.hasPrefix("V8") { return .init(width: 0.70, height: 0.25, depth: 0.45) }
        if model.hasPrefix("V12") { return .init(width: 0.70, height: 0.35, depth: 0.45) }
        if model.contains("VSUB") || model.contains("V-SUB") {
            return .init(width: 0.70, height: 0.60, depth: 0.75)
        }
        if model.hasPrefix("Q7") { return .init(width: 0.55, height: 0.22, depth: 0.35) }
        if model.hasPrefix("Q10") { return .init(width: 0.55, height: 0.30, depth: 0.38) }
        if model.contains("QSUB") || model.contains("Q-SUB") {
            return .init(width: 0.55, height: 0.40, depth: 0.55)
        }
        if model.hasPrefix("M4") { return .init(width: 0.45, height: 0.30, depth: 0.35) }
        if model.hasPrefix("M6") { return .init(width: 0.50, height: 0.32, depth: 0.38) }
        if model.hasPrefix("E8") { return .init(width: 0.45, height: 0.25, depth: 0.32) }
        if model.hasPrefix("E12") { return .init(width: 0.60, height: 0.30, depth: 0.40) }
        if model.hasPrefix("X8") { return .init(width: 0.50, height: 0.25, depth: 0.35) }
        if model.hasPrefix("X12") { return .init(width: 0.60, height: 0.32, depth: 0.40) }
        if model.contains("USM100") { return .init(width: 0.50, height: 0.30, depth: 0.40) }
        if model.hasPrefix("B22") { return .init(width: 0.70, height: 0.60, depth: 0.80) }
        if model.hasPrefix("B28") { return .init(width: 1.20, height: 0.55, depth: 0.90) }

        return .init(width: 0.60, height: 0.32, depth: 0.42)
    }

    static func isSubwoofer(_ rawModel: String) -> Bool {
        let model = normalize(rawModel)
        return model.contains("SUB") || model.hasPrefix("SB") || model.hasPrefix("KS") ||
            model.hasPrefix("B2") || model.hasPrefix("B22") || model.hasPrefix("B28")
    }

    private static func normalize(_ model: String) -> String {
        model.uppercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
    }
}
