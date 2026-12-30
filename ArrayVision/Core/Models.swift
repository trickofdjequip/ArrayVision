import Foundation
import simd

// MARK: - Project format

enum ProjectFormat: String, Codable, CaseIterable, Sendable {
    case soundvision
    case arrayCalc

    var title: String {
        switch self {
        case .soundvision: return "Soundvision"
        case .arrayCalc: return "ArrayCalc"
        }
    }

    var shortTitle: String {
        switch self {
        case .soundvision: return "SV"
        case .arrayCalc: return "AC"
        }
    }

    var fileExtensions: [String] {
        switch self {
        case .soundvision: return ["xmlp", "xmls"]
        case .arrayCalc: return ["dbpr"]
        }
    }

    var icon: String {
        switch self {
        case .soundvision: return "waveform.path"
        case .arrayCalc: return "cube.transparent"
        }
    }

    var coordinateHint: String {
        switch self {
        case .soundvision: return "X — width, Y — depth, Z — height"
        case .arrayCalc: return "X — depth, Y — width, Z — height"
        }
    }
}

// MARK: - Geometry primitives

struct ScenePoint: Codable, Hashable, Sendable {
    var x: Double
    var y: Double
    var z: Double

    static let zero = ScenePoint(x: 0, y: 0, z: 0)

    init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    var simd: SIMD3<Double> { SIMD3(x, y, z) }

    init(_ value: SIMD3<Double>) {
        self.init(x: value.x, y: value.y, z: value.z)
    }

    static func + (lhs: ScenePoint, rhs: ScenePoint) -> ScenePoint {
        ScenePoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y, z: lhs.z + rhs.z)
    }

    static func - (lhs: ScenePoint, rhs: ScenePoint) -> ScenePoint {
        ScenePoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y, z: lhs.z - rhs.z)
    }

    func distance(to other: ScenePoint) -> Double {
        simd_distance(simd, other.simd)
    }
}

struct RGBColor: Codable, Hashable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    var opacityAdjusted: RGBColor {
        RGBColor(red: min(1, red * 1.1), green: min(1, green * 1.1), blue: min(1, blue * 1.1))
    }
}

enum VenueKind: String, Codable, Sendable {
    case plane
    case box
    case surface
    case balcony
    case revolution
    case other

    var title: String {
        switch self {
        case .plane: return "Plane"
        case .box: return "Volume"
        case .surface: return "Surface"
        case .balcony: return "Balcony / audience area"
        case .revolution: return "Revolved solid"
        case .other: return "Object"
        }
    }

    var shortTitle: String {
        switch self {
        case .plane: return "Plane"
        case .box: return "Volume"
        case .surface: return "Surface"
        case .balcony: return "Balcony"
        case .revolution: return "Revolved"
        case .other: return "Object"
        }
    }
}

struct VenueMesh: Codable, Identifiable, Sendable {
    var id: String
    var name: String
    var group: String
    var kind: VenueKind
    /// Vertices in the app's render space (Y is up).
    var points: [ScenePoint]
    /// Triangle indices into `points`.
    var triangles: [Int]
    var color: RGBColor?
    var enabled: Bool

    var triangleCount: Int { triangles.count / 3 }

    var bounds: WorldBounds? {
        WorldBounds(points: points)
    }
}

// MARK: - Loudspeakers

struct SpeakerElement: Codable, Identifiable, Sendable {
    var id: String
    var index: Int
    var model: String
    /// Exact or estimated render-space position (Y is up).
    var position: ScenePoint?
    /// Coordinates in the source project's native coordinate system.
    var nativePosition: ScenePoint?
    var pan: Double?
    /// Downward pitch in degrees, used for the 3D orientation.
    var tilt: Double?
    var roll: Double?
    /// The vertical angle as it is presented by the source application.
    var nativeTilt: Double?
    /// Splay to the previous element in the array, degrees.
    var splay: Double?
    /// Absolute tilt computed from cumulative splay (Soundvision).
    var cumulativeTilt: Double?
    var delayMs: Double?
    var levelDB: Double?
    var muted: Bool
    var positionIsEstimated: Bool
    var amplifierName: String?
    var amplifierModel: String?
    var amplifierChannel: Int?
    var channelName: String?
    var linkedTo: Int?
}

struct Rig: Codable, Identifiable, Sendable {
    var id: String
    var name: String
    var group: String
    var model: String
    var kind: String
    var mounting: String?
    /// Render-space position (Y is up).
    var position: ScenePoint?
    /// Coordinates in the source project's native coordinate system.
    var nativePosition: ScenePoint?
    var pan: Double?
    var tilt: Double?
    var roll: Double?
    var nativeTilt: Double?
    var nominalDispersion: Double?
    var colorIndex: Int
    var elements: [SpeakerElement]
    var notes: [String]
    var rigging: RiggingInfo?
    /// Bottom elevation / lowest edge above the floor, metres. Stored from
    /// ArrayCalc HeightLowestEdge or computed from Soundvision elements.
    var bottomElevation: Double? = nil

    var speakerCount: Int { elements.count }

    var hasDetailedCoordinates: Bool {
        elements.contains { $0.nativePosition != nil }
    }

    /// Display-only mounting label. The stored values stay in the source
    /// project's terms because 3D placement checks them with `contains`.
    var displayMounting: String? {
        guard let mounting else { return nil }
        if mounting.contains("На полу") { return "Ground" }
        if mounting.contains("Подвес") { return "Flown" }
        return mounting
    }
}

/// One `rigging_element` child of a Soundvision cluster. A cluster may carry
/// several (a bumper plus a pull-back bracket, or an L2 bar plus its bumper).
/// The primary element is mirrored in `RiggingInfo`'s top-level fields.
struct RiggingElementInfo: Codable, Hashable, Sendable {
    /// Model string exactly as stored in the project (for example
    /// `K2-BUMP_HoleA_1xK2-BAR_Inv` or `KARA-PULLBACK`).
    var model: String
    var configuration: String? = nil
    var motorConfiguration: String? = nil
    /// Child index inside `<elements>`.
    var elementIndex: Int? = nil
    /// Number of enclosures ordered before this rigging element. `0` means it
    /// belongs to the top (flown) or base (stacked) stack.
    var precedingEnclosures: Int? = nil
    var frameModel: String? = nil
    var hole: String? = nil
    var framePosition: String? = nil
    var inverted: Bool = false
    var barModel: String? = nil
    var barCount: Int? = nil
}

/// Bumper/flying-frame information. Soundvision stores it in the rigging
/// element model string; ArrayCalc stores it in the FlyingFrames table.
struct RiggingInfo: Codable, Hashable, Sendable {
    // Soundvision
    var frameModel: String? = nil
    var hole: String? = nil
    var framePosition: String? = nil
    var configuration: String? = nil
    var inverted: Bool = false
    var pickupHoles: [Double]? = nil
    var barModel: String? = nil
    var barCount: Int? = nil
    /// All rigging elements of the cluster in document order.
    var elements: [RiggingElementInfo]? = nil
    /// Pickup hole numbers in the project's original left/right order.
    var motorPositions: [Double]? = nil
    var motorConfiguration: String? = nil

    // ArrayCalc
    var frameName: String? = nil
    var frameAngle: Double? = nil
    var frontHole: Double? = nil
    var rearHole: Double? = nil
    var singleHole: Double? = nil
    var frontPickPosition: Double? = nil
    var rearPickPosition: Double? = nil
    var singlePickPosition: Double? = nil
    var totalWeight: Double? = nil
    var note: String? = nil

    var isEmpty: Bool {
        frameModel == nil && frameName == nil && hole == nil &&
        frameAngle == nil && frontHole == nil && rearHole == nil &&
        (pickupHoles?.isEmpty ?? true) && barModel == nil &&
        (elements?.isEmpty ?? true)
    }

    var isSoundvisionStyle: Bool {
        frameModel != nil || hole != nil || configuration != nil || barModel != nil ||
        !(elements?.isEmpty ?? true)
    }

    var holeNumber: Int? {
        guard let hole, !hole.isEmpty else { return nil }
        return Int(hole)
    }
}

// MARK: - Project document

struct ProjectDocument: Codable, Identifiable, Sendable {
    var id: UUID
    var name: String
    var sourceFileName: String
    var format: ProjectFormat
    var importedAt: Date
    var modifiedAt: Date?
    var author: String?
    var comment: String?
    var appVersion: String?
    var rigs: [Rig]
    var venue: [VenueMesh]
    var warnings: [String]
    /// Parser/cache schema version used when this document was produced.
    var dataVersion: Int? = nil
    /// True when cached parsed data predates the current parser and the
    /// original source file is no longer available for automatic refresh.
    var needsReimport: Bool? = nil

    var speakerCount: Int { rigs.reduce(0) { $0 + $1.speakerCount } }

    var rigCount: Int { rigs.count }

    var groupNames: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for rig in rigs where !rig.group.isEmpty {
            if seen.insert(rig.group).inserted { result.append(rig.group) }
        }
        return result
    }

    var worldBounds: WorldBounds? {
        var points: [ScenePoint] = []
        for mesh in venue { points.append(contentsOf: mesh.points) }
        for rig in rigs {
            if let position = rig.position { points.append(position) }
            for element in rig.elements {
                if let position = element.position { points.append(position) }
            }
        }
        return WorldBounds(points: points)
    }

    func rig(withID id: String) -> Rig? {
        rigs.first { $0.id == id }
    }
}

// MARK: - Bounds

struct WorldBounds {
    var min: ScenePoint
    var max: ScenePoint

    init?(points: [ScenePoint]) {
        let finite = points.filter { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }
        guard let first = finite.first else { return nil }
        var minPoint = first
        var maxPoint = first
        for point in finite.dropFirst() {
            minPoint.x = Swift.min(minPoint.x, point.x)
            minPoint.y = Swift.min(minPoint.y, point.y)
            minPoint.z = Swift.min(minPoint.z, point.z)
            maxPoint.x = Swift.max(maxPoint.x, point.x)
            maxPoint.y = Swift.max(maxPoint.y, point.y)
            maxPoint.z = Swift.max(maxPoint.z, point.z)
        }
        min = minPoint
        max = maxPoint
    }

    var center: ScenePoint {
        ScenePoint(x: (min.x + max.x) / 2,
                   y: (min.y + max.y) / 2,
                   z: (min.z + max.z) / 2)
    }

    var size: ScenePoint {
        ScenePoint(x: max.x - min.x, y: max.y - min.y, z: max.z - min.z)
    }

    var radius: Double {
        Swift.max(0.5, simd_length(size.simd) / 2)
    }

    var groundY: Double {
        Swift.min(0, min.y)
    }

    func expanded(by margin: Double) -> WorldBounds {
        var result = self
        result.min = ScenePoint(x: min.x - margin, y: min.y - margin, z: min.z - margin)
        result.max = ScenePoint(x: max.x + margin, y: max.y + margin, z: max.z + margin)
        return result
    }
}

// MARK: - Formatting helpers

enum Format {
    static let en = Locale(identifier: "en_US")

    static func number(_ value: Double, digits: Int = 2) -> String {
        guard value.isFinite else { return "—" }
        let threshold = 0.5 / pow(10, Double(digits))
        let normalized = abs(value) < threshold ? 0 : value
        return String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), normalized)
    }

    static func number(_ value: Double?, digits: Int = 2) -> String {
        guard let value else { return "—" }
        return number(value, digits: digits)
    }

    static func coordinate(_ point: ScenePoint?) -> String {
        guard let point else { return "—" }
        return "\(number(point.x))  \(number(point.y))  \(number(point.z))"
    }

    static func angle(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return number(value, digits: 2) + "°"
    }

    static func hole(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        if abs(value.rounded() - value) < 0.001 {
            return String(format: "%.0f", locale: Locale(identifier: "en_US_POSIX"), value)
        }
        return number(value, digits: 1)
    }

    static func date(_ date: Date?) -> String {
        guard let date else { return "—" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "MMM d, yyyy"
        return formatter.string(from: date)
    }

    static func count(_ count: Int, _ singular: String, _ plural: String) -> String {
        "\(count) \(count == 1 ? singular : plural)"
    }
}
