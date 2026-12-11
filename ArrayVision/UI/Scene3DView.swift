import SwiftUI
import SceneKit
import UIKit
import simd

struct Scene3DView: UIViewRepresentable {
    let project: ProjectDocument
    @Binding var selectedRigID: String?
    let showVenue: Bool
    let showGrid: Bool
    let enabledAimGroups: Set<String>
    let focus: RigFocus?
    let cameraRequest: CameraRequest?

    @Environment(\.colorScheme) private var colorScheme

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = false
        view.isJitteringEnabled = true
        view.rendersContinuously = false
        view.isMultipleTouchEnabled = true

        context.coordinator.onSelect = { id in
            selectedRigID = id
        }
        context.coordinator.configure(view: view,
                                      project: project,
                                      colorScheme: colorScheme)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.onSelect = { id in
            selectedRigID = id
        }
        context.coordinator.update(view: view,
                                   project: project,
                                   selectedRigID: selectedRigID,
                                   showVenue: showVenue,
                                   showGrid: showGrid,
                                   enabledAimGroups: enabledAimGroups,
                                   focus: focus,
                                   cameraRequest: cameraRequest,
                                   colorScheme: colorScheme)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onSelect: ((String?) -> Void)?

        private weak var view: SCNView?
        private var projectID: UUID?
        private var isSoundvision = false
        private var cameraNode: SCNNode?
        private var contentBounds: WorldBounds?
        private var focusBounds: WorldBounds?
        private var isoBounds: WorldBounds?
        private var isLight = false
        private var lastColorScheme: ColorScheme?

        private let venueRoot = SCNNode()
        private let speakerRoot = SCNNode()
        private let labelRoot = SCNNode()
        private let gridRoot = SCNNode()

        private var rigNodes: [String: [SCNNode]] = [:]
        private var rigMaterials: [String: [SCNMaterial]] = [:]
        private var aimMaterials: [String: [SCNMaterial]] = [:]
        private var aimBaseColors: [String: UIColor] = [:]
        private var aimNodesByGroup: [String: [SCNNode]] = [:]
        private var rigLabelPositions: [String: SCNVector3] = [:]
        private var rigNames: [String: String] = [:]
        private var selectionLabel: SCNNode?
        private var selectedRigID: String?

        private var lastFocusToken: UUID?
        private var lastCameraToken: UUID?
        private var needsInitialFrame = true
        private var labelScale: Float = 0.02
        private var aimLength: Float = 2.6
        private var aimRadius: CGFloat = 0.03

        private var cameraTarget = SIMD3<Double>(0, 0, 0)
        private var cameraAzimuth = 0.7086
        private var cameraElevation = 0.295
        private var cameraDistance = 60.0
        private var cameraOrthoScale = 50.0
        private var cameraIsOrthographic = false
        private var cameraUpTop = false
        private var activeBounds: WorldBounds?

        func configure(view: SCNView, project: ProjectDocument, colorScheme: ColorScheme) {
            self.view = view
            build(project: project, in: view, colorScheme: colorScheme)

            let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
            tap.cancelsTouchesInView = false
            view.addGestureRecognizer(tap)

            let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            pan.maximumNumberOfTouches = 1
            pan.delegate = self
            view.addGestureRecognizer(pan)

            let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
            pinch.delegate = self
            view.addGestureRecognizer(pinch)

            let twoPan = UIPanGestureRecognizer(target: self, action: #selector(handleTwoFingerPan(_:)))
            twoPan.minimumNumberOfTouches = 2
            twoPan.maximumNumberOfTouches = 2
            twoPan.delegate = self
            view.addGestureRecognizer(twoPan)

            DispatchQueue.main.async { [weak self, weak view] in
                guard let self, let view else { return }
                view.layoutIfNeeded()
                self.applyInitialFrameIfNeeded(view)
            }

            if let selectedRigID {
                applySelection(selectedRigID, animated: false)
            }
        }

        func update(view: SCNView,
                    project: ProjectDocument,
                    selectedRigID: String?,
                    showVenue: Bool,
                    showGrid: Bool,
                    enabledAimGroups: Set<String>,
                    focus: RigFocus?,
                    cameraRequest: CameraRequest?,
                    colorScheme: ColorScheme) {
            self.view = view

            if projectID != project.id || lastColorScheme != colorScheme {
                build(project: project, in: view, colorScheme: colorScheme)
            }

            venueRoot.isHidden = !showVenue
            gridRoot.isHidden = !showGrid
            applyAimGroups(enabledAimGroups)

            if self.selectedRigID != selectedRigID {
                applySelection(selectedRigID, animated: true)
            }

            applyInitialFrameIfNeeded(view)

            if let focus, focus.token != lastFocusToken {
                lastFocusToken = focus.token
                focusRig(focus.rigID)
            }

            if let cameraRequest, cameraRequest.token != lastCameraToken {
                lastCameraToken = cameraRequest.token
                apply(preset: cameraRequest.preset)
            }
        }

        // MARK: Build

        private func build(project: ProjectDocument, in view: SCNView, colorScheme: ColorScheme) {
            projectID = project.id
            isSoundvision = project.format == .soundvision
            lastColorScheme = colorScheme
            isLight = colorScheme == .light
            needsInitialFrame = true

            rigNodes.removeAll()
            rigMaterials.removeAll()
            aimMaterials.removeAll()
            aimBaseColors.removeAll()
            aimNodesByGroup.removeAll()
            rigLabelPositions.removeAll()
            rigNames.removeAll()
            selectionLabel?.removeFromParentNode()
            selectionLabel = nil
            selectedRigID = nil
            lastFocusToken = nil
            lastCameraToken = nil

            let scene = SCNScene()
            scene.background.contents = sceneBackgroundColor
            self.view?.backgroundColor = sceneBackgroundColor
            view.scene = scene

            let rawBounds = project.worldBounds ?? WorldBounds(points: [
                ScenePoint(x: -10, y: 0, z: -10),
                ScenePoint(x: 10, y: 8, z: 10)
            ])!
            contentBounds = rawBounds

            var speakerPoints: [ScenePoint] = []
            for rig in project.rigs {
                if let position = rig.position { speakerPoints.append(position) }
                for element in rig.elements {
                    if let position = element.position { speakerPoints.append(position) }
                }
            }
            var bowlPoints: [ScenePoint] = []
            for mesh in project.venue where mesh.kind == .balcony || mesh.kind == .revolution {
                bowlPoints.append(contentsOf: mesh.points)
            }
            let speakerBounds = WorldBounds(points: speakerPoints)
            let bowlBounds = WorldBounds(points: bowlPoints + speakerPoints)
            let framingSource = bowlBounds ?? speakerBounds ?? rawBounds
            let venueFraming = framingSource.expanded(by: max(1.5, framingSource.radius * 0.08))
            let speakerFraming = speakerBounds.map {
                $0.expanded(by: max(1.5, $0.radius * 0.12))
            } ?? venueFraming
            // Stadium-scale projects open on the whole bowl (like Soundvision's
            // 3D Scene). Smaller club projects open close enough to work with
            // the arrays, while the top/front/side presets still show the room.
            focusBounds = venueFraming
            isoBounds = project.speakerCount >= 100 ? venueFraming : speakerFraming

            let gridBounds = rawBounds.expanded(by: max(4, rawBounds.radius * 0.08))
            let frameForLabels = isoBounds ?? venueFraming
            labelScale = Float(max(0.008, min(0.09, frameForLabels.radius * 0.0016)))
            aimLength = Float(max(2.2, min(8, frameForLabels.radius * 0.18)))
            aimRadius = CGFloat(max(0.012, min(0.06, frameForLabels.radius * 0.002)))

            for root in [venueRoot, speakerRoot, labelRoot, gridRoot] {
                root.childNodes.forEach { $0.removeFromParentNode() }
                scene.rootNode.addChildNode(root)
            }

            venueRoot.name = "venue"
            speakerRoot.name = "speakers"
            labelRoot.name = "labels"
            gridRoot.name = "grid"

            addLights(to: scene)
            buildGrid(bounds: gridBounds)
            buildVenue(project.venue)
            buildSpeakers(project.rigs)
            setupCamera(in: view)

            applyAimGroups(Set(aimNodesByGroup.keys))
        }

        private var sceneBackgroundColor: UIColor {
            isLight
                ? UIColor(rgb: 0xF4F7FB)
                : UIColor(rgb: 0x06090D)
        }

        private var selectedAccentColor: UIColor {
            isLight
                ? UIColor(rgb: 0xD97805)
                : UIColor(rgb: 0xFFB65C)
        }

        private var labelTextColor: UIColor {
            isLight
                ? UIColor(rgb: 0x10161D)
                : UIColor.white.withAlphaComponent(0.92)
        }

        private static let lightGroupHex: [UInt32] = [
            0x0B8FA3, 0xB96B0B, 0x7B3FB5, 0x1B7F5A,
            0x245FBF, 0xB83F56, 0x927500, 0x167A70
        ]

        private static let darkGroupHex: [UInt32] = [
            0x38D6E8, 0xFFB65C, 0xD17BFF, 0x63E6A6,
            0x6EA8FF, 0xFF7A93, 0xF2E06B, 0x82E0D3
        ]

        private func groupUIColor(_ index: Int) -> UIColor {
            let palette = isLight ? Self.lightGroupHex : Self.darkGroupHex
            return UIColor(rgb: palette[abs(index) % palette.count])
        }

        private func addLights(to scene: SCNScene) {
            let ambient = SCNLight()
            ambient.type = .ambient
            ambient.intensity = isLight ? 620 : 480
            ambient.color = isLight
                ? UIColor(red: 1, green: 1, blue: 1, alpha: 1)
                : UIColor(red: 0.73, green: 0.82, blue: 0.95, alpha: 1)
            let ambientNode = SCNNode()
            ambientNode.light = ambient
            scene.rootNode.addChildNode(ambientNode)

            let key = SCNLight()
            key.type = .directional
            key.intensity = isLight ? 700 : 820
            key.color = UIColor(red: 1.0, green: 0.97, blue: 0.92, alpha: 1)
            let keyNode = SCNNode()
            keyNode.light = key
            keyNode.eulerAngles = SCNVector3(-0.9, 0.6, 0.2)
            scene.rootNode.addChildNode(keyNode)

            let fill = SCNLight()
            fill.type = .directional
            fill.intensity = isLight ? 220 : 320
            fill.color = isLight
                ? UIColor(red: 0.72, green: 0.82, blue: 0.95, alpha: 1)
                : UIColor(red: 0.55, green: 0.78, blue: 1, alpha: 1)
            let fillNode = SCNNode()
            fillNode.light = fill
            fillNode.eulerAngles = SCNVector3(0.4, -2.3, 0)
            scene.rootNode.addChildNode(fillNode)
        }

        private func setupCamera(in view: SCNView) {
            let camera = SCNCamera()
            camera.fieldOfView = 48
            camera.zNear = 0.05
            camera.zFar = 4_000
            camera.wantsHDR = false

            let node = SCNNode()
            node.camera = camera
            node.name = "mainCamera"
            view.scene?.rootNode.addChildNode(node)
            cameraNode = node
            view.pointOfView = node
        }

        // MARK: Venue

        private func buildVenue(_ meshes: [VenueMesh]) {
            for mesh in meshes where !mesh.points.isEmpty && mesh.triangles.count >= 3 {
                let baseColor: UIColor
                if let color = mesh.color {
                    baseColor = color.uiColor
                } else {
                    baseColor = groupUIColor(Theme.paletteIndex(for: mesh.group))
                }

                let size = mesh.bounds?.size
                let isLargeHorizontal = (size?.x ?? 0) * (size?.z ?? 0) > 120 && (size?.y ?? 0) < 2
                let muted: UIColor
                if isLargeHorizontal {
                    muted = isLight
                        ? UIColor(rgb: 0x8C9AA9)
                        : UIColor(rgb: 0x46586C)
                } else {
                    muted = baseColor.muted(saturation: isLight ? 0.30 : 0.34,
                                            brightness: isLight ? 0.50 : 0.78)
                }

                let geometry = triangleGeometry(points: mesh.points, triangles: mesh.triangles)
                let material = SCNMaterial()
                material.lightingModel = .lambert
                material.diffuse.contents = muted.withAlphaComponent(isLight ? 0.95 : 0.90)
                material.emission.contents = muted.withAlphaComponent(isLight ? 0.05 : 0.15)
                material.emission.intensity = 0.5
                material.isDoubleSided = true
                material.transparency = isLargeHorizontal
                    ? (isLight ? 0.14 : 0.10)
                    : (isLight ? 0.52 : 0.42)
                material.blendMode = .alpha
                material.writesToDepthBuffer = false
                material.readsFromDepthBuffer = true
                geometry.materials = [material]

                let node = SCNNode(geometry: geometry)
                node.categoryBitMask = 1
                node.renderingOrder = 40
                venueRoot.addChildNode(node)

                if let edges = lineGeometry(points: mesh.points,
                                            triangles: mesh.triangles,
                                            includeAllEdges: mesh.kind == .box) {
                    let edgeBase = isLight
                        ? muted.blended(with: .black, amount: 0.40)
                        : muted
                    let edgeMaterial = SCNMaterial()
                    edgeMaterial.lightingModel = .constant
                    edgeMaterial.diffuse.contents = edgeBase.withAlphaComponent(isLight ? 0.95 : 0.62)
                    edgeMaterial.emission.contents = edgeBase.withAlphaComponent(isLight ? 0.12 : 0.25)
                    edgeMaterial.transparency = isLight ? 0.82 : 0.55
                    edgeMaterial.writesToDepthBuffer = false
                    edgeMaterial.readsFromDepthBuffer = true
                    edges.materials = [edgeMaterial]
                    let edgeNode = SCNNode(geometry: edges)
                    edgeNode.categoryBitMask = 1
                    edgeNode.renderingOrder = 41
                    venueRoot.addChildNode(edgeNode)
                }
            }
        }

        private func triangleGeometry(points: [ScenePoint], triangles: [Int]) -> SCNGeometry {
            let vertices = points.map { point -> SCNVector3 in
                SCNVector3(Float(point.x), Float(point.y), Float(point.z))
            }
            let source = SCNGeometrySource(vertices: vertices)
            let indices = triangles.map { Int32($0) }
            let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
            return SCNGeometry(sources: [source], elements: [element])
        }

        private func lineGeometry(points: [ScenePoint],
                                  triangles: [Int],
                                  includeAllEdges: Bool) -> SCNGeometry? {
            var counts: [Int64: Int] = [:]
            func edgeKey(_ a: Int, _ b: Int) -> Int64 {
                let low = min(a, b), high = max(a, b)
                return (Int64(low) << 32) | Int64(high)
            }

            for i in stride(from: 0, to: triangles.count - 2, by: 3) {
                let a = triangles[i], b = triangles[i + 1], c = triangles[i + 2]
                for (p, q) in [(a, b), (b, c), (c, a)] {
                    counts[edgeKey(p, q), default: 0] += 1
                }
            }

            var seen = Set<Int64>()
            var vertices: [SCNVector3] = []
            for i in stride(from: 0, to: triangles.count - 2, by: 3) {
                let a = triangles[i], b = triangles[i + 1], c = triangles[i + 2]
                for (p, q) in [(a, b), (b, c), (c, a)] {
                    let key = edgeKey(p, q)
                    if !includeAllEdges && (counts[key] ?? 0) > 1 { continue }
                    if seen.insert(key).inserted {
                        let pa = points[p], pb = points[q]
                        vertices.append(SCNVector3(Float(pa.x), Float(pa.y), Float(pa.z)))
                        vertices.append(SCNVector3(Float(pb.x), Float(pb.y), Float(pb.z)))
                    }
                }
            }
            guard !vertices.isEmpty else { return nil }
            let source = SCNGeometrySource(vertices: vertices)
            let indices = (0..<Int32(vertices.count)).map { $0 }
            let element = SCNGeometryElement(indices: indices, primitiveType: .line)
            return SCNGeometry(sources: [source], elements: [element])
        }

        // MARK: Grid

        private func buildGrid(bounds: WorldBounds) {
            let horizontal = max(bounds.size.x, bounds.size.z)
            let step: Double
            if horizontal > 140 { step = 20 }
            else if horizontal > 70 { step = 10 }
            else if horizontal > 35 { step = 5 }
            else if horizontal > 14 { step = 2 }
            else { step = 1 }

            let y = bounds.groundY + 0.01
            let ix0 = Int(floor(bounds.min.x / step)), ix1 = Int(ceil(bounds.max.x / step))
            let iz0 = Int(floor(bounds.min.z / step)), iz1 = Int(ceil(bounds.max.z / step))

            var minor: [SCNVector3] = []
            var major: [SCNVector3] = []

            func appendLine(_ a: SCNVector3, _ b: SCNVector3, majorLine: Bool) {
                if majorLine {
                    major.append(a); major.append(b)
                } else {
                    minor.append(a); minor.append(b)
                }
            }

            for i in ix0...ix1 {
                let x = Double(i) * step
                appendLine(SCNVector3(Float(x), Float(y), Float(bounds.min.z)),
                           SCNVector3(Float(x), Float(y), Float(bounds.max.z)),
                           majorLine: i % 5 == 0)
            }
            for i in iz0...iz1 {
                let z = Double(i) * step
                appendLine(SCNVector3(Float(bounds.min.x), Float(y), Float(z)),
                           SCNVector3(Float(bounds.max.x), Float(y), Float(z)),
                           majorLine: i % 5 == 0)
            }

            if !minor.isEmpty {
                gridRoot.addChildNode(gridNode(vertices: minor,
                                               color: isLight
                                                ? UIColor(white: 0, alpha: 0.13)
                                                : UIColor(white: 1, alpha: 0.10)))
            }
            if !major.isEmpty {
                gridRoot.addChildNode(gridNode(vertices: major,
                                               color: isLight
                                                ? UIColor(white: 0, alpha: 0.24)
                                                : UIColor(white: 1, alpha: 0.22)))
            }
        }

        private func gridNode(vertices: [SCNVector3], color: UIColor) -> SCNNode {
            let source = SCNGeometrySource(vertices: vertices)
            let indices = (0..<Int32(vertices.count)).map { $0 }
            let element = SCNGeometryElement(indices: indices, primitiveType: .line)
            let geometry = SCNGeometry(sources: [source], elements: [element])
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = color
            material.writesToDepthBuffer = false
            material.readsFromDepthBuffer = true
            geometry.materials = [material]
            let node = SCNNode(geometry: geometry)
            node.categoryBitMask = 8
            return node
        }

        // MARK: Speakers

        private func buildSpeakers(_ rigs: [Rig]) {
            for rig in rigs {
                let color = groupUIColor(rig.colorIndex)
                let rigNode = SCNNode()
                rigNode.name = "rig:\(rig.id)"
                rigNode.categoryBitMask = 2
                speakerRoot.addChildNode(rigNode)
                rigNames[rig.id] = rig.name

                let sideMaterial = SCNMaterial()
                sideMaterial.isDoubleSided = true
                sideMaterial.lightingModel = .blinn
                sideMaterial.diffuse.contents = color
                sideMaterial.emission.contents = color
                sideMaterial.emission.intensity = isLight ? 0.06 : 0.10
                sideMaterial.specular.contents = UIColor(white: isLight ? 0.55 : 0.35, alpha: 1)
                sideMaterial.shininess = 0.35

                let frontMaterial = SCNMaterial()
                frontMaterial.isDoubleSided = true
                frontMaterial.lightingModel = .blinn
                frontMaterial.diffuse.contents = color.withAlphaComponent(1).darkened(by: 0.38)
                frontMaterial.emission.contents = color
                frontMaterial.emission.intensity = isLight ? 0.04 : 0.08
                frontMaterial.specular.contents = UIColor(white: 0.2, alpha: 1)

                let frameMaterial = SCNMaterial()
                frameMaterial.isDoubleSided = true
                frameMaterial.lightingModel = .blinn
                frameMaterial.diffuse.contents = isLight
                    ? UIColor(white: 0.52, alpha: 1)
                    : UIColor(white: 0.62, alpha: 1)
                frameMaterial.emission.contents = UIColor(white: 0.08, alpha: 1)
                frameMaterial.emission.intensity = isLight ? 0.05 : 0.12
                frameMaterial.specular.contents = UIColor(white: 0.45, alpha: 1)

                let aimMaterial = SCNMaterial()
                aimMaterial.lightingModel = .constant
                aimMaterial.diffuse.contents = color.withAlphaComponent(isLight ? 0.70 : 0.55)
                aimMaterial.emission.contents = color
                aimMaterial.emission.intensity = isLight ? 0.55 : 0.4
                aimMaterial.transparency = isLight ? 0.74 : 0.60
                aimMaterial.writesToDepthBuffer = false
                aimMaterial.readsFromDepthBuffer = true

                rigMaterials[rig.id] = [sideMaterial, frontMaterial]
                aimMaterials[rig.id] = [aimMaterial]
                aimBaseColors[rig.id] = color

                var elementNodes: [SCNNode] = []
                var topY = -Double.greatestFiniteMagnitude
                let groupName = rig.group.isEmpty ? "Group" : rig.group

                for element in rig.elements {
                    guard let position = element.position else { continue }
                    topY = max(topY, position.y)

                    let size = SpeakerBoxDatabase.size(for: element.model)
                    // Ground stacks are counted from the bottom element: the
                    // first cabinet sits on the floor and rotation pivots on
                    // its front-bottom edge.
                    let isGroundStack = rig.mounting?.contains("На полу") == true
                    let isXSeries = element.model.uppercased().hasPrefix("X")
                    let isJSub = element.model.uppercased()
                        .replacingOccurrences(of: "-", with: "")
                        .contains("JSUB")
                    // ArrayCalc stores the front-face edge (top when flown,
                    // bottom on the floor); Soundvision and X-Series store
                    // the front-face centre. A flown d&b J-SUB is stored at
                    // its rear-top edge and its body extends forward.
                    var origin: SpeakerBoxGeometryOrigin
                    if isSoundvision {
                        origin = .center
                    } else if isXSeries {
                        origin = .center
                    } else if isJSub && !isGroundStack {
                        origin = .rearTop
                    } else {
                        origin = isGroundStack ? .bottom : .top
                    }
                    var nodeY = position.y
                    // A cabinet rolled 90 degrees stands on its width, not on
                    // its local front height. Centre it and lift it by half
                    // the width so its bottom sits on the stored floor point.
                    if !isSoundvision && isGroundStack {
                        let roll = element.roll ?? 0
                        let normalizedRoll = abs(roll.truncatingRemainder(dividingBy: 180))
                        if abs(normalizedRoll - 90) < 1 {
                            origin = .center
                            nodeY += size.width / 2
                        }
                    }
                    let tilt = element.tilt ?? 0
                    let box = SpeakerBoxGeometry.make(size, origin: origin)
                    box.materials = size.profile == nil ? [frontMaterial, sideMaterial] : [sideMaterial]

                    let node = SCNNode(geometry: box)
                    node.name = "elem:\(rig.id):\(element.id)"
                    node.categoryBitMask = 2
                    node.simdPosition = SIMD3<Float>(Float(position.x),
                                                    Float(nodeY),
                                                    Float(position.z))
                    let quaternion = orientation(pan: element.pan ?? 0,
                                                 tilt: tilt,
                                                 roll: element.roll ?? 0)
                    node.simdOrientation = quaternion
                    rigNode.addChildNode(node)
                    elementNodes.append(node)

                    let outline = SpeakerBoxGeometry.make(size, origin: origin)
                    let outlineMaterial = SCNMaterial()
                    outlineMaterial.lightingModel = .constant
                    outlineMaterial.fillMode = .lines
                    outlineMaterial.diffuse.contents = isLight
                        ? UIColor(white: 0.08, alpha: 0.65)
                        : UIColor(white: 1.0, alpha: 0.32)
                    outlineMaterial.writesToDepthBuffer = false
                    outlineMaterial.readsFromDepthBuffer = true
                    outline.materials = [outlineMaterial]
                    let outlineNode = SCNNode(geometry: outline)
                    outlineNode.scale = SCNVector3(1.015, 1.015, 1.015)
                    outlineNode.name = "outline:\(rig.id):\(element.id)"
                    outlineNode.categoryBitMask = 2
                    outlineNode.renderingOrder = 1
                    outlineNode.castsShadow = false
                    node.addChildNode(outlineNode)

                    let aim = makeAimNode(material: aimMaterial,
                                          frontOffset: origin == .rearTop ? Float(size.depth) : 0)
                    node.addChildNode(aim)
                    aimNodesByGroup[groupName, default: []].append(aim)
                }

                if let rigging = rig.rigging,
                   rig.mounting?.contains("Подвес") == true,
                   let top = rig.elements.max(by: {
                       ($0.position?.y ?? 0) < ($1.position?.y ?? 0)
                   }),
                   let topPosition = top.position {
                    let parts = RiggingFrameDatabase.parts(for: rigging).filter { $0.style == .bumper }
                    if !parts.isEmpty {
                        let quaternion = orientation(pan: top.pan ?? 0,
                                                    tilt: top.tilt ?? 0,
                                                    roll: top.roll ?? 0)
                        let cabinetSize = SpeakerBoxDatabase.size(for: top.model)
                        let cabinetDepth = Float(cabinetSize.depth)
                        let topIsJSub = top.model.uppercased()
                            .replacingOccurrences(of: "-", with: "")
                            .contains("JSUB")
                        // ArrayCalc nodes sit on the anchor edge; Soundvision
                        // nodes sit at the front-face centre. A flown J-SUB
                        // anchor is its rear-top edge, so its body centre is
                        // one half-depth forward.
                        var offsetY = isSoundvision ? cabinetSize.height / 2 : 0
                        let localZ: Float = (!isSoundvision && topIsJSub)
                            ? cabinetDepth / 2
                            : -cabinetDepth / 2

                        for part in parts {
                            offsetY += part.height / 2
                            let localCenter = SIMD3<Float>(0, Float(offsetY), localZ)
                            let worldCenter = quaternion.act(localCenter)
                            let frameRoot = SCNNode()
                            frameRoot.name = "frame:\(rig.id)"
                            frameRoot.categoryBitMask = 2
                            frameRoot.simdPosition = SIMD3<Float>(
                                Float(topPosition.x) + worldCenter.x,
                                Float(topPosition.y) + worldCenter.y,
                                Float(topPosition.z) + worldCenter.z
                            )
                            frameRoot.simdOrientation = quaternion

                            func addFrameBox(width: Double, height: Double,
                                             depth: Double, x: Float,
                                             y: Float, z: Float) {
                                let box = SCNBox(width: CGFloat(width),
                                                 height: CGFloat(height),
                                                 length: CGFloat(depth),
                                                 chamferRadius: 0.006)
                                box.materials = [frameMaterial]
                                let node = SCNNode(geometry: box)
                                node.position = SCNVector3(x, y, z)
                                node.categoryBitMask = 2
                                frameRoot.addChildNode(node)
                            }

                            if part.style == .bumper {
                                let frontZ = cabinetDepth / 2
                                let frameDepth = Float(part.depth)
                                // Front crossbar.
                                addFrameBox(width: part.width,
                                            height: part.height,
                                            depth: 0.08,
                                            x: 0, y: 0,
                                            z: frontZ - 0.04)
                                // Two side arms extending backwards.
                                let armWidth = 0.055
                                let armX = Float(part.width / 2 - armWidth / 2)
                                let armZ = frontZ - frameDepth / 2
                                addFrameBox(width: armWidth,
                                            height: part.height,
                                            depth: part.depth,
                                            x: -armX, y: 0, z: armZ)
                                addFrameBox(width: armWidth,
                                            height: part.height,
                                            depth: part.depth,
                                            x:  armX, y: 0, z: armZ)
                                // Rear crossbar.
                                addFrameBox(width: part.width,
                                            height: part.height,
                                            depth: 0.06,
                                            x: 0, y: 0,
                                            z: frontZ - frameDepth + 0.03)
                            } else {
                                addFrameBox(width: part.width,
                                            height: part.height,
                                            depth: part.depth,
                                            x: 0, y: 0,
                                            z: cabinetDepth / 2 - Float(part.depth) / 2)
                            }

                            rigNode.addChildNode(frameRoot)
                            offsetY += part.height / 2
                        }
                    }
                }

                rigNodes[rig.id] = elementNodes

                let labelPoint = SCNVector3(Float(rig.position?.x ?? 0),
                                            Float(topY + 0.8),
                                            Float(rig.position?.z ?? 0))
                rigLabelPositions[rig.id] = labelPoint
            }
        }

        private func makeAimNode(material: SCNMaterial, frontOffset: Float = 0) -> SCNNode {
            let root = SCNNode()
            root.categoryBitMask = 4
            root.renderingOrder = 50

            let shaftLength = aimLength * 0.76
            let headLength = aimLength * 0.24
            // Geometry origin is the center of the front face; rear-top
            // cabinets carry the grille one depth forward.
            let front = frontOffset

            let shaft = SCNCylinder(radius: aimRadius, height: CGFloat(shaftLength))
            shaft.radialSegmentCount = 6
            shaft.materials = [material]
            let shaftNode = SCNNode(geometry: shaft)
            shaftNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            shaftNode.position = SCNVector3(0, 0, front + shaftLength / 2)
            shaftNode.categoryBitMask = 4
            shaftNode.renderingOrder = 50
            shaftNode.castsShadow = false
            root.addChildNode(shaftNode)

            let head = SCNCone(topRadius: 0,
                               bottomRadius: aimRadius * 2.6,
                               height: CGFloat(headLength))
            head.radialSegmentCount = 8
            head.materials = [material]
            let headNode = SCNNode(geometry: head)
            headNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            headNode.position = SCNVector3(0, 0, front + shaftLength + headLength / 2)
            headNode.categoryBitMask = 4
            headNode.renderingOrder = 50
            headNode.castsShadow = false
            root.addChildNode(headNode)

            root.isHidden = true
            return root
        }

        private func orientation(pan: Double, tilt: Double, roll: Double) -> simd_quatf {
            let yaw = simd_quatf(angle: Float(pan * .pi / 180),
                                 axis: SIMD3<Float>(0, 1, 0))
            let pitch = simd_quatf(angle: Float(tilt * .pi / 180),
                                   axis: SIMD3<Float>(1, 0, 0))
            let rollQ = simd_quatf(angle: Float(roll * .pi / 180),
                                   axis: SIMD3<Float>(0, 0, 1))
            return yaw * pitch * rollQ
        }

        private func applyAimGroups(_ groups: Set<String>) {
            for (group, nodes) in aimNodesByGroup {
                let visible = groups.contains(group)
                for node in nodes {
                    node.isHidden = !visible
                }
            }
        }

        // MARK: Selection

        private func applySelection(_ id: String?, animated: Bool) {
            selectedRigID = id
            SCNTransaction.begin()
            SCNTransaction.animationDuration = animated ? 0.18 : 0

            for (rigID, nodes) in rigNodes {
                let selected = rigID == id
                for node in nodes {
                    node.scale = SCNVector3(1, 1, 1)
                }
                if let materials = rigMaterials[rigID] {
                    for material in materials {
                        material.emission.contents = selected
                            ? selectedAccentColor
                            : material.diffuse.contents
                        material.emission.intensity = selected ? 0.85 : (isLight ? 0.06 : 0.10)
                    }
                }
                if let aimMaterial = aimMaterials[rigID]?.first {
                    aimMaterial.diffuse.contents = selected
                        ? selectedAccentColor.withAlphaComponent(0.95)
                        : (aimBaseColors[rigID] ?? .white).withAlphaComponent(isLight ? 0.70 : 0.55)
                    aimMaterial.transparency = selected ? 0.92 : (isLight ? 0.74 : 0.60)
                }
            }

            selectionLabel?.removeFromParentNode()
            selectionLabel = nil
            if let id, let position = rigLabelPositions[id], let name = rigNames[id] {
                let point = SCNVector3(position.x,
                                       position.y + labelScale * 24,
                                       position.z)
                if let label = makeLabel(text: name,
                                         position: point,
                                         scale: labelScale * 1.25,
                                         color: selectedAccentColor) {
                    label.node.renderingOrder = 120
                    labelRoot.addChildNode(label.node)
                    selectionLabel = label.node
                }
            }

            SCNTransaction.commit()
        }

        private func makeLabel(text: String,
                               position: SCNVector3,
                               scale: Float,
                               color: UIColor) -> (node: SCNNode, material: SCNMaterial)? {
            let textGeometry = SCNText(string: text, extrusionDepth: 0)
            textGeometry.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
            textGeometry.flatness = 0.1

            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = color
            material.emission.contents = color
            material.emission.intensity = 0.8
            material.writesToDepthBuffer = false
            material.readsFromDepthBuffer = false
            textGeometry.materials = [material]

            let node = SCNNode(geometry: textGeometry)
            let (minBox, maxBox) = node.boundingBox
            node.pivot = SCNMatrix4MakeTranslation((minBox.x + maxBox.x) / 2,
                                                   (minBox.y + maxBox.y) / 2,
                                                   0)
            node.position = position
            node.scale = SCNVector3(scale, scale, scale)
            node.categoryBitMask = 8
            node.renderingOrder = 100
            node.constraints = [SCNBillboardConstraint()]
            return (node, material)
        }

        // MARK: Camera

        private func applyInitialFrameIfNeeded(_ view: SCNView) {
            guard needsInitialFrame, view.bounds.width > 10, let bounds = isoBounds else { return }
            needsInitialFrame = false
            applyPresetRaw(.iso, bounds: bounds, animated: false)
        }

        private func apply(preset: CameraPreset) {
            let bounds: WorldBounds
            switch preset {
            case .scene:
                guard let contentBounds else { return }
                bounds = contentBounds
            case .iso:
                guard let isoBounds else { return }
                bounds = isoBounds
            default:
                guard let focusBounds else { return }
                bounds = focusBounds
            }
            applyPresetRaw(preset, bounds: bounds, animated: true)
        }

        private var cameraDirection: SIMD3<Double> {
            let ce = cos(cameraElevation)
            let se = sin(cameraElevation)
            return SIMD3(ce * sin(cameraAzimuth), se, ce * cos(cameraAzimuth))
        }

        private func applyPresetRaw(_ preset: CameraPreset,
                                    bounds: WorldBounds,
                                    animated: Bool) {
            guard let cameraNode, let view else { return }
            activeBounds = bounds
            cameraTarget = bounds.center.simd

            let aspect = view.bounds.width > 10
                ? Double(view.bounds.width / view.bounds.height)
                : 0.6
            let orthographic = preset == .top || preset == .front || preset == .side
            cameraIsOrthographic = orthographic
            cameraUpTop = preset == .top

            switch preset {
            case .iso, .scene:
                cameraAzimuth = atan2(0.90, 1.05)
                cameraElevation = atan2(0.42, sqrt(0.90 * 0.90 + 1.05 * 1.05))
            case .front:
                cameraAzimuth = 0
                cameraElevation = 0.001
            case .top:
                cameraAzimuth = 0
                cameraElevation = .pi / 2 - 0.001
            case .side:
                cameraAzimuth = .pi / 2
                cameraElevation = 0.001
            }

            if orthographic {
                let vertical: Double
                let horizontal: Double
                switch preset {
                case .top:
                    vertical = bounds.size.z
                    horizontal = bounds.size.x
                case .side:
                    vertical = bounds.size.y
                    horizontal = bounds.size.z
                default:
                    vertical = bounds.size.y
                    horizontal = bounds.size.x
                }
                cameraOrthoScale = max(vertical / 2, horizontal / (2 * aspect)) * 1.06
                cameraDistance = max(10, bounds.radius * 3)
            } else {
                cameraDistance = fitDistance(bounds: bounds,
                                             direction: cameraDirection,
                                             up: SIMD3(0, 1, 0),
                                             view: view)
            }

            if let camera = cameraNode.camera {
                camera.usesOrthographicProjection = orthographic
                camera.orthographicScale = cameraOrthoScale
                camera.fieldOfView = 48
            }
            applyCamera(animated: animated)
        }

        private func applyCamera(animated: Bool) {
            guard let cameraNode else { return }
            let direction = cameraDirection
            let position = cameraTarget + direction * cameraDistance
            let up = cameraUpTop
                ? SCNVector3(0, 0, -1)
                : SCNVector3(0, 1, 0)

            SCNTransaction.begin()
            SCNTransaction.animationDuration = animated ? 0.55 : 0
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            cameraNode.position = SCNVector3(Float(position.x),
                                             Float(position.y),
                                             Float(position.z))
            cameraNode.look(at: SCNVector3(Float(cameraTarget.x),
                                           Float(cameraTarget.y),
                                           Float(cameraTarget.z)),
                            up: up,
                            localFront: SCNVector3(0, 0, -1))
            cameraNode.camera?.usesOrthographicProjection = cameraIsOrthographic
            cameraNode.camera?.orthographicScale = cameraOrthoScale
            SCNTransaction.commit()
        }

        private func fitDistance(bounds: WorldBounds,
                                 direction: SIMD3<Double>,
                                 up: SIMD3<Double>,
                                 view: SCNView) -> Double {
            let dir = simd_normalize(direction)
            let viewDir = -dir
            var upHint = simd_normalize(up)
            if abs(simd_dot(upHint, viewDir)) > 0.98 {
                upHint = SIMD3(0, 0, -1)
            }
            let right = simd_normalize(simd_cross(viewDir, upHint))
            let upCam = simd_normalize(simd_cross(right, viewDir))

            let aspect = view.bounds.width > 10
                ? Double(view.bounds.width / view.bounds.height)
                : 0.6
            let fovY = 48.0 * .pi / 180
            let fovX = 2 * atan(tan(fovY / 2) * aspect)
            let center = bounds.center.simd

            var distance = 2.5
            for corner in bounds.corners {
                let rel = corner.simd - center
                let x = abs(simd_dot(rel, right))
                let y = abs(simd_dot(rel, upCam))
                let z = simd_dot(rel, viewDir)
                distance = max(distance,
                               x / tan(fovX / 2) - z,
                               y / tan(fovY / 2) - z)
            }
            return max(2.5, distance * 1.03)
        }

        private func focusRig(_ id: String) {
            guard let view else { return }
            let positions = rigNodes[id]?.compactMap { $0.simdPosition } ?? []
            let elements = positions.map {
                ScenePoint(x: Double($0.x), y: Double($0.y), z: Double($0.z))
            }
            guard let base = WorldBounds(points: elements) else { return }
            let bounds = base.expanded(by: 0.7)

            cameraTarget = bounds.center.simd
            cameraIsOrthographic = false
            cameraUpTop = false
            cameraElevation = min(1.45, max(-1.45, cameraElevation))
            cameraDistance = fitDistance(bounds: bounds,
                                         direction: cameraDirection,
                                         up: SIMD3(0, 1, 0),
                                         view: view) * 1.15
            applyCamera(animated: true)
        }

        // MARK: Gestures

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            (gestureRecognizer is UIPinchGestureRecognizer && otherGestureRecognizer is UIPanGestureRecognizer) ||
            (gestureRecognizer is UIPanGestureRecognizer && otherGestureRecognizer is UIPinchGestureRecognizer)
        }

        @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard let view = gesture.view else { return }
            let translation = gesture.translation(in: view)
            gesture.setTranslation(.zero, in: view)

            cameraAzimuth -= Double(translation.x) * 0.006
            cameraElevation -= Double(translation.y) * 0.006
            cameraElevation = min(1.48, max(-1.48, cameraElevation))
            cameraUpTop = false
            applyCamera(animated: false)
        }

        @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
            let scale = max(0.01, Double(gesture.scale))
            gesture.scale = 1
            let radius = activeBounds?.radius ?? 10

            if cameraIsOrthographic {
                cameraOrthoScale /= scale
                cameraOrthoScale = min(max(cameraOrthoScale, radius * 0.04), radius * 15)
            } else {
                cameraDistance /= scale
                cameraDistance = min(max(cameraDistance, radius * 0.15), radius * 15)
            }
            applyCamera(animated: false)
        }

        @objc private func handleTwoFingerPan(_ gesture: UIPanGestureRecognizer) {
            guard let view = gesture.view else { return }
            let translation = gesture.translation(in: view)
            gesture.setTranslation(.zero, in: view)

            let radius = activeBounds?.radius ?? 10
            let worldPerPoint: Double
            if cameraIsOrthographic {
                worldPerPoint = (2 * cameraOrthoScale) / Double(max(view.bounds.height, 1))
            } else {
                let halfFov = 24.0 * .pi / 180
                worldPerPoint = (2 * cameraDistance * tan(halfFov)) / Double(max(view.bounds.height, 1))
            }

            let forward = -cameraDirection
            var upHint = cameraUpTop ? SIMD3<Double>(0, 0, -1) : SIMD3<Double>(0, 1, 0)
            if abs(simd_dot(upHint, forward)) > 0.98 {
                upHint = SIMD3(0, 0, -1)
            }
            let right = simd_normalize(simd_cross(forward, upHint))
            let upCam = simd_normalize(simd_cross(right, forward))
            cameraTarget += right * (-Double(translation.x) * worldPerPoint)
                + upCam * (Double(translation.y) * worldPerPoint)

            // Keep panning within a sane distance of the project.
            let limit = max(radius * 3, 20)
            let offset = cameraTarget - (activeBounds?.center.simd ?? cameraTarget)
            if simd_length(offset) > limit {
                let clamped = simd_normalize(offset) * limit
                cameraTarget = (activeBounds?.center.simd ?? cameraTarget) + clamped
            }
            applyCamera(animated: false)
        }

        // MARK: Tap

        @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? SCNView else { return }
            let point = gesture.location(in: view)
            let results = view.hitTest(point, options: [
                SCNHitTestOption.categoryBitMask: 2,
                SCNHitTestOption.searchMode: SCNHitTestSearchMode.closest.rawValue
            ])

            for result in results {
                var node: SCNNode? = result.node
                while let current = node {
                    if let name = current.name, name.hasPrefix("rig:") {
                        onSelect?(String(name.dropFirst(4)))
                        return
                    }
                    node = current.parent
                }
            }
            onSelect?(nil)
        }
    }
}

// MARK: - Bounds corners

private extension WorldBounds {
    var corners: [ScenePoint] {
        [
            ScenePoint(x: min.x, y: min.y, z: min.z),
            ScenePoint(x: max.x, y: min.y, z: min.z),
            ScenePoint(x: min.x, y: max.y, z: min.z),
            ScenePoint(x: max.x, y: max.y, z: min.z),
            ScenePoint(x: min.x, y: min.y, z: max.z),
            ScenePoint(x: max.x, y: min.y, z: max.z),
            ScenePoint(x: min.x, y: max.y, z: max.z),
            ScenePoint(x: max.x, y: max.y, z: max.z)
        ]
    }
}

private extension UIColor {
    func darkened(by amount: CGFloat) -> UIColor {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 1
        if getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
            return UIColor(red: max(0, red - amount),
                           green: max(0, green - amount),
                           blue: max(0, blue - amount),
                           alpha: alpha)
        }
        return self
    }

    func muted(saturation maxSaturation: CGFloat, brightness maxBrightness: CGFloat) -> UIColor {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 1
        if getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) {
            return UIColor(hue: hue,
                           saturation: min(saturation, maxSaturation),
                           brightness: min(brightness, maxBrightness),
                           alpha: alpha)
        }
        return self
    }

    func blended(with other: UIColor, amount: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 1
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 1
        if getRed(&r1, green: &g1, blue: &b1, alpha: &a1),
           other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2) {
            let t = min(1, max(0, amount))
            return UIColor(red: r1 + (r2 - r1) * t,
                           green: g1 + (g2 - g1) * t,
                           blue: b1 + (b2 - b1) * t,
                           alpha: a1 + (a2 - a1) * t)
        }
        return self
    }
}
