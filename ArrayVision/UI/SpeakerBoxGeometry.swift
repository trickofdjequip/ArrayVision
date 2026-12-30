import SceneKit
import simd

/// Builds a cabinet silhouette from the L-Acoustics dimension data.
/// The local origin is the center of the front face; the enclosure extends
/// backward along -Z. Front and rear faces can differ in width and height,
/// which covers line arrays, A-series wedges and ARCS trapezoids.
enum SpeakerBoxGeometryOrigin {
    case center
    case bottom
    case top
    /// Rear-top anchor: the body extends down and forward (+Z), used by
    /// ArrayCalc flown d&b J-SUB cabinets.
    case rearTop
}

enum SpeakerBoxGeometry {
    static func make(_ size: SpeakerBoxSize, origin: SpeakerBoxGeometryOrigin = .center) -> SCNGeometry {
        if let profile = size.profile, profile.count >= 3 {
            return makeProfile(size, profile)
        }
        if let outline = size.outline, outline.count >= 3 {
            return makeOutline(size, outline, origin: origin)
        }
        if let plan = size.plan, plan.count >= 3 {
            return makePlan(size, plan, origin: origin)
        }
        let depth = Float(size.depth)
        let yShift: Float
        let zShift: Float
        switch origin {
        case .center:
            yShift = 0
            zShift = 0
        case .bottom:
            yShift = Float(size.frontHeight) / 2
            zShift = 0
        case .top:
            yShift = -Float(size.frontHeight) / 2
            zShift = 0
        case .rearTop:
            yShift = -Float(size.frontHeight) / 2
            zShift = depth
        }
        let fw = Float(size.frontWidth) / 2
        let rw = Float(size.rearWidth) / 2
        let fh = Float(size.frontHeight) / 2
        let rh = Float(size.rearHeight) / 2

        let frontZ: Float = 0
        let rearZ = -depth

        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var frontIndices: [Int32] = []
        var sideIndices: [Int32] = []

        func addFace(_ points: [SCNVector3],
                     normal: SCNVector3,
                     front: Bool = false) {
            let base = Int32(vertices.count)
            for point in points {
                vertices.append(SCNVector3(point.x, point.y + yShift, point.z + zShift))
                normals.append(normal)
            }
            let indices = [base, base + 1, base + 2,
                           base, base + 2, base + 3]
            if front {
                frontIndices.append(contentsOf: indices)
            } else {
                sideIndices.append(contentsOf: indices)
            }
        }

        // Front (+Z) and rear faces.
        addFace([
            SCNVector3(-fw, -fh, frontZ),
            SCNVector3( fw, -fh, frontZ),
            SCNVector3( fw,  fh, frontZ),
            SCNVector3(-fw,  fh, frontZ)
        ], normal: SCNVector3(0, 0, 1), front: true)

        addFace([
            SCNVector3( rw, -rh , rearZ),
            SCNVector3(-rw, -rh , rearZ),
            SCNVector3(-rw,  rh , rearZ),
            SCNVector3( rw,  rh , rearZ)
        ], normal: SCNVector3(0, 0, -1))

        // Side trapezoids.
        addFace([
            SCNVector3(-fw, -fh, frontZ),
            SCNVector3(-rw, -rh , rearZ),
            SCNVector3(-rw,  rh , rearZ),
            SCNVector3(-fw,  fh, frontZ)
        ], normal: SCNVector3(-1, 0, 0))

        addFace([
            SCNVector3( fw, -fh, frontZ),
            SCNVector3( rw, -rh , rearZ),
            SCNVector3( rw,  rh , rearZ),
            SCNVector3( fw,  fh, frontZ)
        ], normal: SCNVector3(1, 0, 0))

        // Sloped top and bottom.
        let topNormal = simd_normalize(simd_float3(0, depth, fh - rh))
        addFace([
            SCNVector3(-fw, fh, frontZ),
            SCNVector3(-rw, rh , rearZ),
            SCNVector3( rw, rh , rearZ),
            SCNVector3( fw, fh, frontZ)
        ], normal: SCNVector3(topNormal.x, topNormal.y, topNormal.z))

        let bottomNormal = simd_normalize(simd_float3(0, depth, rh - fh))
        addFace([
            SCNVector3(-rw, -rh , rearZ),
            SCNVector3(-fw, -fh, frontZ),
            SCNVector3( fw, -fh, frontZ),
            SCNVector3( rw, -rh , rearZ)
        ], normal: SCNVector3(bottomNormal.x, bottomNormal.y, bottomNormal.z))

        let sources = [
            SCNGeometrySource(vertices: vertices),
            SCNGeometrySource(normals: normals)
        ]
        let frontElement = SCNGeometryElement(indices: frontIndices,
                                              primitiveType: .triangles)
        let sideElement = SCNGeometryElement(indices: sideIndices,
                                             primitiveType: .triangles)
        return SCNGeometry(sources: sources, elements: [frontElement, sideElement])
    }

    private static func makeProfile(_ size: SpeakerBoxSize,
                                    _ profile: [SpeakerBoxProfilePoint]) -> SCNGeometry {
        let minY = profile.map(\.height).min() ?? 0
        let maxY = profile.map(\.height).max() ?? 0
        let cy = (minY + maxY) / 2
        let halfW = Float(size.width) / 2
        // Y is centred on the node (the parser places the node at the
        // front-face centre); depth 0 stays at the node so the grille sits on
        // the stored front plane instead of moving forward by depth/2.
        let points = profile.map {
            (y: Float($0.height - cy), z: Float($0.depth))
        }

        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var indices: [Int32] = []

        func addTriangle(_ a: SCNVector3, _ b: SCNVector3,
                         _ c: SCNVector3, _ normal: SCNVector3) {
            let base = Int32(vertices.count)
            for point in [a, b, c] {
                vertices.append(point)
                normals.append(normal)
            }
            indices.append(contentsOf: [base, base + 1, base + 2])
        }

        let n = points.count
        // Swept outer surface: one quad per profile edge, full cabinet width.
        for i in 0..<n {
            let p1 = points[i]
            let p2 = points[(i + 1) % n]
            let dy = p2.y - p1.y
            let dz = p2.z - p1.z
            let length = max(0.0001, sqrt(dy * dy + dz * dz))
            let normal = SCNVector3(0, -dz / length, dy / length)
            let a = SCNVector3(-halfW, p1.y, p1.z)
            let b = SCNVector3( halfW, p1.y, p1.z)
            let c = SCNVector3( halfW, p2.y, p2.z)
            let d = SCNVector3(-halfW, p2.y, p2.z)
            addTriangle(a, b, c, normal)
            addTriangle(a, c, d, normal)
        }

        // Left/right end caps.
        for side in [-halfW, halfW] {
            let normal = SCNVector3(side < 0 ? -1 : 1, 0, 0)
            for i in 1..<(n - 1) {
                let p0 = points[0], p1 = points[i], p2 = points[i + 1]
                if side < 0 {
                    addTriangle(SCNVector3(side, p0.y, p0.z),
                                SCNVector3(side, p2.y, p2.z),
                                SCNVector3(side, p1.y, p1.z), normal)
                } else {
                    addTriangle(SCNVector3(side, p0.y, p0.z),
                                SCNVector3(side, p1.y, p1.z),
                                SCNVector3(side, p2.y, p2.z), normal)
                }
            }
        }

        let sources = [SCNGeometrySource(vertices: vertices),
                       SCNGeometrySource(normals: normals)]
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        return SCNGeometry(sources: sources, elements: [element])
    }

    /// Extrudes a plan (top view) silhouette vertically. Depth 0 is the front
    /// face and the enclosure extends backward along -Z, matching the box
    /// convention. Used for the X-Series rear chamfers/bowls.
    private static func makePlan(_ size: SpeakerBoxSize,
                                 _ plan: [SpeakerBoxPlanPoint],
                                 origin: SpeakerBoxGeometryOrigin) -> SCNGeometry {
        let yShift: Float
        var zShift: Float = 0
        switch origin {
        case .center: yShift = 0
        case .bottom: yShift = Float(size.frontHeight) / 2
        case .top: yShift = -Float(size.frontHeight) / 2
        case .rearTop:
            yShift = -Float(size.frontHeight) / 2
            zShift = Float(size.depth)
        }
        let points = plan.map { (depth: Float($0.depth), width: Float($0.width)) }
        let totalDepth = max(0.0001, points[points.count - 1].depth)
        let frontH = Float(size.frontHeight)
        let rearH = Float(size.rearHeight)
        func halfHeight(_ depth: Float) -> Float {
            let t = min(1, max(0, depth / totalDepth))
            return (frontH + (rearH - frontH) * t) / 2
        }

        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var frontIndices: [Int32] = []
        var sideIndices: [Int32] = []

        func addQuad(_ a: SCNVector3, _ b: SCNVector3, _ c: SCNVector3,
                     _ d: SCNVector3, normal: SCNVector3, front: Bool = false) {
            let base = Int32(vertices.count)
            for point in [a, b, c, d] {
                vertices.append(SCNVector3(point.x, point.y + yShift, point.z + zShift))
                normals.append(normal)
            }
            let indices = [base, base + 1, base + 2, base, base + 2, base + 3]
            if front {
                frontIndices.append(contentsOf: indices)
            } else {
                sideIndices.append(contentsOf: indices)
            }
        }

        // Front face.
        let fw = points[0].width / 2
        let fh = halfHeight(0)
        addQuad(
            SCNVector3(-fw, -fh, 0),
            SCNVector3( fw, -fh, 0),
            SCNVector3( fw,  fh, 0),
            SCNVector3(-fw,  fh, 0),
            normal: SCNVector3(0, 0, 1), front: true
        )

        // Rear face.
        let rear = points[points.count - 1]
        let rw = rear.width / 2
        let rh = halfHeight(rear.depth)
        let rz = -rear.depth
        addQuad(
            SCNVector3( rw, -rh, rz),
            SCNVector3(-rw, -rh, rz),
            SCNVector3(-rw,  rh, rz),
            SCNVector3( rw,  rh, rz),
            normal: SCNVector3(0, 0, -1)
        )

        for i in 0..<(points.count - 1) {
            let p1 = points[i]
            let p2 = points[i + 1]
            let z1 = -p1.depth
            let z2 = -p2.depth
            let w1 = p1.width / 2
            let w2 = p2.width / 2
            let h1 = halfHeight(p1.depth)
            let h2 = halfHeight(p2.depth)

            // Right and left plan walls.
            addQuad(
                SCNVector3( w1, -h1, z1),
                SCNVector3( w2, -h2, z2),
                SCNVector3( w2,  h2, z2),
                SCNVector3( w1,  h1, z1),
                normal: SCNVector3(1, 0, 0)
            )
            addQuad(
                SCNVector3(-w2, -h2, z2),
                SCNVector3(-w1, -h1, z1),
                SCNVector3(-w1,  h1, z1),
                SCNVector3(-w2,  h2, z2),
                normal: SCNVector3(-1, 0, 0)
            )

            // Top and bottom.
            addQuad(
                SCNVector3(-w1,  h1, z1),
                SCNVector3(-w2,  h2, z2),
                SCNVector3( w2,  h2, z2),
                SCNVector3( w1,  h1, z1),
                normal: SCNVector3(0, 1, 0)
            )
            addQuad(
                SCNVector3(-w2, -h2, z2),
                SCNVector3(-w1, -h1, z1),
                SCNVector3( w1, -h1, z1),
                SCNVector3( w2, -h2, z2),
                normal: SCNVector3(0, -1, 0)
            )
        }

        let sources = [SCNGeometrySource(vertices: vertices),
                       SCNGeometrySource(normals: normals)]
        let frontElement = SCNGeometryElement(indices: frontIndices,
                                              primitiveType: .triangles)
        let sideElement = SCNGeometryElement(indices: sideIndices,
                                             primitiveType: .triangles)
        return SCNGeometry(sources: sources, elements: [frontElement, sideElement])
    }

    /// Extrudes an asymmetric plan outline (x, depth) vertically.
    private static func makeOutline(_ size: SpeakerBoxSize,
                                    _ outline: [SpeakerBoxOutlinePoint],
                                    origin: SpeakerBoxGeometryOrigin) -> SCNGeometry {
        let yShift: Float
        var zShift: Float = 0
        switch origin {
        case .center: yShift = 0
        case .bottom: yShift = Float(size.frontHeight) / 2
        case .top: yShift = -Float(size.frontHeight) / 2
        case .rearTop:
            yShift = -Float(size.frontHeight) / 2
            zShift = Float(size.depth)
        }
        let halfH = Float(size.height) / 2
        let points = outline.map { (x: Float($0.x), z: Float(-$0.depth)) }
        let n = points.count

        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var indices: [Int32] = []

        func addTriangle(_ a: SCNVector3, _ b: SCNVector3, _ c: SCNVector3,
                         normal: SCNVector3) {
            let base = Int32(vertices.count)
            for point in [a, b, c] {
                vertices.append(SCNVector3(point.x, point.y + yShift, point.z + zShift))
                normals.append(normal)
            }
            indices.append(contentsOf: [base, base + 1, base + 2])
        }

        // Top and bottom caps (fan triangulation; X12/X15 outline is convex).
        for i in 1..<(n - 1) {
            let a = points[0], b = points[i], c = points[i + 1]
            addTriangle(SCNVector3(a.x, halfH, a.z),
                        SCNVector3(b.x, halfH, b.z),
                        SCNVector3(c.x, halfH, c.z),
                        normal: SCNVector3(0, 1, 0))
            addTriangle(SCNVector3(c.x, -halfH, c.z),
                        SCNVector3(b.x, -halfH, b.z),
                        SCNVector3(a.x, -halfH, a.z),
                        normal: SCNVector3(0, -1, 0))
        }

        // Vertical perimeter walls, with outward normals from the centroid.
        let centerX = points.reduce(Float(0)) { $0 + $1.x } / Float(n)
        let centerZ = points.reduce(Float(0)) { $0 + $1.z } / Float(n)
        for i in 0..<n {
            let p1 = points[i]
            let p2 = points[(i + 1) % n]
            var nx = (p1.x + p2.x) / 2 - centerX
            var nz = (p1.z + p2.z) / 2 - centerZ
            let length = max(0.0001, sqrt(nx * nx + nz * nz))
            nx /= length
            nz /= length
            let normal = SCNVector3(nx, 0, nz)
            addTriangle(SCNVector3(p1.x, -halfH, p1.z),
                        SCNVector3(p2.x, -halfH, p2.z),
                        SCNVector3(p2.x, halfH, p2.z),
                        normal: normal)
            addTriangle(SCNVector3(p1.x, -halfH, p1.z),
                        SCNVector3(p2.x, halfH, p2.z),
                        SCNVector3(p1.x, halfH, p1.z),
                        normal: normal)
        }

        let sources = [SCNGeometrySource(vertices: vertices),
                       SCNGeometrySource(normals: normals)]
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        return SCNGeometry(sources: sources, elements: [element])
    }

}
