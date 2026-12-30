import Foundation
import simd

struct SoundvisionParser {
    static func parse(data: Data,
                      fileName: String,
                      modifiedAt: Date? = nil) throws -> ProjectDocument {
        let xmlData = try SoundvisionCrypto.decryptedXML(from: data)
        let root = try XMLTreeBuilder.parse(data: xmlData)
        guard root.name == "project" else { throw ParserError.notAProject }

        var warnings: [String] = []
        let projectName = (fileName as NSString).deletingPathExtension
        let version = root.first("version")?.attributes["marketing"] ?? root.firstText("version")

        var meshes: [VenueMesh] = []
        var meshCounter = 0
        if let scene = root.first("scene"), let children = scene.first("children") {
            var groupColorIndex: [String: Int] = [:]
            var nextColorIndex = 0
            for child in children.children {
                parseSceneNode(child,
                               inheritedGroup: nil,
                               meshes: &meshes,
                               meshCounter: &meshCounter,
                               groupColorIndex: &groupColorIndex,
                               nextColorIndex: &nextColorIndex,
                               warnings: &warnings)
            }
        }

        var rigs: [Rig] = []
        let amplifierLinks = parseAmplifierLinks(root)
        if let physical = root.first("physical_configuration"),
           let groups = physical.first("children") {
            var groupColorIndex: [String: Int] = [:]
            var nextColorIndex = 0
            for group in groups.children where group.name == "group" {
                parsePhysicalGroup(group,
                                   parentName: nil,
                                   rigs: &rigs,
                                   groupColorIndex: &groupColorIndex,
                                   nextColorIndex: &nextColorIndex,
                                   amplifierLinks: amplifierLinks,
                                   warnings: &warnings)
            }
        }

        if rigs.isEmpty && meshes.isEmpty {
            throw ParserError.nothingToRead("No venue or loudspeakers found in the Soundvision project.")
        }

        return ProjectDocument(id: UUID(),
                               name: projectName.isEmpty ? "Soundvision" : projectName,
                               sourceFileName: fileName,
                               format: .soundvision,
                               importedAt: Date(),
                               modifiedAt: modifiedAt,
                               author: nil,
                               comment: nil,
                               appVersion: version,
                               rigs: rigs,
                               venue: meshes,
                               warnings: warnings)
    }

    // MARK: - Scene

    private static func parseSceneNode(_ node: XMLNode,
                                       inheritedGroup: String?,
                                       meshes: inout [VenueMesh],
                                       meshCounter: inout Int,
                                       groupColorIndex: inout [String: Int],
                                       nextColorIndex: inout Int,
                                       warnings: inout [String]) {
        switch node.name {
        case "group":
            let name = node.firstText("name") ?? "Venue"
            let group = inheritedGroup.map { "\($0) / \(name)" } ?? name
            if groupColorIndex[group] == nil {
                groupColorIndex[group] = nextColorIndex
                nextColorIndex += 1
            }
            guard let children = node.first("children") else { return }
            for child in children.children {
                parseSceneNode(child,
                               inheritedGroup: group,
                               meshes: &meshes,
                               meshCounter: &meshCounter,
                               groupColorIndex: &groupColorIndex,
                               nextColorIndex: &nextColorIndex,
                               warnings: &warnings)
            }

        case "surface":
            // Soundvision's venue scene displays every surface of its scene
            // groups regardless of the per-surface <visible> flag: CAD
            // imports such as Korti Basta keep whole layers (Stage Deck,
            // Scaffolding, Truss, Балки) marked visible=0 while the
            // Soundvision view still shows them, giving the stage its full
            // structure under the top beams and around the FX jets.
            guard !(node.first("disabled")?.boolValue ?? false) else { return }
            guard let mesh = surfaceMesh(node,
                                         group: inheritedGroup ?? "Venue",
                                         counter: meshCounter) else { return }
            meshes.append(mesh)
            meshCounter += 1

        case "balcony":
            guard isVisible(node) else { return }
            let group = inheritedGroup ?? "Venue"
            if let mesh = balconyMesh(node,
                                      group: group,
                                      counter: meshCounter,
                                      warnings: &warnings) {
                meshes.append(mesh)
                meshCounter += 1
            }

        case "revolution":
            guard isVisible(node) else { return }
            let group = inheritedGroup ?? "Venue"
            if let mesh = revolutionMesh(node,
                                         group: group,
                                         counter: meshCounter,
                                         warnings: &warnings) {
                meshes.append(mesh)
                meshCounter += 1
            }

        default:
            // Some scene containers group objects without a <children> wrapper.
            if let children = node.first("children") {
                for child in children.children {
                    parseSceneNode(child,
                                   inheritedGroup: inheritedGroup,
                                   meshes: &meshes,
                                   meshCounter: &meshCounter,
                                   groupColorIndex: &groupColorIndex,
                                   nextColorIndex: &nextColorIndex,
                                   warnings: &warnings)
                }
            }
        }
    }

    /// Sources use <visible> as the real hide flag; <enabled> only excludes
    /// them from acoustic calculation and must not remove them from 3D.
    private static func isSourceVisible(_ node: XMLNode) -> Bool {
        if let visible = node.first("visible")?.boolValue, !visible { return false }
        if let disabled = node.first("disabled")?.boolValue, disabled { return false }
        return true
    }

    private static func isVisible(_ node: XMLNode) -> Bool {
        // In Soundvision, <enabled> often controls acoustic/calculation use,
        // not visibility. Many visible room surfaces have enabled = 0.
        // <visible> hides a surface, but a surface can also be an active
        // audience area: Soundvision still draws it even when the raw surface
        // object is marked invisible (common for imported CAD venue geometry).
        if let visible = node.first("visible")?.boolValue, !visible {
            if node.name == "surface",
               let audience = node.first("audience"),
               audience.first("visible")?.boolValue == true,
               audience.first("enabled")?.boolValue != false {
                // Audience area is active - keep the surface.
            } else {
                return false
            }
        }
        if let disabled = node.first("disabled")?.boolValue, disabled { return false }
        return true
    }

    private static func surfaceMesh(_ node: XMLNode, group: String, counter: Int) -> VenueMesh? {
        guard let pointsNode = node.first("points") else { return nil }
        var points: [ScenePoint] = []
        for pointNode in pointsNode.all("point") {
            if let position = pointNode.first("position")?.point() {
                points.append(position)
            }
        }
        guard points.count >= 3 else { return nil }
        let triangles = PolygonTriangulator.triangulate(points)
        guard !triangles.isEmpty else { return nil }
        return VenueMesh(id: "sv-\(counter)",
                         name: node.firstText("name") ?? "Surface",
                         group: group,
                         kind: .surface,
                         points: points,
                         triangles: triangles,
                         color: nil,
                         enabled: true)
    }

    // MARK: - Balcony

    private static func balconyMesh(_ node: XMLNode,
                                    group: String,
                                    counter: Int,
                                    warnings: inout [String]) -> VenueMesh? {
        guard let profile = profilePoints(node) else { return nil }
        guard profile.count >= 2 else { return nil }

        let frontWidth = node.first("front_width")?.doubleValue ?? 0
        let rearWidth = node.first("rear_width")?.doubleValue ?? frontWidth
        let discretization = max(1, node.first("discretization")?.intValue ?? 1)
        let (angle, translation) = initTransform(node)

        let d0 = profile[0].x
        let d1 = profile[profile.count - 1].x
        let depthSpan = d1 - d0
        let widthDelta = rearWidth - frontWidth
        let eps = 1e-9

        var curved = discretization > 1 && abs(widthDelta) > eps && abs(depthSpan) > eps
        var totalAngle = 0.0
        var baseRadius = 0.0

        if curved {
            let sinHalf = widthDelta / (2 * depthSpan)
            if abs(sinHalf) > 1 + 1e-7 {
                warnings.append("Balcony \"\(node.firstText("name") ?? "")\" has invalid geometry.")
                return nil
            }
            let clamped = min(1, max(-1, sinHalf))
            totalAngle = 2 * asin(clamped)
            if abs(clamped) < eps {
                curved = false
            } else {
                baseRadius = frontWidth / (2 * sinHalf)
            }
        }

        func localPoint(depth: Double, height: Double, j: Int) -> SIMD3<Double> {
            let t = Double(j) / Double(discretization)
            if curved {
                let theta = -totalAngle / 2 + totalAngle * t
                // Soundvision profiles use absolute depth from the object
                // origin. Upper tiers often start at depth > 0, so the whole
                // arc is shifted outward by d0 while keeping chord widths.
                let radius = baseRadius + (depth - d0)
                return SIMD3(radius * sin(theta), height, radius * cos(theta) - baseRadius + d0)
            } else {
                let u: Double
                if abs(depthSpan) > eps { u = (depth - d0) / depthSpan } else { u = 0 }
                let width = frontWidth + (rearWidth - frontWidth) * u
                return SIMD3(-width / 2 + width * t, height, depth)
            }
        }

        var points: [ScenePoint] = []
        var triangles: [Int] = []

        func addQuad(_ internalPoints: [SIMD3<Double>]) {
            let start = points.count
            for p in internalPoints {
                points.append(ScenePoint(applyInternalTransform(p, angle: angle, translation: translation)))
            }
            triangles.append(contentsOf: [start, start + 1, start + 2,
                                          start, start + 2, start + 3])
        }

        for profileIndex in 0..<(profile.count - 1) {
            let a = profile[profileIndex]
            let b = profile[profileIndex + 1]
            for segment in 0..<discretization {
                addQuad([
                    localPoint(depth: a.x, height: a.y, j: segment),
                    localPoint(depth: b.x, height: b.y, j: segment),
                    localPoint(depth: b.x, height: b.y, j: segment + 1),
                    localPoint(depth: a.x, height: a.y, j: segment + 1)
                ])
            }
        }

        guard !triangles.isEmpty else { return nil }
        return VenueMesh(id: "sv-\(counter)",
                         name: node.firstText("name") ?? "Balcony",
                         group: group,
                         kind: .balcony,
                         points: points,
                         triangles: triangles,
                         color: nil,
                         enabled: true)
    }

    // MARK: - Revolution

    private static func revolutionMesh(_ node: XMLNode,
                                       group: String,
                                       counter: Int,
                                       warnings: inout [String]) -> VenueMesh? {
        guard let profile = profilePoints(node) else { return nil }
        guard profile.count >= 2 else { return nil }

        let circular = (node.first("circular_cone")?.intValue ?? 0) == 1
        guard let describedAngle = node.first("angle")?.doubleValue else { return nil }
        let discretization = max(1, node.first("discretization")?.intValue ?? 1)

        var perpendicularScale = 1.0
        if !circular {
            guard let length = node.first("length")?.doubleValue else { return nil }
            var referenceDepth = profile[profile.count - 1].x
            if abs(referenceDepth) < 1e-12 {
                referenceDepth = profile.map { abs($0.x) }.max() ?? 0
            }
            guard abs(referenceDepth) >= 1e-12 else { return nil }
            perpendicularScale = length / referenceDepth
        }

        let totalAngle = describedAngle * .pi / 180
        let startAngle = -totalAngle / 2
        let (angle, translation) = initTransform(node)

        func localPoint(depth: Double, height: Double, j: Int) -> SIMD3<Double> {
            let theta = startAngle + totalAngle * (Double(j) / Double(discretization))
            let x = depth * perpendicularScale * sin(theta)
            let z = depth * cos(theta)
            return SIMD3(x, height, z)
        }

        var points: [ScenePoint] = []
        var triangles: [Int] = []

        func addQuad(_ internalPoints: [SIMD3<Double>]) {
            let start = points.count
            for p in internalPoints {
                points.append(ScenePoint(applyInternalTransform(p, angle: angle, translation: translation)))
            }
            triangles.append(contentsOf: [start, start + 1, start + 2,
                                          start, start + 2, start + 3])
        }

        for profileIndex in 0..<(profile.count - 1) {
            let a = profile[profileIndex]
            let b = profile[profileIndex + 1]
            for segment in 0..<discretization {
                addQuad([
                    localPoint(depth: a.x, height: a.y, j: segment),
                    localPoint(depth: b.x, height: b.y, j: segment),
                    localPoint(depth: b.x, height: b.y, j: segment + 1),
                    localPoint(depth: a.x, height: a.y, j: segment + 1)
                ])
            }
        }

        guard !triangles.isEmpty else { return nil }
        return VenueMesh(id: "sv-\(counter)",
                         name: node.firstText("name") ?? "Revolved solid",
                         group: group,
                         kind: .revolution,
                         points: points,
                         triangles: triangles,
                         color: nil,
                         enabled: true)
    }

    // MARK: - Scene helpers

    private static func profilePoints(_ node: XMLNode) -> [SIMD2<Double>]? {
        guard let pointsNode = node.first("points") else { return nil }
        let coordinateSystem = node.first("coordinate_system")?.intValue ?? 1
        let observer = node.first("observer")?.numbers() ?? [0, 0]
        let observerDepth = observer.count > 0 ? observer[0] : 0
        let observerHeight = observer.count > 1 ? observer[1] : 0

        var result: [SIMD2<Double>] = []
        for pointNode in pointsNode.all("point") {
            guard let position = pointNode.first("position") else { continue }
            let values = position.numbers()
            guard values.count >= 2 else { continue }
            if coordinateSystem == 2 {
                let angle = values[0] * .pi / 180
                let distance = values[1]
                result.append(SIMD2(observerDepth + distance * cos(angle),
                                    observerHeight + distance * sin(angle)))
            } else {
                result.append(SIMD2(values[0], values[1]))
            }
        }
        return result
    }

    private static func initTransform(_ node: XMLNode) -> (Double, SIMD3<Double>) {
        let angle = node.first("init_angle")?.doubleValue ?? 0
        let values = node.first("init_position")?.numbers() ?? []
        var translation = SIMD3<Double>(0, 0, 0)
        if values.count > 0 { translation.x = values[0] }
        if values.count > 1 { translation.y = values[1] }
        if values.count > 2 { translation.z = values[2] }
        return (angle, translation)
    }

    private static func applyInternalTransform(_ point: SIMD3<Double>,
                                               angle: Double,
                                               translation: SIMD3<Double>) -> SIMD3<Double> {
        let radians = angle * .pi / 180
        let c = cos(radians)
        let s = sin(radians)
        return SIMD3(point.x * c + point.z * s + translation.x,
                     point.y + translation.y,
                     -point.x * s + point.z * c + translation.z)
    }

    // MARK: - Loudspeakers

    private struct AmplifierLink {
        var amplifierName: String
        var channel: Int
        var channelName: String?
        var indices: [Int]
    }

    private static func parseAmplifierLinks(_ root: XMLNode) -> [String: [AmplifierLink]] {
        guard let units = root.first("physical_configuration")?
            .first("amplification")?
            .first("units") else {
            return [:]
        }

        var result: [String: [AmplifierLink]] = [:]
        for unit in units.all("unit") {
            let model = unit.firstText("model") ?? "Amp"
            let ip = unit.firstText("ip")
            let name = ip.flatMap { $0.isEmpty ? nil : "\(model) \($0)" } ?? model
            var offset = 0

            for channelSet in unit.all("channelSet") {
                let firstOutput = channelSet.first("firstOutput")?.intValue ?? offset
                let preset = channelSet.firstText("preset")
                var indices: [Int] = []
                var uid: String?

                for slot in channelSet.all("slot") {
                    for source in slot.all("source") {
                        if uid == nil { uid = source.firstText("uid") }
                        if let text = source.firstText("indices") {
                            indices.append(contentsOf: text
                                .split(whereSeparator: { $0 == " " || $0 == "," || $0 == "\t" })
                                .compactMap { Int($0) })
                        }
                    }
                }

                if let uid, !indices.isEmpty {
                    result[uid, default: []].append(AmplifierLink(amplifierName: name,
                                                                  channel: firstOutput + 1,
                                                                  channelName: preset,
                                                                  indices: indices))
                }
                offset += 2
            }
        }
        return result
    }

    private static func parsePhysicalGroup(_ group: XMLNode,
                                           parentName: String?,
                                           rigs: inout [Rig],
                                           groupColorIndex: inout [String: Int],
                                           nextColorIndex: inout Int,
                                           amplifierLinks: [String: [AmplifierLink]],
                                           warnings: inout [String]) {
        let name = group.firstText("name") ?? "Group"
        let fullName = parentName.map { "\($0) / \(name)" } ?? name
        let colorIndex: Int
        if let existing = groupColorIndex[fullName] {
            colorIndex = existing
        } else {
            colorIndex = nextColorIndex
            groupColorIndex[fullName] = nextColorIndex
            nextColorIndex += 1
        }

        guard let children = group.first("children") else { return }
        for child in children.children {
            switch child.name {
            case "cluster":
                guard isSourceVisible(child) else { continue }
                if let rig = clusterRig(child,
                                        group: fullName,
                                        colorIndex: colorIndex,
                                        amplifierLinks: amplifierLinks[child.firstText("uid") ?? ""] ?? []) {
                    rigs.append(rig)
                }
            case "group":
                parsePhysicalGroup(child,
                                   parentName: fullName,
                                   rigs: &rigs,
                                   groupColorIndex: &groupColorIndex,
                                   nextColorIndex: &nextColorIndex,
                                   amplifierLinks: amplifierLinks,
                                   warnings: &warnings)
            default:
                continue
            }
        }
    }

    private static func clusterRig(_ cluster: XMLNode,
                                   group: String,
                                   colorIndex: Int,
                                   amplifierLinks: [AmplifierLink]) -> Rig? {
        guard let elementsNode = cluster.first("elements") else { return nil }
        let allElements = elementsNode.children
        let enclosureIndices = allElements.indices.filter { allElements[$0].name == "enclosure" }
        guard !enclosureIndices.isEmpty else { return nil }

        let position = cluster.first("position")?.point() ?? .zero
        let orientation = cluster.first("orientation")?.numbers() ?? [0, 0, 0]
        let tilt = orientation.count > 0 ? orientation[0] : 0
        let pan = orientation.count > 1 ? orientation[1] : 0
        let roll = orientation.count > 2 ? orientation[2] : 0

        var interAngles: [Double?] = []
        if let anglesNode = cluster.first("inter_angles") {
            for angleNode in anglesNode.all("angle") {
                interAngles.append(angleNode.doubleValue)
            }
        }

        let configuration = cluster.firstText("configuration") ?? ""
        let deploymentOrientation = Int(cluster.firstText("deployment_orientation") ?? "0") ?? 0
        let isHorizontalDeployment = deploymentOrientation == 1 ||
            configuration.hasPrefix("horizontal")
        let isFlown = configuration.contains("flown") || configuration.contains("hang")
        let mounting = configuration.contains("stack") ? "На полу" : (isFlown ? "Подвес" : nil)

        let clusterModel = SpeakerBoxDatabase.canonicalModel(cluster.firstText("model") ?? "—")
        let compactModel = clusterModel.uppercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
        let isARCSFamily = compactModel.contains("ARCS")
        let isASeries = compactModel.hasPrefix("A10") || compactModel.hasPrefix("A15")
        // Classic ARCS / ARCS II use their own verified row and column rules.
        // ARCS Focus / Wide keep the existing Focus/Wide path.
        let isClassicARCS = compactModel == "ARCS" || compactModel == "ARCSII"
        let isHorizontalRow = isHorizontalDeployment
        let isHorizontalClassicARCS = isHorizontalRow && isClassicARCS
        let isHorizontalARCSRow = isHorizontalRow && isARCSFamily && !isClassicARCS
        let isHorizontalASeriesRow = isHorizontalRow && isASeries

        // inter_angles entries align with <elements> children (including
        // rigging_element). First numeric value is the element's initial
        // offset; later values are increments.
        var relativeSplays: [Double] = []
        var runningSplay = 0.0
        for elementIndex in enclosureIndices {
            let angle = elementIndex < interAngles.count
                ? (interAngles[elementIndex] ?? 0)
                : 0
            runningSplay += angle
            relativeSplays.append(runningSplay)
        }
        let meanSplay = relativeSplays.isEmpty
            ? 0
            : relativeSplays.reduce(0, +) / Double(relativeSplays.count)

        // Classic ARCS horizontal row: front-corner contact chain in local
        // (right, forward) coordinates, anchored on the middle element for
        // odd N, or the shared front corner for even N.
        var classicRowU: [Double] = []
        var classicRowV: [Double] = []
        if isHorizontalClassicARCS, !relativeSplays.isEmpty {
            let rowSize = SpeakerBoxDatabase.size(for: clusterModel)
            let n = relativeSplays.count
            let theta = relativeSplays.map { ($0 - meanSplay) * .pi / 180 }
            let halfSpan = rowSize.frontHeight / 2
            var chain: [SIMD2<Double>] = [SIMD2<Double>(0, 0)]
            var side = 1.0
            for k in 0..<(n - 1) {
                let diff = theta[k + 1] - theta[k]
                if abs(diff) > 1e-9 { side = diff > 0 ? 1 : -1 }
                let r1 = SIMD2<Double>(cos(theta[k]), -sin(theta[k]))
                let r2 = SIMD2<Double>(cos(theta[k + 1]), -sin(theta[k + 1]))
                chain.append(chain[k] + side * halfSpan * (r1 + r2))
            }
            let anchorIndex = n / 2
            let anchor: SIMD2<Double>
            if n % 2 == 0 {
                let r = SIMD2<Double>(cos(theta[anchorIndex]), -sin(theta[anchorIndex]))
                anchor = chain[anchorIndex] - side * halfSpan * r
            } else {
                anchor = chain[anchorIndex]
            }
            for k in 0..<n {
                classicRowU.append(chain[k].x - anchor.x)
                classicRowV.append(chain[k].y - anchor.y)
            }
        }

        // A-series horizontal row: yaw-coupled front-corner contact chain in
        // local (right, forward) coordinates. Each enclosure contributes its
        // own SoundVision placement half-span (Focus/Wide and i/non-i share
        // one height per size) plus the ~4.6 mm joint gap, so mixed rows keep
        // per-element spacing. Odd N anchors on the middle element's
        // front-face centre, even N on the shared front corner of the two
        // middle elements.
        var aSeriesRowU: [Double] = []
        var aSeriesRowV: [Double] = []
        if isHorizontalASeriesRow, !relativeSplays.isEmpty {
            let n = relativeSplays.count
            let theta = relativeSplays.map { ($0 - meanSplay) * .pi / 180 }
            let elementModels: [String] = enclosureIndices.map { elementIndex in
                SpeakerBoxDatabase.canonicalModel(
                    allElements[elementIndex].firstText("model") ?? cluster.firstText("model") ?? "—"
                )
            }
            let halfSpans: [Double] = elementModels.map { model in
                let height = SpeakerBoxDatabase.soundVisionPlacementSize(for: model)?.height
                    ?? SpeakerBoxDatabase.size(for: model).frontHeight
                return (height + 0.0046) / 2
            }
            var chain: [SIMD2<Double>] = [SIMD2<Double>(0, 0)]
            var side = 1.0
            for k in 0..<(n - 1) {
                let diff = theta[k + 1] - theta[k]
                if abs(diff) > 1e-9 { side = diff > 0 ? 1 : -1 }
                let r1 = SIMD2<Double>(cos(theta[k]), -sin(theta[k]))
                let r2 = SIMD2<Double>(cos(theta[k + 1]), -sin(theta[k + 1]))
                chain.append(chain[k] + side * halfSpans[k] * r1 + side * halfSpans[k + 1] * r2)
            }
            let anchorIndex = n / 2
            let anchor: SIMD2<Double>
            if n % 2 == 0 {
                let r = SIMD2<Double>(cos(theta[anchorIndex]), -sin(theta[anchorIndex]))
                anchor = chain[anchorIndex] - side * halfSpans[anchorIndex] * r
            } else {
                anchor = chain[anchorIndex]
            }
            for k in 0..<n {
                aSeriesRowU.append(chain[k].x - anchor.x)
                aSeriesRowV.append(chain[k].y - anchor.y)
            }
        }

        // Rear-corner chain for ARCS Focus/Wide horizontal rows, in local
        // (right, forward) coordinates relative to the stored front-centre.
        var rowHalfU: [Double] = []
        var rowHalfV: [Double] = []
        var oddRowU: [Double] = []
        var oddRowV: [Double] = []
        if isHorizontalARCSRow {
            let rowSize = SpeakerBoxDatabase.size(for: clusterModel)
            let focusDeltaDeg = compactModel.contains("WIDE") ? 30.0 : 15.0
            let delta = focusDeltaDeg * .pi / 180
            let d0 = rowSize.depth * cos(delta / 2)
                + (rowSize.frontHeight - rowSize.rearHeight) / 2 * sin(delta / 2)
            let count = enclosureIndices.count
            let half = max(1, count / 2)
            if count % 2 == 0 {
                var pivotU = 0.0
                var pivotV = 0.0
                for j in 0..<half {
                    let angle = (Double(j) + 0.5) * delta
                    let u = (rowSize.rearHeight / 2) * cos(angle)
                        + rowSize.depth * sin(angle)
                    let v = -(rowSize.rearHeight / 2) * sin(angle)
                        + rowSize.depth * cos(angle)
                    rowHalfU.append(pivotU + u)
                    rowHalfV.append(pivotV + v - d0)
                    pivotU += (rowSize.rearHeight + 0.0069) * cos(angle)
                    pivotV -= (rowSize.rearHeight + 0.0069) * sin(angle)
                }
            } else {
                // Odd N: the middle element's front centre is the stored
                // point; fan out symmetrically from its rear centre.
                var uArr = [Double](repeating: 0, count: count)
                var vArr = [Double](repeating: 0, count: count)
                let R = rowSize.rearHeight
                let D = rowSize.depth
                let g = 0.0069
                var pivotR = SIMD2<Double>(0, -D)
                for j in 1...half {
                    let theta = Double(j) * delta
                    let c = pivotR + SIMD2<Double>((R / 2) * cos(theta) + D * sin(theta),
                                                   -(R / 2) * sin(theta) + D * cos(theta))
                    uArr[half + j] = c.x
                    vArr[half + j] = c.y
                    pivotR += SIMD2<Double>((R + g) * cos(theta), -(R + g) * sin(theta))
                }
                var pivotL = SIMD2<Double>(0, -D)
                for j in 1...half {
                    let theta = -Double(j) * delta
                    let c = pivotL + SIMD2<Double>((R / 2) * cos(theta) + D * sin(theta),
                                                   -(R / 2) * sin(theta) + D * cos(theta))
                    uArr[half - j] = c.x
                    vArr[half - j] = c.y
                    pivotL += SIMD2<Double>((R + g) * cos(theta), -(R + g) * sin(theta))
                }
                oddRowU = uArr
                oddRowV = vArr
            }
        }

        // A rigging element placed between two enclosures (for example
        // M-BUMP between SB18 and KARA II) adds its own stack height to the
        // stack. The height is the full `offsetY + height` of all parts,
        // shared with Scene3DView so the drawn frame/bar stack and the lifted
        // enclosure agree. Consecutive elements at the same boundary occupy
        // one gap (max height). A leading element on a stacked cluster (a base
        // bumper such as M-BUMP / dV-BUMP) lifts the first enclosure.
        var riggingHeightsByBoundary: [Int: Double] = [:]
        var boundaryEnclosureCount = 0
        for child in allElements {
            if child.name == "rigging_element" {
                let height = RiggingFrameDatabase.stackHeight(
                    forModel: child.firstText("model") ?? ""
                )
                riggingHeightsByBoundary[boundaryEnclosureCount] =
                    max(riggingHeightsByBoundary[boundaryEnclosureCount] ?? 0, height)
            } else if child.name == "enclosure" {
                boundaryEnclosureCount += 1
            }
        }
        var riggingGaps: [Int: Double] = [:]
        var enclosureOrdinal = 0
        for (childIndex, child) in allElements.enumerated() {
            guard child.name == "enclosure" else { continue }
            let gap: Double?
            if enclosureOrdinal == 0, !isFlown {
                gap = riggingHeightsByBoundary[0]
            } else if enclosureOrdinal > 0 {
                gap = riggingHeightsByBoundary[enclosureOrdinal]
            } else {
                gap = nil
            }
            if let gap, gap > 0 {
                riggingGaps[childIndex] = gap
            }
            enclosureOrdinal += 1
        }

        var elements: [SpeakerElement] = []
        var reversedIndices: Set<Int> = []
        var cursor = position.simd
        var meshCursor = position.simd
        var meshCenters: [SIMD3<Double>?] = []
        meshCenters.reserveCapacity(enclosureIndices.count)
        var hasMeshesForAllElements = true
        var cumulativeSplay = 0.0
        var index = 0

        for elementIndex in enclosureIndices {
            let element = allElements[elementIndex]
            let model = SpeakerBoxDatabase.canonicalModel(element.firstText("model") ?? cluster.firstText("model") ?? "—")
            let elementConfiguration = element.firstText("configuration") ?? ""
            let elementConfigurationLower = elementConfiguration.lowercased()
            let reversed = elementConfigurationLower.contains("cardioid")
            let size = SpeakerBoxDatabase.size(for: model)
            let mesh = SoundVisionMeshDatabase.mesh(for: model)
            if mesh == nil { hasMeshesForAllElements = false }

            var splay: Double?
            if elementIndex > 0, elementIndex < interAngles.count,
               let value = interAngles[elementIndex] {
                cumulativeSplay += value
                if index > 0 {
                    splay = value
                }
            }

            var elementPan = pan + (reversed ? 180 : 0)
            var elementTilt = tilt + cumulativeSplay
            var elementRoll = roll
            var center: SIMD3<Double>
            var meshCenter: SIMD3<Double>?
            let isXPointSource = model.uppercased().hasPrefix("X")

            if isHorizontalRow {
                let offset = relativeSplays[index] - meanSplay
                elementPan = pan + offset
                elementTilt = tilt
                elementRoll = roll + (elementConfigurationLower.contains("hfdown") ? -90 : 90)

                let u: Double
                let v: Double
                if isHorizontalClassicARCS {
                    u = classicRowU[index]
                    v = classicRowV[index]
                } else if isHorizontalASeriesRow {
                    u = aSeriesRowU[index]
                    v = aSeriesRowV[index]
                } else if isHorizontalARCSRow {
                    if enclosureIndices.count % 2 == 1 {
                        u = oddRowU[index]
                        v = oddRowV[index]
                    } else {
                        let half = max(1, enclosureIndices.count / 2)
                        let j = index < half ? (half - 1 - index) : (index - half)
                        let sign: Double = index < half ? -1 : 1
                        u = sign * rowHalfU[min(j, rowHalfU.count - 1)]
                        v = rowHalfV[min(j, rowHalfV.count - 1)]
                    }
                } else {
                    // Plain side-by-side row: the rolled cabinet's horizontal
                    // width is its front height.
                    let count = Double(enclosureIndices.count)
                    u = (Double(index) - (count - 1) / 2) * size.height
                    v = 0
                }
                // Flown rows hang from their top edge; stacked rows sit on
                // their bottom edge. A-series rows use the SoundVision
                // placement width (A15 .762, A10 .567), not the DB envelope.
                let rowWidth: Double
                if isHorizontalASeriesRow {
                    rowWidth = SpeakerBoxDatabase.soundVisionPlacementSize(for: model)?.width
                        ?? size.width
                } else {
                    rowWidth = size.width
                }
                let yOff = isFlown ? -rowWidth / 2 : rowWidth / 2
                let clusterQuaternion = orientationQuaternion(pan: pan,
                                                              tilt: tilt,
                                                              roll: roll)
                center = position.simd + clusterQuaternion.act(SIMD3<Double>(u, yOff, v))
                if mesh != nil {
                    meshCenter = center
                }
            } else {
                if let gap = riggingGaps[elementIndex], gap > 0 {
                    let gapQuaternion = orientationQuaternion(pan: pan, tilt: tilt, roll: roll)
                    let gapDirection = gapQuaternion.act(SIMD3<Double>(0, isFlown ? -1 : 1, 0))
                    cursor += gapDirection * gap
                    meshCursor += gapDirection * gap
                }
                let stackSiteOffset: Double
                if isClassicARCS {
                    stackSiteOffset = isFlown ? 0 : 11.25
                } else if isFlown {
                    stackSiteOffset = 0
                } else {
                    stackSiteOffset = SpeakerBoxDatabase.stackSiteOffset(for: model)
                }
                elementTilt = tilt + cumulativeSplay - stackSiteOffset
                // Landscape elements with the HF on the right are the same
                // enclosure turned end-for-end (SoundVision element config
                // rotation Z 180), verified for ARCS and A-series.
                if (isARCSFamily || isASeries),
                   elementConfigurationLower.hasPrefix("horizontal"),
                   elementConfigurationLower.contains("hfright") {
                    elementRoll += 180
                }
                // The stack step follows the array axis, so use the base
                // roll; an element's 180° badge flip must not move it.
                let quaternion = orientationQuaternion(pan: elementPan,
                                                       tilt: elementTilt,
                                                       roll: roll)
                let stepDirection = quaternion.act(SIMD3<Double>(0, isFlown ? -1 : 1, 0))
                center = isXPointSource
                    ? cursor
                    : cursor + stepDirection * (size.height / 2)

                // K1 is stacked at the rear edge: the rear faces open by
                // depth*tan(splay) and the hinge gap is ~4.6 mm.
                var stackPitch = SpeakerBoxDatabase.stackPitch(for: model) ?? size.height
                if model.uppercased().hasPrefix("K1") {
                    let nextIndex = elementIndex + 1
                    let nextSplay = nextIndex < interAngles.count ? (interAngles[nextIndex] ?? 0) : 0
                    stackPitch += 0.0046 + size.depth * tan(abs(nextSplay) * .pi / 180)
                }
                if !isXPointSource {
                    cursor += stepDirection * stackPitch
                }

                if let mesh {
                    meshCenter = isXPointSource
                        ? cursor
                        : meshCursor + stepDirection * (mesh.height / 2)
                    // SoundVision stacks taller/deeper cabinets by the renderer
                    // mesh height; KS28 uses its measured rigging pitch.
                    var meshPitch = mesh.height
                    if isASeries, let pitch = SpeakerBoxDatabase.stackPitch(for: model) {
                        meshPitch = pitch
                    }
                    if model.uppercased().hasPrefix("KS28") {
                        meshPitch = 0.5595
                    }
                    if model.uppercased().hasPrefix("K1") {
                        let nextIndex = elementIndex + 1
                        let nextSplay = nextIndex < interAngles.count ? (interAngles[nextIndex] ?? 0) : 0
                        meshPitch += 0.0046 + mesh.depth * tan(abs(nextSplay) * .pi / 180)
                    }
                    if !isXPointSource {
                        meshCursor += stepDirection * meshPitch
                    }
                }
            }
            meshCenters.append(meshCenter)

            if reversed { reversedIndices.insert(index) }
            elements.append(SpeakerElement(id: "\(group)-\(index)",
                                           index: index + 1,
                                           model: model,
                                           position: ScenePoint(center),
                                           nativePosition: nil,
                                           pan: elementPan,
                                           tilt: elementTilt,
                                           roll: elementRoll,
                                           nativeTilt: elementTilt,
                                           splay: splay,
                                           cumulativeTilt: elementTilt,
                                           delayMs: nil,
                                           levelDB: nil,
                                           muted: false,
                                           positionIsEstimated: true,
                                           amplifierName: nil,
                                           amplifierModel: nil,
                                           amplifierChannel: nil,
                                           channelName: nil,
                                           linkedTo: nil))
            index += 1
        }

        for link in amplifierLinks {
            for rawIndex in link.indices {
                guard rawIndex >= 0, rawIndex < elements.count else { continue }
                elements[rawIndex].amplifierName = link.amplifierName
                elements[rawIndex].amplifierChannel = link.channel
                elements[rawIndex].channelName = link.channelName
            }
        }

        // Subwoofer columns are parallel stacks, not one tall column.
        let columnCount = max(1, Int(cluster.firstText("num_columns") ?? "1") ?? 1)
        if columnCount > 1, elements.count % columnCount == 0 {
            let rows = elements.count / columnCount
            let baseQuaternion = orientationQuaternion(pan: pan, tilt: tilt, roll: roll)
            for index in elements.indices {
                let column = index / rows
                let row = index % rows
                let size = SpeakerBoxDatabase.size(for: elements[index].model)
                let rowPitch = SpeakerBoxDatabase.stackPitch(for: elements[index].model) ?? size.height
                let x = (Double(column) - Double(columnCount - 1) / 2) * size.width
                let y = isFlown
                    ? -(size.height / 2 + Double(row) * rowPitch)
                    :  (size.height / 2 + Double(row) * rowPitch)
                let local = SIMD3<Double>(x, y, 0)
                let rotated = baseQuaternion.act(local)
                elements[index].position = ScenePoint(position.simd + rotated)
            }
            if hasMeshesForAllElements {
                for index in elements.indices {
                    let column = index / rows
                    let row = index % rows
                    guard let mesh = SoundVisionMeshDatabase.mesh(for: elements[index].model) else { continue }
                    let rowPitch = elements[index].model.uppercased().hasPrefix("KS28")
                        ? 0.5595
                        : mesh.height
                    let x = (Double(column) - Double(columnCount - 1) / 2) * mesh.width
                    let y = isFlown
                        ? -(mesh.height / 2 + Double(row) * rowPitch)
                        :  (mesh.height / 2 + Double(row) * rowPitch)
                    let local = SIMD3<Double>(x, y, 0)
                    meshCenters[index] = position.simd + baseQuaternion.act(local)
                }
            }
        }

        if !reversedIndices.isEmpty {
            // Reversed cardioids keep the same footprint; shift them in the
            // horizontal plane only, never along the tilted array axis.
            let baseQuaternion = orientationQuaternion(pan: pan, tilt: 0, roll: 0)
            for index in reversedIndices {
                guard index < elements.count,
                      let elementPosition = elements[index].position else { continue }
                let size = SpeakerBoxDatabase.size(for: elements[index].model)
                let shift = baseQuaternion.act(SIMD3<Double>(0, 0, -size.depth))
                elements[index].position = ScenePoint(elementPosition.simd + shift)
            }
        }

        let model = SpeakerBoxDatabase.canonicalModel(cluster.firstText("model") ?? elements.first?.model ?? "—")
        let kind: String
        if elements.count > 1 {
            kind = SpeakerBoxDatabase.isSubwoofer(model) ? "Subwoofer group" : "Line array"
        } else {
            kind = SpeakerBoxDatabase.isSubwoofer(model) ? "Subwoofer" : "Point source"
        }

        let uid = cluster.firstText("uid")
        let rigID = uid ?? "\(group)-\(cluster.firstText("name") ?? UUID().uuidString)"

        // Soundvision UI coordinates: X = -internalX, Y = internalZ, Z = internalY.
        let nativePosition = ScenePoint(x: -position.x, y: position.z, z: position.y)

        var notes: [String] = []
        if cumulativeSplay > 0.0001 {
            notes.append("Total splay: \(Format.number(cumulativeSplay))°")
        }
        if let acoustics = cluster.first("acoustics") {
            if let delay = acoustics.first("delay")?.doubleValue, abs(delay) > 0.0000001 {
                notes.append("Delay: \(Format.number(delay * 1000)) ms")
            }
            if let gain = acoustics.first("gain")?.doubleValue, abs(gain) > 0.0000001 {
                notes.append("Level: \(Format.number(gain)) dB")
            }
        }
        if elements.contains(where: { $0.positionIsEstimated }) {
            notes.append("Cabinet positions are estimated: Soundvision stores the cluster position and angles.")
        }

        let rigging = soundvisionRigging(cluster: cluster, elementsNode: elementsNode)
        let bottomElevation = computedBottomElevation(
            elements,
            meshCenters: hasMeshesForAllElements ? meshCenters : nil
        )

        return Rig(id: rigID,
                   name: cluster.firstText("name") ?? "Array",
                   group: group,
                   model: model,
                   kind: kind,
                   mounting: mounting,
                   position: ScenePoint(position.simd),
                   nativePosition: nativePosition,
                   pan: pan,
                   tilt: tilt,
                   roll: roll,
                   nativeTilt: tilt,
                   nominalDispersion: nil,
                   colorIndex: colorIndex,
                   elements: elements,
                   notes: notes,
                   rigging: rigging,
                   bottomElevation: bottomElevation)
    }

    private static func computedBottomElevation(_ elements: [SpeakerElement],
                                                meshCenters: [SIMD3<Double>?]? = nil) -> Double? {
        if let meshCenters, meshCenters.count == elements.count {
            var minimum = Double.greatestFiniteMagnitude
            var found = false
            var allMeshes = true
            for (index, element) in elements.enumerated() {
                guard let mesh = SoundVisionMeshDatabase.mesh(for: element.model) else {
                    allMeshes = false
                    break
                }
                guard let position = (meshCenters[index] ?? element.position?.simd) else { continue }
                let quaternion = orientationQuaternion(pan: element.pan ?? 0,
                                                       tilt: element.tilt ?? 0,
                                                       roll: element.roll ?? 0)
                let vertices = mesh.vertices
                var offset = 0
                while offset + 2 < vertices.count {
                    let local = SIMD3<Double>(vertices[offset],
                                              vertices[offset + 1],
                                              vertices[offset + 2])
                    let world = position + quaternion.act(local)
                    minimum = min(minimum, world.y)
                    found = true
                    offset += 3
                }
            }
            if allMeshes, found { return minimum }
        }
        return computedBoxBottomElevation(elements)
    }

    private static func computedBoxBottomElevation(_ elements: [SpeakerElement]) -> Double? {
        var minimum = Double.greatestFiniteMagnitude
        var found = false
        for element in elements {
            guard let position = element.position else { continue }
            let size = SpeakerBoxDatabase.size(for: element.model)
            let quaternion = orientationQuaternion(pan: element.pan ?? 0,
                                                   tilt: element.tilt ?? 0,
                                                   roll: element.roll ?? 0)
            let halfWidth = size.width / 2
            let frontHalf = size.frontHeight / 2
            let rearHalf = size.rearHeight / 2
            let depth = size.depth
            let corners: [SIMD3<Double>] = [
                SIMD3(-halfWidth, -frontHalf, 0),
                SIMD3( halfWidth, -frontHalf, 0),
                SIMD3(-halfWidth,  frontHalf, 0),
                SIMD3( halfWidth,  frontHalf, 0),
                SIMD3(-halfWidth, -rearHalf, -depth),
                SIMD3( halfWidth, -rearHalf, -depth),
                SIMD3(-halfWidth,  rearHalf, -depth),
                SIMD3( halfWidth,  rearHalf, -depth)
            ]
            for corner in corners {
                let world = position.simd + quaternion.act(corner)
                minimum = min(minimum, world.y)
                found = true
            }
        }
        return found ? minimum : nil
    }

    // MARK: - Soundvision rigging

    private struct ParsedRiggingModel {
        var frameModel: String
        var hole: String?
        var framePosition: String?
        var inverted: Bool
        var barModel: String?
        var barCount: Int?
    }

    private struct RiggingModelParser {
        /// Splits a Soundvision rigging model string into frame, hole,
        /// inversion flag and pickup-bar fields. Handles forms seen in the
        /// wild: `K2-BUMP_HoleA_1xK2-BAR_Inv`, `M-BUMP_HoleA_2M-BAR`,
        /// `A15-BUMP+MBAR`, `A15-BUMP+MBARInv`, `M-BUMPi_Option1`,
        /// `K1-BUMP_Inv`, `A15-RIGBAR`, `R1014`.
        static func parse(_ raw: String) -> ParsedRiggingModel? {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            let plusParts = trimmed.split(separator: "+", omittingEmptySubsequences: true).map(String.init)
            let base = plusParts.first ?? trimmed
            let plusTokens = Array(plusParts.dropFirst())
            let tokens = base.split(separator: "_", omittingEmptySubsequences: true).map(String.init)
            guard !tokens.isEmpty else { return nil }

            var frameTokens: [String] = []
            var hole: String?
            var positionTokens: [String] = []
            var inverted = false
            var barModel: String?
            var barCount: Int?
            var afterHole = false

            func addBar(name: String, count: Int) {
                if let existing = barModel,
                   existing.caseInsensitiveCompare(name) == .orderedSame {
                    barCount = (barCount ?? 1) + count
                } else {
                    barModel = name
                    barCount = count
                }
            }

            for (index, token) in tokens.enumerated() {
                let upper = token.uppercased()
                if hole == nil, upper.hasPrefix("HOLE"), upper.count > 4 {
                    let suffix = token.dropFirst(4)
                    hole = suffix.isEmpty ? nil : String(suffix)
                    afterHole = true
                    continue
                }
                if upper == "INV" {
                    inverted = true
                    continue
                }
                if afterHole {
                    if let parsedBar = parseBarToken(token) {
                        addBar(name: parsedBar.name, count: parsedBar.count)
                        if parsedBar.inverted { inverted = true }
                    } else {
                        positionTokens.append(token)
                    }
                    continue
                }
                if index == 0 {
                    frameTokens.append(token)
                    continue
                }
                if let parsedBar = parseBarToken(token) {
                    addBar(name: parsedBar.name, count: parsedBar.count)
                    if parsedBar.inverted { inverted = true }
                } else {
                    // Option1, Stacked, SB18i, KARAi ... belong to the model
                    // variant of the frame itself.
                    frameTokens.append(token)
                }
            }

            for token in plusTokens {
                var cleaned = token
                var tokenInverted = false
                if cleaned.uppercased().hasSuffix("INV"), cleaned.count > 3 {
                    tokenInverted = true
                    cleaned = String(cleaned.dropLast(3))
                }
                if let parsedBar = parseBarToken(cleaned) {
                    addBar(name: parsedBar.name, count: parsedBar.count)
                    if parsedBar.inverted || tokenInverted { inverted = true }
                } else if cleaned.uppercased().contains("OPTION") {
                    frameTokens.append(cleaned)
                } else {
                    positionTokens.append(token)
                    if tokenInverted { inverted = true }
                }
            }

            var frameModel = frameTokens.joined(separator: "_")
            if frameModel.isEmpty { frameModel = base }

            // M-BUMP with a hole always carries the M-BAR pickup extension in
            // Soundvision (verified against M-BUMP_HoleA/B renderer types).
            let compactFrame = frameModel.uppercased()
                .replacingOccurrences(of: "-", with: "")
                .replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: "_", with: "")
            if barModel == nil, compactFrame == "MBUMP", hole != nil {
                barModel = "M-BAR"
                barCount = 1
            }

            let position = positionTokens.isEmpty
                ? nil
                : positionTokens.joined(separator: " ")
                    .replacingOccurrences(of: "x", with: "×")
            return ParsedRiggingModel(frameModel: frameModel,
                                      hole: hole,
                                      framePosition: position,
                                      inverted: inverted,
                                      barModel: barModel,
                                      barCount: barCount)
        }

        private static func parseBarToken(_ token: String)
            -> (name: String, count: Int, inverted: Bool)? {
            var value = token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { return nil }
            var inverted = false
            if value.uppercased().hasSuffix("INV"), value.count > 3 {
                inverted = true
                value = String(value.dropLast(3))
            }
            guard value.uppercased().contains("BAR") else { return nil }
            var count = 1
            var name = value
            let chars = Array(value)
            var digitEnd = 0
            while digitEnd < chars.count, chars[digitEnd].isNumber { digitEnd += 1 }
            if digitEnd > 0 {
                if let number = Int(String(chars[0..<digitEnd])) {
                    var remainder = String(chars[digitEnd...])
                    if remainder.lowercased().hasPrefix("x") {
                        remainder = String(remainder.dropFirst())
                    }
                    if !remainder.isEmpty {
                        count = number
                        name = remainder
                    }
                }
            }
            let compact = name.uppercased()
                .replacingOccurrences(of: "-", with: "")
                .replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: "_", with: "")
            if compact == "MBAR" || compact == "MBARINV" {
                name = "M-BAR"
            } else if compact == "MBARI" {
                name = "M-BARi"
            }
            return (name, count, inverted)
        }
    }

    private static func formatRiggingConfiguration(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if value.hasPrefix("flown") {
            let rest = value
                .dropFirst("flown".count)
                .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
                .replacingOccurrences(of: "_", with: " ")
            return rest.isEmpty ? "Flown" : "Flown · \(rest)"
        } else if value.hasPrefix("stacked") {
            let rest = value
                .dropFirst("stacked".count)
                .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
                .replacingOccurrences(of: "_", with: " ")
            return rest.isEmpty ? "Stacked" : "Stacked · \(rest)"
        }
        return value.replacingOccurrences(of: "_", with: " ")
    }

    private static func soundvisionRigging(cluster: XMLNode,
                                           elementsNode: XMLNode) -> RiggingInfo? {
        let allChildren = elementsNode.children
        var riggingEntries: [(childIndex: Int, node: XMLNode, precedingEnclosures: Int)] = []
        var enclosureCount = 0
        for (childIndex, child) in allChildren.enumerated() {
            if child.name == "rigging_element" {
                riggingEntries.append((childIndex, child, enclosureCount))
            } else if child.name == "enclosure" {
                enclosureCount += 1
            }
        }
        // Ignore completely empty <rigging_element> placeholders (no model
        // and no configuration); otherwise they create an empty rigging card.
        riggingEntries = riggingEntries.filter { entry in
            let model = (entry.node.firstText("model") ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let configuration = (entry.node.firstText("configuration") ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return !(model.isEmpty && configuration.isEmpty)
        }
        guard !riggingEntries.isEmpty else { return nil }

        // `rigging_element_index` is the <elements> child index of the
        // primary rigging element. Some files use the index into the rigging
        // element list; accept either when it resolves to a rigging node.
        let requestedIndex = Int(cluster.firstText("rigging_element_index") ?? "")
        var primaryEntry = riggingEntries[0]
        if let requestedIndex, requestedIndex >= 0 {
            if requestedIndex < allChildren.count,
               allChildren[requestedIndex].name == "rigging_element",
               let match = riggingEntries.first(where: { $0.childIndex == requestedIndex }) {
                primaryEntry = match
            } else if requestedIndex < riggingEntries.count {
                primaryEntry = riggingEntries[requestedIndex]
            }
        }

        var elementInfos: [RiggingElementInfo] = []
        for entry in riggingEntries {
            let rawModel = entry.node.firstText("model") ?? ""
            let rawConfiguration = entry.node.firstText("configuration") ?? ""
            let parsed = RiggingModelParser.parse(rawModel)
            elementInfos.append(RiggingElementInfo(
                model: rawModel,
                configuration: formatRiggingConfiguration(rawConfiguration),
                motorConfiguration: entry.node.firstText("motor_configuration"),
                elementIndex: entry.childIndex,
                precedingEnclosures: entry.precedingEnclosures,
                frameModel: parsed?.frameModel,
                hole: parsed?.hole,
                framePosition: parsed?.framePosition,
                inverted: parsed?.inverted ?? false,
                barModel: parsed?.barModel,
                barCount: parsed?.barCount
            ))
        }

        let primaryRaw = primaryEntry.node.firstText("model") ?? ""
        let primaryConfigurationRaw = primaryEntry.node.firstText("configuration") ?? ""
        let primaryParsed = RiggingModelParser.parse(primaryRaw)

        var frameModel = primaryParsed?.frameModel ?? primaryRaw
        var hole = primaryParsed?.hole
        let framePosition = primaryParsed?.framePosition
        var inverted = primaryParsed?.inverted ?? false
        var barModel = primaryParsed?.barModel
        var barCount = primaryParsed?.barCount

        // L-Acoustics L2 stores its bumper and pickup bar as two symbolic
        // rigging elements (R1048 bumper + R1014 bar) instead of one composite
        // model string. Present them with the friendly L2 names.
        let leadingModels = riggingEntries
            .filter { $0.precedingEnclosures == 0 }
            .map { ($0.node.firstText("model") ?? "").uppercased() }
        let hasL2Bar = leadingModels.contains { $0 == "R1014" }
        let hasL2Bumper = leadingModels.contains { $0 == "R1048" }
        if hasL2Bar && hasL2Bumper ||
            primaryRaw.uppercased() == "R1014" || primaryRaw.uppercased() == "R1048" {
            if hasL2Bar && hasL2Bumper {
                frameModel = "L2-BUMP"
                barModel = "L2-BAR"
                barCount = 1
                inverted = false
                hole = nil
            }
        }

        // Soundvision stores both motor pickup points here, including hole 0.
        // `pickupHoles` stays the sorted/unique list used by the UI; the
        // original left/right order is preserved separately.
        let rawMotors = (cluster.first("motor_positions")?.numbers() ?? [])
            .filter { $0.isFinite && $0 >= 0 }
        let uniqueSorted = Array(Set(rawMotors)).sorted()

        // K2-BAR pickup holes are labelled 1...21 in Soundvision, while the
        // XML stores them 0-based. Kara (M-BUMP) keeps its 0...16 numbering.
        let isK2 = frameModel.uppercased().contains("K2")
        let pickupHoles = uniqueSorted.isEmpty
            ? nil
            : uniqueSorted.map { isK2 ? $0 + 1 : $0 }

        let motorConfiguration = primaryEntry.node.firstText("motor_configuration")
            ?? cluster.firstText("motor_configuration")
        let configuration = formatRiggingConfiguration(primaryConfigurationRaw)

        let info = RiggingInfo(frameModel: frameModel.isEmpty ? nil : frameModel,
                               hole: hole,
                               framePosition: framePosition,
                               configuration: configuration,
                               inverted: inverted,
                               pickupHoles: pickupHoles,
                               barModel: barModel,
                               barCount: barCount,
                               elements: elementInfos,
                               motorPositions: rawMotors.isEmpty ? nil : rawMotors,
                               motorConfiguration: motorConfiguration)
        return info.isEmpty ? nil : info
    }

    private static func orientationQuaternion(pan: Double, tilt: Double, roll: Double) -> simd_quatd {
        let yaw = simd_quatd(angle: pan * .pi / 180, axis: SIMD3<Double>(0, 1, 0))
        let pitch = simd_quatd(angle: tilt * .pi / 180, axis: SIMD3<Double>(1, 0, 0))
        let rollQ = simd_quatd(angle: roll * .pi / 180, axis: SIMD3<Double>(0, 0, 1))
        return yaw * pitch * rollQ
    }
}

// MARK: - Polygon triangulation

enum PolygonTriangulator {
    /// Ear-clipping triangulation of a planar polygon in 3D.
    static func triangulate(_ points: [ScenePoint]) -> [Int] {
        guard points.count >= 3 else { return [] }
        if points.count == 3 { return [0, 1, 2] }
        if points.count == 4 { return [0, 1, 2, 0, 2, 3] }

        let normal = newellNormal(points)
        let length = simd_length(normal)
        guard length > 1e-9 else { return [] }
        let unitNormal = normal / length

        // Project onto the dominant plane.
        let ax = abs(unitNormal.x)
        let ay = abs(unitNormal.y)
        let az = abs(unitNormal.z)
        let projected: [SIMD2<Double>]
        if az >= ax && az >= ay {
            projected = points.map { SIMD2($0.x, $0.y) }
        } else if ay >= ax {
            projected = points.map { SIMD2($0.x, $0.z) }
        } else {
            projected = points.map { SIMD2($0.y, $0.z) }
        }

        var indices = Array(points.indices)
        var result: [Int] = []
        var guardCounter = 0

        while indices.count > 3 && guardCounter < 4096 {
            guardCounter += 1
            var earFound = false
            for i in indices.indices {
                let count = indices.count
                let prev = indices[(i - 1 + count) % count]
                let current = indices[i]
                let next = indices[(i + 1) % count]
                let a = projected[prev]
                let b = projected[current]
                let c = projected[next]
                let cross = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
                if cross <= 1e-12 { continue }

                var containsPoint = false
                for j in indices where j != prev && j != current && j != next {
                    if pointInTriangle(projected[j], a, b, c) {
                        containsPoint = true
                        break
                    }
                }
                if containsPoint { continue }

                result.append(contentsOf: [prev, current, next])
                indices.remove(at: i)
                earFound = true
                break
            }
            if !earFound { break }
        }

        if indices.count == 3 {
            result.append(contentsOf: indices)
        } else {
            // Fallback: fan triangulation.
            result.removeAll()
            for i in 1..<(points.count - 1) {
                result.append(contentsOf: [0, i, i + 1])
            }
        }
        return result
    }

    private static func newellNormal(_ points: [ScenePoint]) -> SIMD3<Double> {
        var normal = SIMD3<Double>(0, 0, 0)
        for i in points.indices {
            let current = points[i].simd
            let next = points[(i + 1) % points.count].simd
            normal.x += (current.y - next.y) * (current.z + next.z)
            normal.y += (current.z - next.z) * (current.x + next.x)
            normal.z += (current.x - next.x) * (current.y + next.y)
        }
        return normal
    }

    private static func pointInTriangle(_ p: SIMD2<Double>,
                                        _ a: SIMD2<Double>,
                                        _ b: SIMD2<Double>,
                                        _ c: SIMD2<Double>) -> Bool {
        func sign(_ p1: SIMD2<Double>, _ p2: SIMD2<Double>, _ p3: SIMD2<Double>) -> Double {
            (p1.x - p3.x) * (p2.y - p3.y) - (p2.x - p3.x) * (p1.y - p3.y)
        }
        let d1 = sign(p, a, b)
        let d2 = sign(p, b, c)
        let d3 = sign(p, c, a)
        let hasNegative = d1 < -1e-12 || d2 < -1e-12 || d3 < -1e-12
        let hasPositive = d1 > 1e-12 || d2 > 1e-12 || d3 > 1e-12
        return !(hasNegative && hasPositive)
    }
}
