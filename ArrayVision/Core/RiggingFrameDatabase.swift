import Foundation

struct RiggingPartSize {
    var width: Double
    var height: Double
    var depth: Double
}

/// Simplified flying-frame and bar dimensions from L-Acoustics CAD drawings.
/// Frames are drawn as flat beams above the top cabinet; CAD meshes are not used.
enum RiggingFrameDatabase {
    static func parts(for rigging: RiggingInfo) -> [RiggingPartSize] {
        let raw = (rigging.frameModel ?? "") + " " + (rigging.frameName ?? "")
        let model = normalize(raw)

        if model.contains("K2BUMP") {
            var parts = [RiggingPartSize(width: 1.339, height: 0.115, depth: 0.520)]
            if (rigging.barCount ?? 0) > 0 || model.contains("K2BAR") {
                parts.append(RiggingPartSize(width: 1.254, height: 0.078, depth: 0.215))
            }
            return parts
        }
        if model.contains("K1BUMP") {
            return [RiggingPartSize(width: 1.327, height: 0.158, depth: 0.580)]
        }
        if model.contains("MBUMP") {
            var parts = [RiggingPartSize(width: 0.700, height: 0.080, depth: 0.750)]
            if (rigging.barCount ?? 0) > 0 || model.contains("MBAR") {
                parts.append(RiggingPartSize(width: 0.954, height: 0.060, depth: 0.112))
            }
            return parts
        }
        if model.contains("K3BUMP") {
            return [RiggingPartSize(width: 0.950, height: 0.120, depth: 0.450)]
        }
        if model.contains("KIVABUMP") {
            return [RiggingPartSize(width: 0.525, height: 0.100, depth: 0.400)]
        }
        if model.contains("KS28BUMP") {
            return [RiggingPartSize(width: 1.340, height: 0.120, depth: 0.400)]
        }
        if model.contains("KBUMP") {
            return [RiggingPartSize(width: 1.100, height: 0.120, depth: 0.500)]
        }
        if model.contains("BUMP2") {
            return [RiggingPartSize(width: 1.250, height: 0.120, depth: 0.550)]
        }
        // d&b frames are handled separately, when their dimensions are verified.
        if model.contains("JFLYING") || model.contains("FLYINGFRAME") {
            return []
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
