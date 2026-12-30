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

struct SpeakerBoxOutlinePoint {
    /// Local X offset from the cabinet centreline.
    var x: Double
    /// Depth from the front face, positive toward the rear.
    var depth: Double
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
    /// Asymmetric plan outline (x, depth), extruded vertically.
    var outline: [SpeakerBoxOutlinePoint]? = nil

    init(width: Double,
         height: Double,
         depth: Double,
         frontHeight: Double? = nil,
         rearHeight: Double? = nil,
         frontWidth: Double? = nil,
         rearWidth: Double? = nil,
         profile: [SpeakerBoxProfilePoint]? = nil,
         plan: [SpeakerBoxPlanPoint]? = nil,
         outline: [SpeakerBoxOutlinePoint]? = nil) {
        self.width = width
        self.height = height
        self.depth = depth
        self.frontHeight = frontHeight ?? height
        self.rearHeight = rearHeight ?? height
        self.frontWidth = frontWidth ?? width
        self.rearWidth = rearWidth ?? width
        self.profile = profile
        self.plan = plan
        self.outline = outline
    }
}

enum SpeakerBoxDatabase {
    /// Official W × H × D from L-Acoustics product/CAD documentation, in metres.
    /// The 3D view builds a simplified silhouette; CAD meshes are not embedded.
    static func size(for rawModel: String) -> SpeakerBoxSize {
        let rawUpper = rawModel.uppercased()
        if rawUpper.contains("UPRIGHT") {
            if rawUpper.contains("KSL") && rawUpper.contains("SUB") {
                return table["KSLSUBUPRIGHT"]!
            }
            if rawUpper.contains("SL-SUB") || rawUpper.contains("SLSUB") {
                return table["SLSUBUPRIGHT"]!
            }
        }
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
        if model.hasPrefix("A15I") {
            if model.contains("WIDE") { return table["A15IWIDE"]! }
            return table["A15IFOCUS"]!
        }
        if model.hasPrefix("A15") {
            if model.contains("WIDE") { return table["A15WIDE"]! }
            return table["A15FOCUS"]!
        }
        if model.hasPrefix("A10I") {
            if model.contains("WIDE") { return table["A10IWIDE"]! }
            return table["A10IFOCUS"]!
        }
        if model.hasPrefix("A10") {
            if model.contains("WIDE") { return table["A10WIDE"]! }
            return table["A10FOCUS"]!
        }
        if model.hasPrefix("5XT") { return table["5XT"]! }
        if model.hasPrefix("SOKA") { return table["SOKA"]! }

        // d&b ArrayCalc point-source and installation aliases.
        if model == "VI8" { return table["V8"]! }
        if model == "VI12" { return table["V12"]! }
        if model == "YI8" { return table["Y8"]! }
        if model == "YI12" { return table["Y12"]! }
        if model == "B6INF" { return table["B6SUB"]! }
        if model.hasPrefix("E6") { return table["E6"]! }
        if model.hasPrefix("E8") { return table["E8"]! }
        if model.hasPrefix("E12") { return table["E12"]! }
        if model.hasPrefix("Q7") { return table["Q7PS"]! }
        if model.hasPrefix("Q10") { return table["Q10PS"]! }
        if model.hasPrefix("V7P") || model.hasPrefix("V10P") { return table["V7P"]! }
        if model.hasPrefix("Y7P") { return table["Y7P"]! }
        if model.hasPrefix("Y10P") { return table["Y10P"]! }
        if model.hasPrefix("T10PS") { return table["T10PS"]! }
        if model.hasPrefix("M4") { return table["M4"]! }
        if model.hasPrefix("M6") { return table["M6"]! }
        if model.hasPrefix("MAX2") { return table["MAX2"]! }
        if model.hasPrefix("MAX") { return table["MAX"]! }
        if model.hasPrefix("AL60HOR") || model.hasPrefix("ALI60HOR") { return table["AL60HOR"]! }
        if model.hasPrefix("AL90HOR") || model.hasPrefix("ALI90HOR") { return table["AL90HOR"]! }
        if model.hasPrefix("AL60") || model.hasPrefix("ALI60") { return table["AL60"]! }
        if model.hasPrefix("AL90") || model.hasPrefix("ALI90") { return table["AL90"]! }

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
        if model == "SB18" || model == "SB18I" || model == "SB18M" || model == "SB18III" { return 0.5467 }
        if model == "L2" || model == "E1027" { return 1.200 }
        if model == "L2D" || model == "E1028" { return 1.255 }
        if model.contains("JSUB") { return 0.5576 }
        if model.hasPrefix("VSUB") { return 0.6220 }
        // A-series SoundVision rigging pitch: A15 measured at 0.4323 m from
        // DXF; A10 uses the same ~4.6 mm joint gap over its 0.350 m height.
        if model.hasPrefix("A15") { return 0.4323 }
        if model.hasPrefix("A10") { return 0.3546 }
        return nil
    }

    /// SoundVision placement envelope for A-series enclosures. All Focus/Wide
    /// and i/non-i variants of a size share one width/height in SoundVision;
    /// the official DB display dimensions above are kept unchanged.
    static func soundVisionPlacementSize(for rawModel: String)
        -> (width: Double, height: Double)? {
        switch normalize(rawModel) {
        case "A15", "A15I", "A15FOCUS", "A15WIDE", "A15IFOCUS", "A15IWIDE":
            return (width: 0.762, height: 0.427)
        case "A10", "A10I", "A10FOCUS", "A10WIDE", "A10IFOCUS", "A10IWIDE":
            return (width: 0.567, height: 0.350)
        default:
            return nil
        }
    }

    /// ArrayCalc d&b stacked mounting points. The upper cabinet's stored
    /// origin is its rear-bottom rigging connection: its body extends
    /// `depth` forward, `bottom` below the connection and the rest behind.
    static func stackedPartnerOffset(for rawModel: String)
        -> (depth: Double, rise: Double, bottom: Double)? {
        let model = normalize(rawModel)
        if model.hasPrefix("JSUB") { return (0.925, 0.5576, 0.0141) }
        if model.hasPrefix("VSUB") { return (0.685, 0.622, 0.020) }
        if model.hasPrefix("YSUB") { return (0.665, 0.474, -0.028) }
        if model.hasPrefix("KSLSUB") { return (0.87375, 0.4675, 0.0155) }
        if model.hasPrefix("SLSUB") { return (0.95375, 0.597, 0.015) }
        return nil
    }

    /// ARCS stores the angle of the mounting/contact plane, not the grille.
    /// The grille is offset by half the enclosure wedge. Non-i A-series
    /// SoundVision stacked configurations level the cabinet's wedge edge on
    /// the floor (Focus 5°, Wide 15°); i-models have zero base tilt.
    static func stackSiteOffset(for rawModel: String) -> Double {
        let model = normalize(rawModel)
        if model.hasPrefix("ARCSFOCUS") { return 7.5 }
        if model.hasPrefix("ARCSWIDE") { return 15.0 }
        switch model {
        case "A10FOCUS", "A15FOCUS", "A10", "A15": return 5.0
        case "A10WIDE", "A15WIDE": return 15.0
        default: return 0
        }
    }

    static func isSubwoofer(_ rawModel: String) -> Bool {
        let model = normalize(rawModel)
        return model.contains("SUB") || model.hasPrefix("SB") || model.hasPrefix("KS") ||
            model.hasPrefix("K1SB") || model.hasPrefix("JINFRA") || model.hasPrefix("KILO") || model == "CS1" || model == "E1029" ||
            model.hasPrefix("B2") || model.hasPrefix("B22") || model.hasPrefix("B28")
    }

    /// ArrayCalc stores d&b point sources at the front-face centre, not at a
    /// front-bottom edge. Subwoofers and monitors keep bottom/top anchors.
    static func usesFrontCentreOrigin(_ rawModel: String) -> Bool {
        let model = normalize(rawModel)
        if model.contains("SUB") { return false }
        if model.hasPrefix("E6") || model.hasPrefix("E8") || model.hasPrefix("E12") { return true }
        // Q7/Q10 are point sources stored at their front-face centre; Q1 is
        // a line-array cabinet stored at its top/bottom front edge and must
        // keep the normal top/bottom origin (otherwise the array floats up by
        // half a cabinet and the flying frame ends up inside the top cabinet).
        if model.hasPrefix("Q7") || model.hasPrefix("Q10") { return true }
        if model.hasPrefix("V7P") || model.hasPrefix("V10P") { return true }
        if model.hasPrefix("Y7P") || model.hasPrefix("Y10P") { return true }
        if model.hasPrefix("T10PS") { return true }
        return false
    }

    private static func normalize(_ model: String) -> String {
        var value = model.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        // ArrayCalc prefixes deployment counts ("3xB2-SUB", "1xKSL-SUB")
        // and appends deployment notes ("CSA", "upright", "standing").
        if let range = value.range(of: #"^\d+X(?!T)"#, options: .regularExpression) {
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
                     ("KSLISUB", "KSLSUB"), ("B10NSUB", "B10SUB"),
                     ("B6INF", "B6SUB"), ("VI12", "V12"), ("VI8", "V8"),
                     ("YI12", "Y12"), ("YI8", "Y8")] {
            if normalized.hasPrefix(pair.0) {
                normalized = pair.1 + normalized.dropFirst(pair.0.count)
            }
        }
        return normalized
    }

    // MARK: - Data

    private static let table: [String: SpeakerBoxSize] = [
        "5XT": .init(width: 0.165, height: 0.165, depth: 0.165),

        "A10FOCUS": .init(width: 0.581, height: 0.350, depth: 0.367,
                          frontHeight: 0.350, rearHeight: 0.292,
                          frontWidth: 0.581, rearWidth: 0.581),
        "A10WIDE": .init(width: 0.581, height: 0.347, depth: 0.367,
                         frontHeight: 0.347, rearHeight: 0.180,
                         frontWidth: 0.581, rearWidth: 0.581),
        "A10IFOCUS": .init(width: 0.569, height: 0.350, depth: 0.367,
                           frontHeight: 0.350, rearHeight: 0.292,
                           frontWidth: 0.569, rearWidth: 0.569),
        "A10IWIDE": .init(width: 0.569, height: 0.347, depth: 0.366,
                          frontHeight: 0.347, rearHeight: 0.180,
                          frontWidth: 0.569, rearWidth: 0.569),
        "A15FOCUS": .init(width: 0.764, height: 0.427, depth: 0.522,
                          frontHeight: 0.427, rearHeight: 0.347,
                          frontWidth: 0.764, rearWidth: 0.764),
        "A15WIDE": .init(width: 0.764, height: 0.424, depth: 0.525,
                         frontHeight: 0.424, rearHeight: 0.182,
                         frontWidth: 0.764, rearWidth: 0.764),
        "A15IFOCUS": .init(width: 0.752, height: 0.427, depth: 0.522,
                           frontHeight: 0.427, rearHeight: 0.345,
                           frontWidth: 0.752, rearWidth: 0.752),
        "A15IWIDE": .init(width: 0.752, height: 0.424, depth: 0.523,
                          frontHeight: 0.424, rearHeight: 0.180,
                          frontWidth: 0.752, rearWidth: 0.752),
        "A10": .init(width: 0.581, height: 0.350, depth: 0.367,
                     frontHeight: 0.350, rearHeight: 0.292,
                     frontWidth: 0.581, rearWidth: 0.581),
        "A10I": .init(width: 0.569, height: 0.350, depth: 0.367,
                      frontHeight: 0.350, rearHeight: 0.292,
                      frontWidth: 0.569, rearWidth: 0.569),
        "A15": .init(width: 0.764, height: 0.427, depth: 0.522,
                     frontHeight: 0.427, rearHeight: 0.347,
                     frontWidth: 0.764, rearWidth: 0.764),
        "A15I": .init(width: 0.752, height: 0.427, depth: 0.522,
                      frontHeight: 0.427, rearHeight: 0.345,
                      frontWidth: 0.752, rearWidth: 0.752),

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

        "KARAI": .init(width: 0.713, height: 0.253, depth: 0.381,
                       frontHeight: 0.253, rearHeight: 0.186,
                       frontWidth: 0.713, rearWidth: 0.713),
        "KUDO": .init(width: 0.876, height: 0.356, depth: 0.689,
                      frontHeight: 0.356, rearHeight: 0.276,
                      frontWidth: 0.876, rearWidth: 0.876,
                      profile: [
            .init(depth:  0.000, height:  0.178),
            .init(depth: -0.223, height:  0.178),
            .init(depth: -0.689, height:  0.138),
            .init(depth: -0.689, height: -0.138),
            .init(depth: -0.223, height: -0.178),
            .init(depth:  0.000, height: -0.178)
        ]),
        "VDOSC": .init(width: 1.300, height: 0.434, depth: 0.505,
                       frontHeight: 0.434, rearHeight: 0.434,
                       frontWidth: 1.300, rearWidth: 1.300),
        "DVDOSC": .init(width: 0.695, height: 0.228, depth: 0.449,
                        frontHeight: 0.228, rearHeight: 0.171,
                        profile: [
            .init(depth:  0.000, height:  0.114),
            .init(depth: -0.449, height:  0.0855),
            .init(depth: -0.449, height: -0.0855),
            .init(depth:  0.000, height: -0.114)
        ]),

        "KS21": .init(width: 0.764, height: 0.571, depth: 0.601),
        "KS21I": .init(width: 0.752, height: 0.569, depth: 0.629),
        "KS28": .init(width: 1.340, height: 0.550, depth: 0.7038),

        "SB18": .init(width: 0.750, height: 0.553, depth: 0.707),
        "SB18I": .init(width: 0.713, height: 0.538, depth: 0.700),
        "SB18M": .init(width: 0.759, height: 0.543, depth: 0.717),
        "SB18III": .init(width: 0.701, height: 0.540, depth: 0.700),
        "DVSUB": .init(width: 0.695, height: 0.708, depth: 0.695),
        "SB15P": .init(width: 0.520, height: 0.440, depth: 0.520),
        "SB115": .init(width: 0.440, height: 0.580, depth: 0.425),
        "SB118": .init(width: 0.800, height: 0.442, depth: 0.820),
        "SB28": .init(width: 1.300, height: 0.550, depth: 0.700),
        "SB218": .init(width: 1.300, height: 0.550, depth: 0.700),
        "SB15M": .init(width: 0.580, height: 0.429, depth: 0.520),
        "SB10I": .init(width: 0.539, height: 0.539, depth: 0.169),
        "SB6I": .init(width: 0.360, height: 0.532, depth: 0.099),

        "SYVA": .init(width: 0.144, height: 1.301, depth: 0.209,
                      frontWidth: 0.144, rearWidth: 0.144),
        "SYVALOW": .init(width: 0.334, height: 0.849, depth: 0.350, frontWidth: 0.334, rearWidth: 0.334),
        "SYVASUB": .init(width: 0.334, height: 0.849, depth: 0.350, frontWidth: 0.334, rearWidth: 0.334),

        "ARCS": .init(width: 0.820, height: 0.440, depth: 0.630,
                      frontHeight: 0.440, rearHeight: 0.190,
                      frontWidth: 0.820, rearWidth: 0.820),
        "ARCSII": .init(width: 0.820, height: 0.440, depth: 0.630,
                        frontHeight: 0.440, rearHeight: 0.190,
                        frontWidth: 0.820, rearWidth: 0.820),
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
                     frontWidth: 0.430, rearWidth: 0.032,
                     outline: [
            .init(x:  0.0000, depth: 0.0000), .init(x:  0.0680, depth: 0.0030),
            .init(x:  0.1400, depth: 0.0150), .init(x:  0.1850, depth: 0.0280),
            .init(x:  0.2140, depth: 0.0530), .init(x:  0.2150, depth: 0.0780),
            .init(x:  0.2150, depth: 0.2830), .init(x:  0.2070, depth: 0.3010),
            .init(x:  0.2020, depth: 0.3260), .init(x:  0.1840, depth: 0.3510),
            .init(x:  0.1280, depth: 0.3750), .init(x:  0.0960, depth: 0.3750),
            .init(x:  0.0550, depth: 0.3510), .init(x:  0.0310, depth: 0.3260),
            .init(x: -0.0050, depth: 0.3010), .init(x: -0.0410, depth: 0.2760),
            .init(x: -0.0770, depth: 0.2510), .init(x: -0.1120, depth: 0.2270),
            .init(x: -0.1600, depth: 0.2020), .init(x: -0.1920, depth: 0.1770),
            .init(x: -0.2090, depth: 0.1520), .init(x: -0.2110, depth: 0.1270),
            .init(x: -0.2150, depth: 0.0780), .init(x: -0.2140, depth: 0.0530),
            .init(x: -0.1850, depth: 0.0280), .init(x: -0.1400, depth: 0.0150),
            .init(x: -0.0680, depth: 0.0030)
        ]),
        "X15HIQ": .init(width: 0.430, height: 0.580, depth: 0.375,
                        frontWidth: 0.430, rearWidth: 0.032,
                        outline: [
            .init(x:  0.0000, depth: 0.0000), .init(x:  0.0680, depth: 0.0030),
            .init(x:  0.1400, depth: 0.0150), .init(x:  0.1850, depth: 0.0280),
            .init(x:  0.2140, depth: 0.0530), .init(x:  0.2150, depth: 0.0780),
            .init(x:  0.2150, depth: 0.2830), .init(x:  0.2070, depth: 0.3010),
            .init(x:  0.2020, depth: 0.3260), .init(x:  0.1840, depth: 0.3510),
            .init(x:  0.1280, depth: 0.3750), .init(x:  0.0960, depth: 0.3750),
            .init(x:  0.0550, depth: 0.3510), .init(x:  0.0310, depth: 0.3260),
            .init(x: -0.0050, depth: 0.3010), .init(x: -0.0410, depth: 0.2760),
            .init(x: -0.0770, depth: 0.2510), .init(x: -0.1120, depth: 0.2270),
            .init(x: -0.1600, depth: 0.2020), .init(x: -0.1920, depth: 0.1770),
            .init(x: -0.2090, depth: 0.1520), .init(x: -0.2110, depth: 0.1270),
            .init(x: -0.2150, depth: 0.0780), .init(x: -0.2140, depth: 0.0530),
            .init(x: -0.1850, depth: 0.0280), .init(x: -0.1400, depth: 0.0150),
            .init(x: -0.0680, depth: 0.0030)
        ]),

        "115XT": .init(width: 0.440, height: 0.580, depth: 0.375,
                       frontWidth: 0.440, rearWidth: 0.167,
                       outline: [
            .init(x: -0.220, depth: 0.000), .init(x:  0.220, depth: 0.000),
            .init(x:  0.220, depth: 0.375), .init(x:  0.053, depth: 0.375),
            .init(x: -0.220, depth: 0.109)
        ]),
        "115XTHIQ": .init(width: 0.440, height: 0.580, depth: 0.335,
                          frontWidth: 0.440, rearWidth: 0.000,
                          outline: [
            .init(x: -0.220, depth: 0.000), .init(x:  0.220, depth: 0.000),
            .init(x:  0.220, depth: 0.164), .init(x: -0.080, depth: 0.335),
            .init(x: -0.220, depth: 0.122)
        ]),
        "12XT": .init(width: 0.410, height: 0.540, depth: 0.351,
                      frontWidth: 0.410, rearWidth: 0.000,
                      outline: [
            .init(x: -0.205, depth: 0.000), .init(x:  0.205, depth: 0.000),
            .init(x:  0.205, depth: 0.185), .init(x: -0.089, depth: 0.351),
            .init(x: -0.205, depth: 0.155)
        ]),
        "8XT": .init(width: 0.250, height: 0.422, depth: 0.250,
                     frontWidth: 0.250, rearWidth: 0.000,
                     outline: [
            .init(x: -0.1250, depth: 0.000), .init(x:  0.1250, depth: 0.000),
            .init(x:  0.1250, depth: 0.177), .init(x: -0.0074, depth: 0.250),
            .init(x: -0.1250, depth: 0.154)
        ]),
        "108P": .init(width: 0.250, height: 0.421, depth: 0.277),
        "112P": .init(width: 0.410, height: 0.540, depth: 0.375),
        "112XT": .init(width: 0.410, height: 0.540, depth: 0.375),
        "MTD108A": .init(width: 0.250, height: 0.421, depth: 0.220),
        "MTD112B": .init(width: 0.410, height: 0.540, depth: 0.375),
        "MTD115B": .init(width: 0.440, height: 0.580, depth: 0.375),
        "CS1": .init(width: 1.500, height: 0.573, depth: 1.100),
        "E1029": .init(width: 1.500, height: 0.573, depth: 1.100),
        "E1030": .init(width: 1.500, height: 1.002, depth: 0.7615),
        "E1039": .init(width: 0.240, height: 0.480, depth: 0.2165),
        "E1041": .init(width: 0.187, height: 0.362, depth: 0.170),
        "E1084": .init(width: 0.099, height: 1.064, depth: 0.099),
        "E1103": .init(width: 1.500, height: 1.164, depth: 0.751),
        "E1140": .init(width: 0.850, height: 0.600, depth: 0.762),
        "KILO": .init(width: 0.520, height: 0.356, depth: 0.358,
                      frontHeight: 0.356, rearHeight: 0.280,
                      frontWidth: 0.520, rearWidth: 0.520),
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
        "E6": .init(width: 0.188, height: 0.300, depth: 0.175,
                    frontHeight: 0.300, rearHeight: 0.239),
        "E8": .init(width: 0.232, height: 0.390, depth: 0.223,
                    frontHeight: 0.390, rearHeight: 0.312),
        "E12": .init(width: 0.350, height: 0.580, depth: 0.334,
                     frontHeight: 0.580, rearHeight: 0.463),
        "E12SUB": .init(width: 0.530, height: 0.358, depth: 0.448),
        // d&b Q1: height wedge with constant 0.580 width (ArrayCalc DXF:
        // front 0.308 high, rear 0.200 high, both faces centred; depth 0.410).
        "Q1": .init(width: 0.580, height: 0.308, depth: 0.410,
                    frontHeight: 0.308, rearHeight: 0.200,
                    frontWidth: 0.580, rearWidth: 0.580),
        "Q7": .init(width: 0.580, height: 0.308, depth: 0.410,
                    frontHeight: 0.308, rearHeight: 0.308,
                    frontWidth: 0.580, rearWidth: 0.470),
        "Q7PS": .init(width: 0.308, height: 0.580, depth: 0.410,
                      frontHeight: 0.580, rearHeight: 0.470,
                      frontWidth: 0.308, rearWidth: 0.308),
        "Q10": .init(width: 0.308, height: 0.580, depth: 0.410,
                     frontHeight: 0.580, rearHeight: 0.470,
                     frontWidth: 0.308, rearWidth: 0.308),
        "Q10PS": .init(width: 0.308, height: 0.580, depth: 0.410,
                       frontHeight: 0.580, rearHeight: 0.470,
                       frontWidth: 0.308, rearWidth: 0.308),
        "V7P": .init(width: 0.308, height: 0.700, depth: 0.466,
                     frontHeight: 0.700, rearHeight: 0.580),
        "V10P": .init(width: 0.308, height: 0.700, depth: 0.466,
                      frontHeight: 0.700, rearHeight: 0.580),
        "Y7P": .init(width: 0.257, height: 0.580, depth: 0.34058,
                     frontHeight: 0.580, rearHeight: 0.489),
        "Y10P": .init(width: 0.257, height: 0.580, depth: 0.34058,
                      frontHeight: 0.580, rearHeight: 0.491),
        "T10PS": .init(width: 0.200, height: 0.470, depth: 0.300,
                       frontHeight: 0.470, rearHeight: 0.470,
                       frontWidth: 0.200, rearWidth: 0.113),
        "M2": .init(width: 0.680, height: 0.419, depth: 0.560),
        "M4": .init(width: 0.580, height: 0.363, depth: 0.505),
        "M6": .init(width: 0.486, height: 0.332, depth: 0.455),
        "MAX": .init(width: 0.580, height: 0.392, depth: 0.507),
        "MAX2": .init(width: 0.580, height: 0.354, depth: 0.496),
        "AL60": .init(width: 0.700, height: 0.33106, depth: 0.340),
        "AL90": .init(width: 0.700, height: 0.33106, depth: 0.340),
        "AL60HOR": .init(width: 0.33106, height: 0.700, depth: 0.340),
        "AL90HOR": .init(width: 0.33106, height: 0.700, depth: 0.340),
        "LINEAR": .init(width: 0.120, height: 0.150, depth: 0.102),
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
        "KSLSUBUPRIGHT": .init(width: 0.450, height: 1.000, depth: 0.89625),
        "SLSUB": .init(width: 1.300, height: 0.580, depth: 0.976),
        "SLSUBUPRIGHT": .init(width: 0.580, height: 1.300, depth: 0.97625),
        "SLGSUB": .init(width: 1.300, height: 0.580, depth: 0.976),
        "E15SUB": .init(width: 0.530, height: 0.426, depth: 0.550),
        "E18SUB": .init(width: 0.580, height: 0.580, depth: 0.620)
    ]
}
