import SceneKit
import simd

/// Builds a cabinet silhouette from the front/rear heights in the speaker
/// database. Most line-array enclosures are trapezoids in side view, not
/// plain boxes, so the 3D view uses an extruded profile instead of SCNBox.
enum SpeakerBoxGeometry {
    static func make(_ size: SpeakerBoxSize) -> SCNGeometry {
        let w = Float(size.width)
        let d = Float(size.depth)
        let hf = Float(size.frontHeight)
        let hr = Float(size.rearHeight)

        let frontZ = d / 2
        let rearZ = -d / 2
        let halfW = w / 2

        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var frontIndices: [Int32] = []
        var sideIndices: [Int32] = []

        func addFace(_ points: [SCNVector3],
                     normal: SCNVector3,
                     front: Bool = false) {
            let base = Int32(vertices.count)
            for point in points {
                vertices.append(point)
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

        // Front (+Z) and rear (-Z).
        addFace([
            SCNVector3(-halfW, -hf / 2, frontZ),
            SCNVector3( halfW, -hf / 2, frontZ),
            SCNVector3( halfW,  hf / 2, frontZ),
            SCNVector3(-halfW,  hf / 2, frontZ)
        ], normal: SCNVector3(0, 0, 1), front: true)

        addFace([
            SCNVector3( halfW, -hr / 2, rearZ),
            SCNVector3(-halfW, -hr / 2, rearZ),
            SCNVector3(-halfW,  hr / 2, rearZ),
            SCNVector3( halfW,  hr / 2, rearZ)
        ], normal: SCNVector3(0, 0, -1))

        // Left and right trapezoids.
        addFace([
            SCNVector3(-halfW, -hf / 2, frontZ),
            SCNVector3(-halfW, -hr / 2, rearZ),
            SCNVector3(-halfW,  hr / 2, rearZ),
            SCNVector3(-halfW,  hf / 2, frontZ)
        ], normal: SCNVector3(-1, 0, 0))

        addFace([
            SCNVector3( halfW, -hr / 2, rearZ),
            SCNVector3( halfW, -hf / 2, frontZ),
            SCNVector3( halfW,  hf / 2, frontZ),
            SCNVector3( halfW,  hr / 2, rearZ)
        ], normal: SCNVector3(1, 0, 0))

        // Top and bottom slopes (normalized so the shading stays smooth).
        let slope = SCNVector3(0, frontZ - rearZ, hf / 2 - hr / 2)
        let topNormal = simd_normalize(simd_float3(slope.x, slope.y, slope.z))
        let top = SCNVector3(topNormal.x, topNormal.y, topNormal.z)
        addFace([
            SCNVector3(-halfW, hf / 2, frontZ),
            SCNVector3(-halfW, hr / 2, rearZ),
            SCNVector3( halfW, hr / 2, rearZ),
            SCNVector3( halfW, hf / 2, frontZ)
        ], normal: top)
        addFace([
            SCNVector3(-halfW, -hr / 2, rearZ),
            SCNVector3(-halfW, -hf / 2, frontZ),
            SCNVector3( halfW, -hf / 2, frontZ),
            SCNVector3( halfW, -hr / 2, rearZ)
        ], normal: SCNVector3(-top.x, -top.y, -top.z))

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
}
