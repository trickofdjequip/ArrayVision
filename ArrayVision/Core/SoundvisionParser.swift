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
            guard isVisible(node) else { return }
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
        let isARCSFamily = clusterModel.uppercased().contains("ARCS")
        // A horizontal cluster is a side-by-side row of portrait cabinets.
        // The stored inter-angle is a fixed yaw step, not a vertical splay,
        // and the cluster position is the front-centre of the row at its
        // bottom edge. This applies to ARCS rows and to subs alike.
        let isHorizontalRow = isHorizontalDeployment
        let isHorizontalARCSRow = isHorizontalRow && isARCSFamily

        var relativeSplays: [Double] = []
        var runningSplay = 0.0
        for (offset, _) in enclosureIndices.enumerated() {
            if offset > 0, offset < interAngles.count, let angle = interAngles[offset] {
                runningSplay += angle
            }
            relativeSplays.append(runningSplay)
        }
        let meanSplay = relativeSplays.isEmpty
            ? 0
            : relativeSplays.reduce(0, +) / Double(relativeSplays.count)

        // Rear-corner chain for one half of a horizontal row, in local
        // (right, forward) coordinates relative to the stored front-centre.
        var rowHalfU: [Double] = []
        var rowHalfV: [Double] = []
        if isHorizontalARCSRow {
            let rowSize = SpeakerBoxDatabase.size(for: clusterModel)
            let deltaDeg = max(1.0, abs(interAngles.compactMap { $0 }.first ?? 15.0))
            let delta = deltaDeg * .pi / 180
            let d0 = rowSize.depth * cos(delta / 2)
                + (rowSize.frontHeight - rowSize.rearHeight) / 2 * sin(delta / 2)
            var pivotU = 0.0
            var pivotV = 0.0
            let half = max(1, enclosureIndices.count / 2)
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
        }

        var elements: [SpeakerElement] = []
        var reversedIndices: Set<Int> = []
        var cursor = position.simd
        var cumulativeSplay = 0.0
        var index = 0

        for elementIndex in enclosureIndices {
            let element = allElements[elementIndex]
            let model = SpeakerBoxDatabase.canonicalModel(element.firstText("model") ?? cluster.firstText("model") ?? "—")
            let elementConfiguration = element.firstText("configuration") ?? ""
            let elementConfigurationLower = elementConfiguration.lowercased()
            let reversed = elementConfigurationLower.contains("cardioid")
            let size = SpeakerBoxDatabase.size(for: model)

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
            let isXPointSource = model.uppercased().hasPrefix("X")

            if isHorizontalRow {
                let offset = relativeSplays[index] - meanSplay
                elementPan = pan + offset
                elementTilt = tilt
                elementRoll = roll + (elementConfigurationLower.contains("hfdown") ? -90 : 90)

                let panRad = pan * .pi / 180
                let forward = SIMD3<Double>(sin(panRad), 0, cos(panRad))
                let right = SIMD3<Double>(cos(panRad), 0, -sin(panRad))
                let u: Double
                let v: Double
                if isHorizontalARCSRow {
                    let half = max(1, enclosureIndices.count / 2)
                    let j = index < half ? (half - 1 - index) : (index - half)
                    let sign: Double = index < half ? -1 : 1
                    u = sign * rowHalfU[min(j, rowHalfU.count - 1)]
                    v = rowHalfV[min(j, rowHalfV.count - 1)]
                } else {
                    // Plain side-by-side row: the rolled cabinet's horizontal
                    // width is its front height.
                    let count = Double(enclosureIndices.count)
                    u = (Double(index) - (count - 1) / 2) * size.height
                    v = 0
                }
                var point = position.simd + right * u + forward * v
                point.y = position.y + size.width / 2
                center = point
            } else {
                let stackSiteOffset = SpeakerBoxDatabase.stackSiteOffset(for: model,
                                                                         horizontal: isHorizontalDeployment)
                elementTilt = tilt + cumulativeSplay - stackSiteOffset
                // Landscape ARCS elements with the HF on the right are the
                // same enclosure turned end-for-end.
                if elementConfigurationLower.hasPrefix("horizontal"),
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
            }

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
                let x = (Double(column) - Double(columnCount - 1) / 2) * size.width
                let y = isFlown
                    ? -(size.height / 2 + Double(row) * size.height)
                    :  (size.height / 2 + Double(row) * size.height)
                let local = SIMD3<Double>(x, y, 0)
                let rotated = baseQuaternion.act(local)
                elements[index].position = ScenePoint(position.simd + rotated)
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
                   rigging: rigging)
    }

    private static func soundvisionRigging(cluster: XMLNode,
                                           elementsNode: XMLNode) -> RiggingInfo? {
        guard let node = elementsNode.children.first(where: { $0.name == "rigging_element" }) else {
            return nil
        }
        let model = node.firstText("model") ?? ""
        let rawConfiguration = node.firstText("configuration") ?? ""
        if model.isEmpty && rawConfiguration.isEmpty { return nil }

        let parts = model.split(separator: "_").map(String.init)
        var frameModel = model
        var hole: String?
        var position: String?
        var inverted = false
        var barCount: Int?

        if let holeIndex = parts.firstIndex(where: { $0.hasPrefix("Hole") }) {
            frameModel = parts[..<holeIndex].joined(separator: "_")
            hole = String(parts[holeIndex].dropFirst(4))
            var rest = Array(parts[(holeIndex + 1)...])
            if let last = rest.last, last == "Inv" {
                inverted = true
                rest.removeLast()
            }
            if !rest.isEmpty {
                position = rest.joined(separator: " ")
                    .replacingOccurrences(of: "x", with: "×")
            }
        } else if parts.last == "Inv" {
            inverted = true
            frameModel = parts.dropLast().joined(separator: "_")
        }

        if let barPart = parts.first(where: { $0.uppercased().contains("BAR") }) {
            let prefix = barPart.split(separator: "x").first.map(String.init) ?? ""
            barCount = Int(prefix)
        }

        // Soundvision stores both motor pickup points here, including hole 0.
        // Two motors are listed as two hole numbers (e.g. "0 20").
        let motors = Array(Set((cluster.first("motor_positions")?.numbers() ?? [])
            .filter { $0.isFinite && $0 >= 0 }))
            .sorted()

        // K2-BAR pickup holes are labelled 1...21 in Soundvision, while the
        // XML stores them 0-based. Kara (M-BUMP) keeps its 0...16 numbering.
        let isK2 = frameModel.uppercased().contains("K2")
        let pickupHoles = motors.isEmpty
            ? nil
            : motors.map { isK2 ? $0 + 1 : $0 }

        var configuration: String?
        if !rawConfiguration.isEmpty {
            if rawConfiguration.hasPrefix("flown") {
                let rest = rawConfiguration
                    .dropFirst("flown".count)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
                    .replacingOccurrences(of: "_", with: " ")
                configuration = rest.isEmpty ? "Flown" : "Flown · \(rest)"
            } else if rawConfiguration.hasPrefix("stacked") {
                let rest = rawConfiguration
                    .dropFirst("stacked".count)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
                    .replacingOccurrences(of: "_", with: " ")
                configuration = rest.isEmpty ? "Stacked" : "Stacked · \(rest)"
            } else {
                configuration = rawConfiguration.replacingOccurrences(of: "_", with: " ")
            }
        }

        let info = RiggingInfo(frameModel: frameModel.isEmpty ? nil : frameModel,
                               hole: hole,
                               framePosition: position,
                               configuration: configuration,
                               inverted: inverted,
                               pickupHoles: pickupHoles,
                               barCount: barCount)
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
