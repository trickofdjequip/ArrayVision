import Foundation

enum RiggingPartStyle {
    case bumper
    case bar
}

struct RiggingPartSize {
    var width: Double
    var height: Double
    var depth: Double
    var style: RiggingPartStyle = .bar
}

/// Simplified flying-frame and bar dimensions from L-Acoustics CAD drawings.
/// Frames are drawn as flat beams above the top cabinet; CAD meshes are not used.
enum RiggingFrameDatabase {
    static func parts(for rigging: RiggingInfo) -> [RiggingPartSize] {
        let raw = (rigging.frameModel ?? "") + " " + (rigging.frameName ?? "")
        let model = normalize(raw)

        if model.contains("K2BUMP") {
            var parts = [RiggingPartSize(width: 1.339, height: 0.115, depth: 0.520, style: .bumper)]
            if (rigging.barCount ?? 0) > 0 || model.contains("K2BAR") {
                parts.append(RiggingPartSize(width: 1.254, height: 0.078, depth: 0.215, style: .bar))
            }
            return parts
        }
        if model.contains("K1BUMP") {
            return [RiggingPartSize(width: 1.327, height: 0.158, depth: 0.580, style: .bumper)]
        }
        if model.contains("MBUMP") {
            var parts = [RiggingPartSize(width: 0.700, height: 0.080, depth: 0.750, style: .bumper)]
            if (rigging.barCount ?? 0) > 0 || model.contains("MBAR") {
                parts.append(RiggingPartSize(width: 0.954, height: 0.060, depth: 0.112, style: .bar))
            }
            return parts
        }
        if model.contains("A10BUMP") {
            return [RiggingPartSize(width: 0.501, height: 0.050, depth: 0.445, style: .bumper)]
        }
        if model.contains("A15BUMP") {
            return [RiggingPartSize(width: 0.700, height: 0.050, depth: 0.500, style: .bumper)]
        }
        if model.contains("A10RIGBAR") || model.contains("A15RIGBAR") {
            return [RiggingPartSize(width: 0.501, height: 0.050, depth: 0.100, style: .bar)]
        }
        if model.contains("L2BUMP") {
            return [RiggingPartSize(width: 0.850, height: 0.120, depth: 0.560, style: .bumper)]
        }
        if model.contains("L2BAR") {
            return [RiggingPartSize(width: 0.850, height: 0.080, depth: 0.120, style: .bar)]
        }
        if model.contains("K3BUMP") {
            return [RiggingPartSize(width: 0.950, height: 0.120, depth: 0.450, style: .bumper)]
        }
        if model.contains("KIVABUMP") {
            return [RiggingPartSize(width: 0.525, height: 0.100, depth: 0.400, style: .bumper)]
        }
        if model.contains("KS28BUMP") {
            return [RiggingPartSize(width: 1.340, height: 0.120, depth: 0.400, style: .bumper)]
        }
        if model.contains("KBUMP") {
            return [RiggingPartSize(width: 1.100, height: 0.120, depth: 0.500, style: .bumper)]
        }
        if model.contains("BUMP2") {
            return [RiggingPartSize(width: 1.250, height: 0.120, depth: 0.550, style: .bumper)]
        }
        // d&b flying frames (verified dimensions from d&b rigging manuals).
        if model.contains("JFLYING") || model.contains("Z5300") {
            return [RiggingPartSize(width: 1.058, height: 0.120, depth: 1.066, style: .bumper)]
        }
        if model.contains("VFLYING") || model.contains("Z5380") {
            return [RiggingPartSize(width: 0.684, height: 0.080, depth: 0.762, style: .bumper)]
        }
        if model.contains("YFLYING") || model.contains("Z5390") {
            return [RiggingPartSize(width: 0.608, height: 0.070, depth: 0.792, style: .bumper)]
        }
        if model.contains("KSLFLYING") || model.contains("Z5722") {
            return [RiggingPartSize(width: 0.950, height: 0.121, depth: 0.582, style: .bumper)]
        }
        if model.contains("TFLYING") || model.contains("Z5370") {
            return [RiggingPartSize(width: 0.457, height: 0.090, depth: 0.540, style: .bumper)]
        }
        if model.contains("QFLYING") || model.contains("Z5159") {
            return [RiggingPartSize(width: 0.603, height: 0.080, depth: 0.685, style: .bumper)]
        }
        return []
    }

    private static func normalize(_ value: String) -> String {
        value.uppercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "+", with: "")
    }
}
