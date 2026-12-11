import Foundation

struct SpeakerBoxProfilePoint {
    var depth: Double
    var height: Double
}

struct SpeakerBoxPlanPoint {
    /// 0 at the front face, positive toward the rear.
    var depth: Double
    /// Full cabinet width at that depth.
    var width: Double
}

struct SpeakerBoxSize {
    /// Cabinet width (X), overall height (Y) and depth (Z) in metres.
    var width: Double
    var height: Double
    var depth: Double
    /// Front/rear silhouette: line-array and point-source cabinets taper in
    /// both height and width. Coordinates are measured at the front face.
    var frontHeight: Double
    var rearHeight: Double
    var frontWidth: Double
    var rearWidth: Double
    var profile: [SpeakerBoxProfilePoint]? = nil
    /// Plan (top view) silhouette: width as a function of depth. Used by the
    /// point-source boxes whose rear is chamfered or rounded.
    var plan: [SpeakerBoxPlanPoint]? = nil

    init(width: Double,
         height: Double,
         depth: Double,
         frontHeight: Double? = nil,
         rearHeight: Double? = nil,
         frontWidth: Double? = nil,
         rearWidth: Double? = nil,
         profile: [SpeakerBoxProfilePoint]? = nil,
         plan: [SpeakerBoxPlanPoint]? = nil) {
        self.width = width
        self.height = height
        self.depth = depth
        self.frontHeight = frontHeight ?? height
        self.rearHeight = rearHeight ?? height
        self.frontWidth = frontWidth ?? width
        self.rearWidth = rearWidth ?? width
        self.profile = profile
        self.plan = plan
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
        if model.hasPrefix("X4R") { return table["X4R"]! }
        if model.hasPrefix("X4") { return table["X4I"]! }
        if model.hasPrefix("ARCSWIDE") { return table["ARCSWIDE"]! }
        if model.hasPrefix("ARCSFOCUS") { return table["ARCSFOCUS"]! }
        if model.hasPrefix("ARCSII") { return table["ARCSII"]! }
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

    /// Soundvision uses internal model codes for the L2 family.
    static func canonicalModel(_ rawModel: String) -> String {
        let model = normalize(rawModel)
        if model == "E1027" { return "L2" }
        if model == "E1028" { return "L2D" }
        return rawModel
    }

    /// Vertical pitch between stacked cabinets when the front-face height is
    /// not the same as the rigging pitch (measured from project DXFs).
    static func stackPitch(for rawModel: String) -> Double? {
        let model = normalize(rawModel)
        if model.hasPrefix("KS28") { return 0.5595 }
        if model.hasPrefix("SB18") { return 0.5467 }
        if model.contains("JSUB") { return 0.5576 }
        if model.hasPrefix("VSUB") { return 0.6220 }
        return nil
    }

    /// ArrayCalc d&b stacked mounting points. The upper cabinet's stored
    /// origin is its rear-bottom rigging connection: its body extends
    /// `depth` forward, `bottom` below the connection and the rest behind.
    static func stackedPartnerOffset(for rawModel: String)
        -> (depth: Double, rise: Double, bottom: Double)? {
        let model = normalize(rawModel)
        if model.hasPrefix("JSUB") { return (0.925, 0.5576, 0.0141) }
        if model.hasPrefix("VSUB") { return (0.685, 0.622, 0.020) }
        return nil
    }

    /// ARCS stores the angle of the mounting/contact plane, not the grille.
    /// The grille is offset by half the enclosure wedge.
    static func stackSiteOffset(for rawModel: String, horizontal: Bool) -> Double {
        let model = normalize(rawModel)
        if model.hasPrefix("ARCSFOCUS") { return 7.5 }
        if model.hasPrefix("ARCSWIDE") { return 15.0 }
        if model.hasPrefix("ARCSII") || model.hasPrefix("ARCS") {
            return horizontal ? 11.25 : 0
        }
        return 0
    }

    static func isSubwoofer(_ rawModel: String) -> Bool {
        let model = normalize(rawModel)
        return model.contains("SUB") || model.hasPrefix("SB") || model.hasPrefix("KS") ||
            model.hasPrefix("K1SB") || model.hasPrefix("JINFRA") ||
            model.hasPrefix("B2") || model.hasPrefix("B22") || model.hasPrefix("B28")
    }

    private static func normalize(_ model: String) -> String {
        var value = model.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        // ArrayCalc prefixes deployment counts ("3xB2-SUB", "1xKSL-SUB")
        // and appends deployment notes ("CSA", "upright", "standing").
        if let range = value.range(of: #"^\d+X"#, options: .regularExpression) {
            value.removeSubrange(range)
        }
        for suffix in [" CSA", " UPRIGHT", " STANDING", "_PS"] {
            if value.hasSuffix(suffix) { value.removeLast(suffix.count) }
        }
        var normalized = value
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
        // ArrayCalc variant names that share the base enclosure.
        for pair in [("TISUB", "TSUB"), ("YISUB", "YSUB"), ("VISUB", "VSUB"),
                     ("KSLISUB", "KSLSUB"), ("B10NSUB", "B10SUB")] {
            if normalized.hasPrefix(pair.0) {
                normalized = pair.1 + normalized.dropFirst(pair.0.count)
            }
        }
        return normalized
    }

    // MARK: - Data

    private static let table: [String: SpeakerBoxSize] = [
        "5XT": .init(width: 0.165, height: 0.165, depth: 0.165),

        "A10": .init(width: 0.581, height: 0.350, depth: 0.367, frontWidth: 0.581, rearWidth: 0.569),
        "A10I": .init(width: 0.569, height: 0.350, depth: 0.367, frontWidth: 0.569, rearWidth: 0.557),
        "A15": .init(width: 0.764, height: 0.427, depth: 0.522, frontWidth: 0.764, rearWidth: 0.752),
        "A15I": .init(width: 0.752, height: 0.427, depth: 0.522, frontWidth: 0.752, rearWidth: 0.740),

        "K1": .init(width: 1.342, height: 0.438, depth: 0.505),
        "K1SB": .init(width: 1.342, height: 0.438, depth: 0.520),
        "K2": .init(width: 1.338, height: 0.354, depth: 0.400,
                    frontHeight: 0.354, rearHeight: 0.286),
        "K3": .init(width: 0.950, height: 0.357, depth: 0.403,
                    frontHeight: 0.357, rearHeight: 0.287),
        "K3I": .init(width: 0.907, height: 0.357, depth: 0.429,
                     frontHeight: 0.357, rearHeight: 0.287),

        "KARA": .init(width: 0.730, height: 0.250, depth: 0.482,
                      frontHeight: 0.250, rearHeight: 0.164,
                      frontWidth: 0.730, rearWidth: 0.730),
        "KARAIII": .init(width: 0.701, height: 0.252, depth: 0.403,
                          frontHeight: 0.252, rearHeight: 0.187,
                          frontWidth: 0.701, rearWidth: 0.701),
        "KARAII": .init(width: 0.733, height: 0.252, depth: 0.500,
                        frontHeight: 0.252, rearHeight: 0.162,
                        frontWidth: 0.733, rearWidth: 0.733),
        "KIVA": .init(width: 0.520, height: 0.175, depth: 0.358,
                      frontHeight: 0.175, rearHeight: 0.103),
        "KIVAII": .init(width: 0.525, height: 0.202, depth: 0.357,
                        frontHeight: 0.202, rearHeight: 0.104),

        "KUDO": .init(width: 1.000, height: 0.450, depth: 0.600,
                      frontHeight: 0.450, rearHeight: 0.377),
        "VDOSC": .init(width: 1.300, height: 0.434, depth: 0.565,
                       frontHeight: 0.434, rearHeight: 0.395),
        "DVDOSC": .init(width: 0.695, height: 0.257, depth: 0.476,
                        frontHeight: 0.257, rearHeight: 0.171),

        "KS21": .init(width: 0.764, height: 0.571, depth: 0.601),
        "KS21I": .init(width: 0.752, height: 0.569, depth: 0.629),
        "KS28": .init(width: 1.340, height: 0.550, depth: 0.7038),

        "SB18": .init(width: 0.750, height: 0.553, depth: 0.707),
        "SB28": .init(width: 1.300, height: 0.550, depth: 0.700),
        "SB218": .init(width: 1.300, height: 0.550, depth: 0.700),
        "SB15M": .init(width: 0.580, height: 0.429, depth: 0.520),
        "SB10I": .init(width: 0.539, height: 0.539, depth: 0.169),
        "SB6I": .init(width: 0.360, height: 0.532, depth: 0.099),

        "SYVA": .init(width: 0.144, height: 1.301, depth: 0.209,
                      frontWidth: 0.144, rearWidth: 0.144),
        "SYVALOW": .init(width: 0.334, height: 0.849, depth: 0.350, frontWidth: 0.334, rearWidth: 0.334),
        "SYVASUB": .init(width: 0.334, height: 0.849, depth: 0.350, frontWidth: 0.334, rearWidth: 0.334),

        "ARCS": .init(width: 0.440, height: 0.820, depth: 0.652,
                      frontWidth: 0.440, rearWidth: 0.190),
        "ARCSII": .init(width: 0.439, height: 0.820, depth: 0.652,
                        frontWidth: 0.439, rearWidth: 0.180),
        "ARCSFOCUS": .init(width: 0.759, height: 0.365, depth: 0.444,
                           frontHeight: 0.365, rearHeight: 0.252,
                           frontWidth: 0.759, rearWidth: 0.759),
        "ARCSWIDE": .init(width: 0.759, height: 0.365, depth: 0.444,
                          frontHeight: 0.365, rearHeight: 0.140,
                          frontWidth: 0.759, rearWidth: 0.759),

        "X4I": .init(width: 0.116, height: 0.116, depth: 0.099),
        "X4R": .init(width: 0.116, height: 0.116, depth: 0.109),
        "X6I": .init(width: 0.187, height: 0.362, depth: 0.170,
                     frontWidth: 0.187, rearWidth: 0.100,
                     plan: [
            .init(depth: 0.000, width: 0.187),
            .init(depth: 0.088, width: 0.187),
            .init(depth: 0.170, width: 0.084)
        ]),
        "X8": .init(width: 0.250, height: 0.424, depth: 0.264,
                    frontWidth: 0.250, rearWidth: 0.135,
                    plan: [
            .init(depth: 0.000, width: 0.250),
            .init(depth: 0.164, width: 0.250),
            .init(depth: 0.230, width: 0.160),
            .init(depth: 0.264, width: 0.040)
        ]),
        "X8I": .init(width: 0.240, height: 0.480, depth: 0.217,
                     frontWidth: 0.240, rearWidth: 0.100,
                     plan: [
            .init(depth: 0.000, width: 0.240),
            .init(depth: 0.116, width: 0.240),
            .init(depth: 0.217, width: 0.108)
        ]),
        "X12": .init(width: 0.430, height: 0.496, depth: 0.375,
                     frontWidth: 0.430, rearWidth: 0.144,
                     plan: [
            .init(depth: 0.000, width: 0.430),
            .init(depth: 0.169, width: 0.430),
            .init(depth: 0.338, width: 0.150),
            .init(depth: 0.375, width: 0.032)
        ]),
        "X15HIQ": .init(width: 0.430, height: 0.580, depth: 0.375,
                        frontWidth: 0.430, rearWidth: 0.150,
                        plan: [
            .init(depth: 0.000, width: 0.430),
            .init(depth: 0.169, width: 0.430),
            .init(depth: 0.338, width: 0.150),
            .init(depth: 0.375, width: 0.032)
        ]),

        "SOKA": .init(width: 0.099, height: 1.065, depth: 0.099),

        "L2": .init(width: 0.850, height: 1.197, depth: 0.559,
                    frontHeight: 1.197, rearHeight: 1.115,
                    frontWidth: 0.850, rearWidth: 0.850,
                     profile: [
            .init(depth: 0.000, height: 0.000),
            .init(depth: -0.524, height: -0.0366),
            .init(depth: -0.497, height: -0.6000),
            .init(depth: -0.524, height: -1.1516),
            .init(depth: 0.000, height: -1.1970),
            .init(depth: 0.035, height: -0.6000)
        ]),
        "L2D": .init(width: 0.850, height: 1.252, depth: 0.559,
                     frontHeight: 1.252, rearHeight: 1.207,
                     frontWidth: 0.850, rearWidth: 0.850,
                     profile: [
            .init(depth: 0, height: 0),
            .init(depth: -0.516, height: -0.049),
            .init(depth: -0.512, height: -0.351),
            .init(depth: -0.534, height: -0.769),
            .init(depth: -0.529, height: -0.882),
            .init(depth: -0.507, height: -0.987),
            .init(depth: -0.47, height: -1.085),
            .init(depth: -0.416, height: -1.182),
            .init(depth: -0.359, height: -1.251),
            .init(depth: -0.245, height: -1.173),
            .init(depth: -0.15, height: -1.075),
            .init(depth: -0.075, height: -0.96),
            .init(depth: -0.024, height: -0.832),
            .init(depth: 0.012, height: -0.671),
            .init(depth: 0.033, height: -0.439),
            .init(depth: 0.035, height: -0.223),
            .init(depth: 0.018, height: -0.01)
        ]),
        "E1027": .init(width: 0.850, height: 1.197, depth: 0.559,
                       frontHeight: 1.197, rearHeight: 1.115,
                       frontWidth: 0.850, rearWidth: 0.850,
                     profile: [
            .init(depth: 0.000, height: 0.000),
            .init(depth: -0.524, height: -0.0366),
            .init(depth: -0.497, height: -0.6000),
            .init(depth: -0.524, height: -1.1516),
            .init(depth: 0.000, height: -1.1970),
            .init(depth: 0.035, height: -0.6000)
        ]),
        "E1028": .init(width: 0.850, height: 1.252, depth: 0.559,
                       frontHeight: 1.252, rearHeight: 1.207,
                       frontWidth: 0.850, rearWidth: 0.850,
                     profile: [
            .init(depth: 0, height: 0),
            .init(depth: -0.516, height: -0.049),
            .init(depth: -0.512, height: -0.351),
            .init(depth: -0.534, height: -0.769),
            .init(depth: -0.529, height: -0.882),
            .init(depth: -0.507, height: -0.987),
            .init(depth: -0.47, height: -1.085),
            .init(depth: -0.416, height: -1.182),
            .init(depth: -0.359, height: -1.251),
            .init(depth: -0.245, height: -1.173),
            .init(depth: -0.15, height: -1.075),
            .init(depth: -0.075, height: -0.96),
            .init(depth: -0.024, height: -0.832),
            .init(depth: 0.012, height: -0.671),
            .init(depth: 0.033, height: -0.439),
            .init(depth: 0.035, height: -0.223),
            .init(depth: 0.018, height: -0.01)
        ]),

        // d&b (verified against d&b manuals/CAD)
        "J8": .init(width: 1.100, height: 0.363, depth: 0.571,
                    frontHeight: 0.363, rearHeight: 0.288,
                    frontWidth: 1.100, rearWidth: 1.100,
                    plan: [
            .init(depth: 0.0000, width: 1.027),
            .init(depth: 0.0641, width: 1.027),
            .init(depth: 0.0888, width: 1.100),
            .init(depth: 0.5705, width: 1.100)
        ]),
        "J12": .init(width: 1.100, height: 0.363, depth: 0.571,
                     frontHeight: 0.363, rearHeight: 0.288,
                     frontWidth: 1.100, rearWidth: 1.100,
                     plan: [
            .init(depth: 0.0000, width: 1.027),
            .init(depth: 0.0641, width: 1.027),
            .init(depth: 0.0888, width: 1.100),
            .init(depth: 0.5705, width: 1.100)
        ]),
        "JSUB": .init(width: 1.100, height: 0.540, depth: 0.945,
                      frontHeight: 0.540, rearHeight: 0.540,
                      frontWidth: 1.100, rearWidth: 1.100,
                      plan: [
            .init(depth: 0.0000, width: 1.0264),
            .init(depth: 0.0668, width: 1.0264),
            .init(depth: 0.0881, width: 1.1000),
            .init(depth: 0.9450, width: 1.1000)
        ]),
        "JINFRA": .init(width: 1.180, height: 0.685, depth: 1.040),
        "V8": .init(width: 0.700, height: 0.3125, depth: 0.460,
                    frontHeight: 0.3125, rearHeight: 0.192,
                    frontWidth: 0.700, rearWidth: 0.700,
                    plan: [
            .init(depth: 0.0000, width: 0.652),
            .init(depth: 0.0230, width: 0.652),
            .init(depth: 0.0313, width: 0.700),
            .init(depth: 0.4600, width: 0.700)
        ]),
        "V12": .init(width: 0.700, height: 0.3125, depth: 0.460,
                      frontHeight: 0.3125, rearHeight: 0.192,
                      frontWidth: 0.700, rearWidth: 0.700,
                      plan: [
            .init(depth: 0.0000, width: 0.652),
            .init(depth: 0.0230, width: 0.652),
            .init(depth: 0.0313, width: 0.700),
            .init(depth: 0.4600, width: 0.700)
        ]),
        "VSUB": .init(width: 0.700, height: 0.600, depth: 0.725),
        "Y8": .init(width: 0.630, height: 0.260, depth: 0.375,
                    frontHeight: 0.260, rearHeight: 0.160),
        "Y12": .init(width: 0.630, height: 0.260, depth: 0.375,
                      frontHeight: 0.260, rearHeight: 0.160),
        "YSUB": .init(width: 0.630, height: 0.500, depth: 0.700),
        "KSL8": .init(width: 1.000, height: 0.330, depth: 0.597,
                       frontHeight: 0.330, rearHeight: 0.225),
        "KSL12": .init(width: 1.000, height: 0.330, depth: 0.597,
                        frontHeight: 0.330, rearHeight: 0.225),
        "T10": .init(width: 0.470, height: 0.200, depth: 0.300,
                     frontHeight: 0.200, rearHeight: 0.113),
        "TSUB": .init(width: 0.470, height: 0.425, depth: 0.400),
        "E8": .init(width: 0.232, height: 0.390, depth: 0.223),
        "E12": .init(width: 0.350, height: 0.580, depth: 0.334),
        "E6": .init(width: 0.188, height: 0.300, depth: 0.175),
        "Q1": .init(width: 0.580, height: 0.308, depth: 0.410,
                    frontHeight: 0.308, rearHeight: 0.206,
                    frontWidth: 0.580, rearWidth: 0.470),
        "Q7": .init(width: 0.580, height: 0.308, depth: 0.410,
                    frontHeight: 0.308, rearHeight: 0.206,
                    frontWidth: 0.580, rearWidth: 0.470),
        "Q10": .init(width: 0.580, height: 0.308, depth: 0.410,
                     frontHeight: 0.308, rearHeight: 0.206,
                     frontWidth: 0.580, rearWidth: 0.470),
        "QSUB": .init(width: 0.580, height: 0.488, depth: 0.668),
        "B1SUB": .init(width: 0.448, height: 0.988, depth: 0.550),
        "B2SUB": .init(width: 1.160, height: 0.580, depth: 0.920),
        "B22SUB": .init(width: 1.160, height: 0.580, depth: 0.920),
        "B4SUB": .init(width: 0.580, height: 0.476, depth: 0.700),
        "B6SUB": .init(width: 0.580, height: 0.488, depth: 0.700),
        "B8SUB": .init(width: 0.440, height: 0.170, depth: 0.580),
        "B10SUB": .init(width: 0.700, height: 0.275, depth: 0.566),
        "B12SUB": .init(width: 0.590, height: 0.450, depth: 0.688),
        "KSLSUB": .init(width: 1.000, height: 0.450, depth: 0.896),
        "SLSUB": .init(width: 1.300, height: 0.580, depth: 0.976),
        "SLGSUB": .init(width: 1.300, height: 0.580, depth: 0.976),
        "E15SUB": .init(width: 0.530, height: 0.426, depth: 0.550),
        "E18SUB": .init(width: 0.580, height: 0.580, depth: 0.620)
    ]
}
