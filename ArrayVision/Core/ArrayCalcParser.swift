import Foundation
import SQLite3
import simd

struct ArrayCalcParser {
    static func parse(fileURL: URL, fileName: String) throws -> ProjectDocument {
        let database: SQLiteDatabase
        do {
            database = try SQLiteDatabase(path: fileURL.path)
        } catch {
            throw ParserError.database(error.localizedDescription)
        }

        // MARK: Project information

        var projectName = (fileName as NSString).deletingPathExtension
        var author: String?
        var comment: String?
        var appVersion: String?
        var modifiedAt: Date?

        var readInfo = false
        try database.rows("""
            SELECT ProjectName, ProjectDateTime, AuthorName, AuthorDateTime, Comment, AppVersionArrayCalc
            FROM ProjectInformation
            ORDER BY AuthorDateTime DESC
            LIMIT 1
            """) { row in
            guard !readInfo else { return }
            readInfo = true
            if let value = row.text(0), !value.isEmpty { projectName = value }
            author = row.text(2)
            comment = row.text(4)
            appVersion = row.text(5)
            modifiedAt = parseDate(row.text(1)) ?? parseDate(row.text(3))
        }

        // MARK: Source groups

        struct GroupInfo {
            var id: Int
            var type: Int
            var name: String
            var mounting: Int
            var relativeDelay: Double?
            var system: String?
            var verticalAiming: Double?
            var horizontalAiming: Double?
            var originX: Double?
            var originY: Double?
            var originZ: Double?
            var lowestEdge: Double?
            var nominalDispersion: Double?
        }

        var groups: [Int: GroupInfo] = [:]
        try database.rows("""
            SELECT sg.SourceGroupId, sg.Type, sg.Name, sg.Mounting, sg.RelativeDelay,
                   sa.System, sa.VerticalAimingAngle, sa.HorizontalAiming,
                   sa.OriginX, sa.OriginY, sa.OriginZ, sa.HeightLowestEdge, sa.NominalDispersionAngle
            FROM SourceGroups sg
            LEFT JOIN SourceGroupsAdditionalData sa ON sa.SourceGroupId = sg.SourceGroupId
            ORDER BY sg.OrderIndex, sg.SourceGroupId
            """) { row in
            let id = row.int(0)
            groups[id] = GroupInfo(id: id,
                                   type: row.int(1),
                                   name: row.text(2) ?? "Group \(id)",
                                   mounting: row.int(3),
                                   relativeDelay: row.double(4),
                                   system: row.text(5),
                                   verticalAiming: row.double(6),
                                   horizontalAiming: row.double(7),
                                   originX: row.double(8),
                                   originY: row.double(9),
                                   originZ: row.double(10),
                                   lowestEdge: row.double(11),
                                   nominalDispersion: row.double(12))
        }

        // MARK: Amplifiers

        struct DeviceInfo {
            var model: String?
            var name: String?
        }

        var devices: [Int: DeviceInfo] = [:]
        try database.rows("SELECT DeviceId, Model, Name FROM Devices") { row in
            devices[row.int(0)] = DeviceInfo(model: row.text(1), name: row.text(2))
        }

        var channelNames: [String: String] = [:]
        try database.rows("""
            SELECT DeviceId, AmplifierChannel, Name
            FROM AmplifierChannels
            """) { row in
            if let name = row.text(2), !name.isEmpty {
                channelNames["\(row.int(0))-\(row.int(1))"] = name
            }
        }

        // MARK: Flying frames

        struct FrameInfo {
            var displayName: String
            var frameAngle: Double?
            var frontHole: Double?
            var rearHole: Double?
            var singleHole: Double?
            var frontPickPosition: Double?
            var rearPickPosition: Double?
            var singlePickPosition: Double?
            var totalWeight: Double?
        }

        var framesByGroup: [Int: FrameInfo] = [:]
        try database.rows("""
            SELECT SourceGroupId, DisplayName, FrameAngle,
                   FrontPickPointHole, RearPickPointHole, SinglePickPointHole,
                   FrontPickPointPosition, RearPickPointPosition, SinglePickPointPosition,
                   TotalWeight
            FROM FlyingFrames
            ORDER BY SourceGroupId, PositionIndex, FlyingFrameId
            """) { row in
            let groupID = row.int(0)
            guard framesByGroup[groupID] == nil else { return }
            let frontHole = row.double(3) ?? -1
            let rearHole = row.double(4) ?? -1
            let singleHole = row.double(5) ?? -1
            framesByGroup[groupID] = FrameInfo(
                displayName: row.text(1) ?? "Flying frame",
                frameAngle: row.double(2),
                frontHole: frontHole >= 0 ? frontHole : nil,
                rearHole: rearHole >= 0 ? rearHole : nil,
                singleHole: singleHole >= 0 ? singleHole : nil,
                frontPickPosition: frontHole >= 0 ? row.double(6) : nil,
                rearPickPosition: rearHole >= 0 ? row.double(7) : nil,
                singlePickPosition: singleHole >= 0 ? row.double(8) : nil,
                totalWeight: row.double(9)
            )
        }

        // MARK: Cabinets

        struct CabinetRow {
            var id: Int
            var groupID: Int
            var positionIndex: Int
            var horizontal: Double
            var vertical: Double
            var rotation: Double
            var pivot: Double
            var x: Double
            var y: Double
            var z: Double
            var name: String?
            var splay: Double?
            var delay: Double?
            var level: Double?
            var muted: Bool
            var deviceID: Int
            var amplifierChannel: Int
            var linked: Int
        }

        var cabinetsByGroup: [Int: [CabinetRow]] = [:]
        try database.rows("""
            SELECT c.CabinetId, c.SourceGroupId, c.PositionIndex,
                   c.HorizontalAngle, c.VerticalAngle, c.RotationAngle, c.PivotAngle,
                   c.OriginX, c.OriginY, c.OriginZ,
                   d.Name, d.SplayAngle, d.Delay, d.Level, d.Mute,
                   c.DeviceId, c.AmplifierChannel, c.Linked
            FROM Cabinets c
            LEFT JOIN CabinetsAdditionalData d ON d.CabinetId = c.CabinetId
            WHERE c.OriginX IS NOT NULL AND c.OriginY IS NOT NULL AND c.OriginZ IS NOT NULL
            ORDER BY c.SourceGroupId, c.PositionIndex, c.OrderIndex, c.CabinetId
            """) { row in
            guard let x = row.double(7), let y = row.double(8), let z = row.double(9) else { return }
            let cabinet = CabinetRow(id: row.int(0),
                                     groupID: row.int(1),
                                     positionIndex: row.int(2),
                                     horizontal: row.double(3) ?? 0,
                                     vertical: row.double(4) ?? 0,
                                     rotation: row.double(5) ?? 0,
                                     pivot: row.double(6) ?? 0,
                                     x: x, y: y, z: z,
                                     name: row.text(10),
                                     splay: row.double(11),
                                     delay: row.double(12),
                                     level: row.double(13),
                                     muted: row.int(14) != 0,
                                     deviceID: row.int(15),
                                     amplifierChannel: row.int(16),
                                     linked: row.int(17))
            cabinetsByGroup[cabinet.groupID, default: []].append(cabinet)
        }

        // MARK: Rigs

        var rigs: [Rig] = []
        var groupColorIndex: [String: Int] = [:]
        var nextColorIndex = 0

        for group in groups.values.sorted(by: { $0.id < $1.id }) {
            guard group.type != 5 else { continue }
            guard let cabinets = cabinetsByGroup[group.id], !cabinets.isEmpty else { continue }

            let systemName: String
            if let system = group.system?.trimmingCharacters(in: .whitespacesAndNewlines),
               !system.isEmpty, system.lowercased() != "mixed" {
                systemName = system
            } else {
                systemName = "Other"
            }

            let colorIndex: Int
            if let existing = groupColorIndex[systemName] {
                colorIndex = existing
            } else {
                colorIndex = nextColorIndex
                groupColorIndex[systemName] = nextColorIndex
                nextColorIndex += 1
            }

            // d&b stacked pairs: the upper cabinet's stored origin is its
            // rear-bottom rigging connection point. Its body extends forward
            // by `depth` and down by `bottom` from that point; it is not a
            // reversed cardioid. The lower cabinet keeps the normal anchor.
            var stackedPartners: [Int: (depth: Double, bottom: Double)] = [:]
            if group.mounting != 0 {
                for cabinet in cabinets {
                    guard let offset = SpeakerBoxDatabase.stackedPartnerOffset(for: cabinet.name ?? "") else { continue }
                    for other in cabinets where other.id != cabinet.id {
                        let rise = cabinet.z - other.z
                        let horizontal = hypot(cabinet.x - other.x, cabinet.y - other.y)
                        // Any cabinet above the base in the same column can
                        // carry the rear-bottom connection point (3-high
                        // stacks have the top cabinet at 2× the body pitch).
                        if rise > 0.1,
                           abs(horizontal - offset.depth) <= 0.06 {
                            stackedPartners[cabinet.id] = (offset.depth, offset.bottom)
                            break
                        }
                    }
                }
            }

            var elements: [SpeakerElement] = []
            var previousVertical: Double?
            for (index, cabinet) in cabinets.enumerated() {
                let native = ScenePoint(x: cabinet.x, y: cabinet.y, z: cabinet.z)
                // ArrayCalc: X = depth, Y = width, Z = height.
                // Render space: Y up, Z = depth, X = width.
                var render = ScenePoint(x: cabinet.y, y: cabinet.z, z: cabinet.x)
                if let partner = stackedPartners[cabinet.id] {
                    let yaw = cabinet.horizontal * .pi / 180
                    render.x += partner.depth * sin(yaw)
                    render.z += partner.depth * cos(yaw)
                    render.y -= partner.bottom
                }
                let device = devices[cabinet.deviceID]
                let channelName = cabinet.amplifierChannel > 0
                    ? channelNames["\(cabinet.deviceID)-\(cabinet.amplifierChannel)"]
                    : nil
                var splay = cabinet.splay
                if splay == nil, let previousVertical {
                    splay = abs(previousVertical - cabinet.vertical)
                }
                previousVertical = cabinet.vertical
                elements.append(SpeakerElement(id: "ac-\(cabinet.id)",
                                               index: index + 1,
                                               model: cabinet.name ?? "—",
                                               position: render,
                                               nativePosition: native,
                                               pan: cabinet.horizontal,
                                               tilt: -cabinet.vertical,
                                               roll: cabinet.rotation,
                                               nativeTilt: cabinet.vertical,
                                               splay: splay,
                                               cumulativeTilt: nil,
                                               delayMs: cabinet.delay.map { $0 * 1000 },
                                               levelDB: cabinet.level,
                                               muted: cabinet.muted,
                                               positionIsEstimated: false,
                                               amplifierName: device?.name,
                                               amplifierModel: device?.model,
                                               amplifierChannel: cabinet.amplifierChannel > 0 ? cabinet.amplifierChannel : nil,
                                               channelName: channelName,
                                               linkedTo: cabinet.linked > 0 ? cabinet.linked : nil))
            }

            let first = cabinets[0]
            let names = Array(Set(cabinets.compactMap { $0.name })).sorted()
            let model = names.isEmpty ? "—" : names.joined(separator: " · ")
            let kind = kindTitle(type: group.type)
            let mounting = group.mounting == 0 ? "Подвес" : "На полу"
            let nativePosition = ScenePoint(x: first.x, y: first.y, z: first.z)
            let renderPosition = ScenePoint(x: first.y, y: first.z, z: first.x)

            var notes: [String] = []
            let splayTotal = cabinets.compactMap(\.splay).reduce(0, +)
            if splayTotal > 0.0001 {
                notes.append("Total splay: \(Format.number(splayTotal))°")
            }
            if let dispersion = group.nominalDispersion, dispersion > 0.0001 {
                notes.append("Nominal dispersion: \(Format.number(dispersion))°")
            }
            if let delay = group.relativeDelay, abs(delay) > 0.0001 {
                notes.append("Relative delay: \(Format.number(delay * 1000)) ms")
            }
            if let vertical = group.verticalAiming, abs(vertical) > 0.0001 {
                notes.append("Array aiming: \(Format.number(vertical))°")
            } else if let horizontal = group.horizontalAiming, abs(horizontal) > 0.0001 {
                notes.append("Horizontal aiming: \(Format.number(horizontal))°")
            }

            let frameInfo = framesByGroup[group.id]
            let rigging = frameInfo.map {
                RiggingInfo(frameName: $0.displayName,
                            frameAngle: $0.frameAngle,
                            frontHole: $0.frontHole,
                            rearHole: $0.rearHole,
                            singleHole: $0.singleHole,
                            frontPickPosition: $0.frontPickPosition,
                            rearPickPosition: $0.rearPickPosition,
                            singlePickPosition: $0.singlePickPosition,
                            totalWeight: $0.totalWeight)
            }

            rigs.append(Rig(id: "ac-group-\(group.id)",
                            name: group.name,
                            group: systemName,
                            model: model,
                            kind: kind,
                            mounting: mounting,
                            position: renderPosition,
                            nativePosition: nativePosition,
                            pan: first.horizontal,
                            tilt: -first.vertical,
                            roll: first.rotation,
                            nativeTilt: first.vertical,
                            nominalDispersion: group.nominalDispersion,
                            colorIndex: colorIndex,
                            elements: elements,
                            notes: notes,
                            rigging: rigging,
                            bottomElevation: group.lowestEdge))
        }

        // MARK: Venue objects

        struct VenueRow {
            var id: Int
            var name: String
            var shape: Int
            var planeType: Int
            var enabled: Bool
            var color: UInt32?
            var originX: Double
            var originY: Double
            var originZ: Double
            var rotationX: Double
            var rotationY: Double
            var rotationZ: Double
            var scaleX: Double
            var scaleY: Double
            var scaleZ: Double
        }

        var objects: [VenueRow] = []
        try database.rows("""
            SELECT VenueObjectId, Name, Shape, PlaneType, Enabled, Color,
                   OriginX, OriginY, OriginZ, RotationX, RotationY, RotationZ,
                   ScaleX, ScaleY, ScaleZ
            FROM VenueObjects
            ORDER BY OrderIndex, VenueObjectId
            """) { row in
            objects.append(VenueRow(id: row.int(0),
                                    name: row.text(1) ?? "Object",
                                    shape: row.int(2),
                                    planeType: row.int(3),
                                    enabled: row.int(4) != 0,
                                    color: row.uint32(5),
                                    originX: row.double(6) ?? 0,
                                    originY: row.double(7) ?? 0,
                                    originZ: row.double(8) ?? 0,
                                    rotationX: row.double(9) ?? 0,
                                    rotationY: row.double(10) ?? 0,
                                    rotationZ: row.double(11) ?? 0,
                                    scaleX: row.double(12) ?? 1,
                                    scaleY: row.double(13) ?? 1,
                                    scaleZ: row.double(14) ?? 1))
        }

        var pointsByObject: [Int: [ScenePoint]] = [:]
        try database.rows("""
            SELECT VenueObjectId, X, Y, Z
            FROM VenueObjectPoints
            ORDER BY VenueObjectId, PointIndex
            """) { row in
            let id = row.int(0)
            guard let x = row.double(1), let y = row.double(2), let z = row.double(3) else { return }
            pointsByObject[id, default: []].append(ScenePoint(x: x, y: y, z: z))
        }

        var meshes: [VenueMesh] = []
        var skippedObjects = 0
        for object in objects {
            guard object.enabled else { continue }
            guard let localPoints = pointsByObject[object.id], localPoints.count >= 3 else {
                skippedObjects += 1
                continue
            }

            let rotation = rotationMatrix(x: object.rotationX,
                                          y: object.rotationY,
                                          z: object.rotationZ)
            let scale = SIMD3<Double>(object.scaleX, object.scaleY, object.scaleZ)
            let origin = SIMD3<Double>(object.originX, object.originY, object.originZ)

            var nativePoints: [ScenePoint] = []
            nativePoints.reserveCapacity(localPoints.count)
            for point in localPoints {
                let scaled = point.simd * scale
                let rotated = rotation * scaled
                let world = rotated + origin
                nativePoints.append(ScenePoint(world))
            }

            // ArrayCalc (X depth, Y width, Z height) -> render (Y up).
            let renderPoints = nativePoints.map { ScenePoint(x: $0.y, y: $0.z, z: $0.x) }

            var triangles: [Int]
            var kind: VenueKind
            if object.shape == 4 && renderPoints.count == 8 {
                kind = .box
                triangles = boxTriangles()
            } else {
                kind = .plane
                triangles = PolygonTriangulator.triangulate(renderPoints)
            }
            guard !triangles.isEmpty else {
                skippedObjects += 1
                continue
            }

            var color: RGBColor?
            if let raw = object.color {
                color = RGBColor(red: Double((raw >> 16) & 0xFF) / 255,
                                 green: Double((raw >> 8) & 0xFF) / 255,
                                 blue: Double(raw & 0xFF) / 255)
            }

            meshes.append(VenueMesh(id: "ac-\(object.id)",
                                    name: object.name,
                                    group: "Venue",
                                    kind: kind,
                                    points: renderPoints,
                                    triangles: triangles,
                                    color: color,
                                    enabled: true))
        }

        var warnings: [String] = []
        if skippedObjects > 0 {
            warnings.append("Skipped \(skippedObjects) venue objects without geometry.")
        }

        var circularCount = 0
        var ellipsoidalCount = 0
        try? database.rows("SELECT COUNT(*) FROM VenueObjectsCircular") { row in
            circularCount = row.int(0)
        }
        try? database.rows("SELECT COUNT(*) FROM VenueObjectsEllipsoidal") { row in
            ellipsoidalCount = row.int(0)
        }
        if circularCount + ellipsoidalCount > 0 {
            warnings.append("Circular and elliptical venue objects are not displayed yet: \(circularCount + ellipsoidalCount).")
        }

        if rigs.isEmpty && meshes.isEmpty {
            throw ParserError.nothingToRead("No venue or loudspeakers found in the ArrayCalc project.")
        }

        return ProjectDocument(id: UUID(),
                               name: projectName,
                               sourceFileName: fileName,
                               format: .arrayCalc,
                               importedAt: Date(),
                               modifiedAt: modifiedAt,
                               author: author,
                               comment: comment,
                               appVersion: appVersion,
                               rigs: rigs,
                               venue: meshes,
                               warnings: warnings)
    }

    // MARK: - Helpers

    private static func kindTitle(type: Int) -> String {
        switch type {
        case 1: return "Line array"
        case 2: return "Point source"
        case 3: return "Subwoofer group"
        case 4: return "Array"
        default: return "Group"
        }
    }

    private static func parseDate(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value)
    }

    private static func rotationMatrix(x: Double, y: Double, z: Double) -> simd_double3x3 {
        let rx = x * .pi / 180
        let ry = y * .pi / 180
        let rz = z * .pi / 180
        let cx = cos(rx), sx = sin(rx)
        let cy = cos(ry), sy = sin(ry)
        let cz = cos(rz), sz = sin(rz)

        let mx = simd_double3x3(rows: [
            SIMD3(1, 0, 0),
            SIMD3(0, cx, -sx),
            SIMD3(0, sx, cx)
        ])
        let my = simd_double3x3(rows: [
            SIMD3(cy, 0, sy),
            SIMD3(0, 1, 0),
            SIMD3(-sy, 0, cy)
        ])
        let mz = simd_double3x3(rows: [
            SIMD3(cz, -sz, 0),
            SIMD3(sz, cz, 0),
            SIMD3(0, 0, 1)
        ])
        return mz * my * mx
    }

    private static func boxTriangles() -> [Int] {
        [
            0, 2, 1, 0, 3, 2,          // bottom
            4, 5, 6, 4, 6, 7,          // top
            0, 1, 5, 0, 5, 4,          // side 1
            1, 2, 6, 1, 6, 5,          // side 2
            2, 3, 7, 2, 7, 6,          // side 3
            3, 0, 4, 3, 4, 7           // side 4
        ]
    }
}

// MARK: - SQLite wrapper

final class SQLiteDatabase {
    private var handle: OpaquePointer?

    init(path: String) throws {
        let result = sqlite3_open_v2(path, &handle, SQLITE_OPEN_READONLY, nil)
        guard result == SQLITE_OK else {
            let message = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "code \(result)"
            if let handle { sqlite3_close(handle) }
            self.handle = nil
            throw ParserError.database(message)
        }
        sqlite3_busy_timeout(handle, 2_000)
    }

    deinit {
        if let handle { sqlite3_close(handle) }
    }

    func rows(_ sql: String, _ body: (Row) throws -> Void) throws {
        guard let handle else { throw ParserError.database("database not open") }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else {
            throw ParserError.database(String(cString: sqlite3_errmsg(handle)))
        }
        defer { sqlite3_finalize(statement) }

        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_ROW {
                try body(Row(statement: statement))
            } else if step == SQLITE_DONE {
                break
            } else {
                throw ParserError.database(String(cString: sqlite3_errmsg(handle)))
            }
        }
    }
}

struct Row {
    let statement: OpaquePointer

    func int(_ index: Int32) -> Int {
        Int(sqlite3_column_int64(statement, index))
    }

    func uint32(_ index: Int32) -> UInt32? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
        return UInt32(bitPattern: Int32(truncatingIfNeeded: sqlite3_column_int64(statement, index)))
    }

    func double(_ index: Int32) -> Double? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
        return sqlite3_column_double(statement, index)
    }

    func text(_ index: Int32) -> String? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL,
              let pointer = sqlite3_column_text(statement, index) else { return nil }
        return String(cString: pointer)
    }
}
