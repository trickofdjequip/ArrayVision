import Foundation

struct SpeakerBoxSize {
    /// Cabinet width (X), overall height (Y) and depth (Z) in metres.
    var width: Double
    var height: Double
    var depth: Double
    /// Side-view silhouette: the front is often taller than the rear.
    var frontHeight: Double
    var rearHeight: Double

    init(width: Double,
         height: Double,
         depth: Double,
         frontHeight: Double? = nil,
         rearHeight: Double? = nil) {
        self.width = width
        self.height = height
        self.depth = depth
        self.frontHeight = frontHeight ?? height
        self.rearHeight = rearHeight ?? height
    }
}

enum SpeakerBoxDatabase {
    /// Official W × H × D from L-Acoustics product/CAD documentation, in metres.
    /// The 3D view builds a simplified silhouette; CAD meshes are not embedded.
    static func size(for rawModel: String) -> SpeakerBoxSize {
        let model = normalize(rawModel)

        if let exact = table[model] { return exact }

        // Families with several variants share one enclosure.
        if model.hasPrefix("KARAIII") || model.hasPrefix("KARAII") {
            return table["KARAII"]!
        }
        if model.hasPrefix("KARA") { return table["KARA"]! }
        if model.hasPrefix("KIVAII") { return table["KIVAII"]! }
        if model.hasPrefix("KIVA") { return table["KIVA"]! }
        if model.hasPrefix("SYVALOW") { return table["SYVALOW"]! }
        if model.hasPrefix("SYVASUB") { return table["SYVASUB"]! }
        if model.hasPrefix("SYVA") { return table["SYVA"]! }
        if model.hasPrefix("KS28") { return table["KS28"]! }
        if model.hasPrefix("KS21") { return table["KS21"]! }
        if model.hasPrefix("SB218") { return table["SB218"]! }
        if model.hasPrefix("SB28") { return table["SB28"]! }
        if model.hasPrefix("SB18") { return table["SB18"]! }
        if model.hasPrefix("SB15") { return table["SB15M"]! }
        if model.hasPrefix("SB10") { return table["SB10I"]! }
        if model.hasPrefix("SB6") { return table["SB6I"]! }
        if model.hasPrefix("X15") { return table["X15HIQ"]! }
        if model.hasPrefix("X12") { return table["X12"]! }
        if model.hasPrefix("X8I") { return table["X8I"]! }
        if model.hasPrefix("X8") { return table["X8"]! }
        if model.hasPrefix("X6") { return table["X6I"]! }
        if model.hasPrefix("X4") { return table["X4I"]! }
        if model.hasPrefix("ARCSII") { return table["ARCSII"]! }
        if model.hasPrefix("ARCSWIDE") { return table["ARCS"]! }
        if model.hasPrefix("ARCSFOCUS") { return table["ARCS"]! }
        if model.hasPrefix("ARCS") { return table["ARCS"]! }
        if model.hasPrefix("VDOSC") { return table["VDOSC"]! }
        if model.hasPrefix("DVDOSC") { return table["DVDOSC"]! }
        if model.hasPrefix("KUDO") { return table["KUDO"]! }
        if model.hasPrefix("A15I") { return table["A15I"]! }
        if model.hasPrefix("A15") { return table["A15"]! }
        if model.hasPrefix("A10I") { return table["A10I"]! }
        if model.hasPrefix("A10") { return table["A10"]! }
        if model.hasPrefix("5XT") { return table["5XT"]! }
        if model.hasPrefix("SOKA") { return table["SOKA"]! }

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

    // MARK: - Data

    private static let table: [String: SpeakerBoxSize] = [
        "5XT": .init(width: 0.165, height: 0.165, depth: 0.165),

        "A10": .init(width: 0.581, height: 0.350, depth: 0.367),
        "A10I": .init(width: 0.569, height: 0.350, depth: 0.367),
        "A15": .init(width: 0.764, height: 0.427, depth: 0.522),
        "A15I": .init(width: 0.752, height: 0.427, depth: 0.522),

        "K1": .init(width: 1.342, height: 0.438, depth: 0.520),
        "K1SB": .init(width: 1.342, height: 0.438, depth: 0.520),
        "K2": .init(width: 1.338, height: 0.354, depth: 0.400,
                    frontHeight: 0.354, rearHeight: 0.286),
        "K3": .init(width: 0.950, height: 0.357, depth: 0.403),
        "K3I": .init(width: 0.907, height: 0.357, depth: 0.429),

        "KARA": .init(width: 0.600, height: 0.200, depth: 0.400),
        "KARAII": .init(width: 0.733, height: 0.252, depth: 0.500),
        "KIVA": .init(width: 0.500, height: 0.160, depth: 0.320),
        "KIVAII": .init(width: 0.525, height: 0.202, depth: 0.357),

        "KUDO": .init(width: 1.000, height: 0.450, depth: 0.600),
        "VDOSC": .init(width: 1.200, height: 0.440, depth: 0.550),
        "DVDOSC": .init(width: 0.600, height: 0.300, depth: 0.400),

        "KS21": .init(width: 0.764, height: 0.571, depth: 0.601),
        "KS28": .init(width: 1.340, height: 0.550, depth: 0.719),

        "SB18": .init(width: 0.750, height: 0.553, depth: 0.707),
        "SB28": .init(width: 1.200, height: 0.600, depth: 0.900),
        "SB218": .init(width: 1.200, height: 0.600, depth: 0.900),
        "SB15M": .init(width: 0.580, height: 0.429, depth: 0.520),
        "SB10I": .init(width: 0.539, height: 0.539, depth: 0.169),
        "SB6I": .init(width: 0.360, height: 0.532, depth: 0.099),

        "SYVA": .init(width: 1.300, height: 0.250, depth: 0.500),
        "SYVALOW": .init(width: 0.334, height: 0.849, depth: 0.350),
        "SYVASUB": .init(width: 0.334, height: 0.849, depth: 0.350),

        "ARCS": .init(width: 0.700, height: 0.400, depth: 0.550),
        "ARCSII": .init(width: 0.700, height: 0.450, depth: 0.550),

        "X4I": .init(width: 0.116, height: 0.116, depth: 0.099),
        "X6I": .init(width: 0.187, height: 0.362, depth: 0.170),
        "X8": .init(width: 0.250, height: 0.424, depth: 0.164),
        "X8I": .init(width: 0.240, height: 0.480, depth: 0.217),
        "X12": .init(width: 0.430, height: 0.496, depth: 0.375),
        "X15HIQ": .init(width: 0.430, height: 0.580, depth: 0.375),

        "SOKA": .init(width: 0.099, height: 1.065, depth: 0.099),

        // d&b J-Series: temporary dimensions, pending a separate d&b pass.
        "J8": .init(width: 0.790, height: 0.310, depth: 0.450),
        "J12": .init(width: 0.790, height: 0.420, depth: 0.450),
        "JSUB": .init(width: 0.790, height: 0.600, depth: 0.600)
    ]
}
