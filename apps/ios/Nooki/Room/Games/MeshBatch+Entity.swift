import RealityKit
import UIKit

extension MeshBatch {
    /// One model per material, under `parent`.
    func commit(into parent: Entity) {
        forEachMesh { hex, roughness, positions, normals, indices in
            var descriptor = MeshDescriptor(name: "batch")
            descriptor.positions = MeshBuffers.Positions(positions)
            descriptor.normals = MeshBuffers.Normals(normals)
            descriptor.primitives = .triangles(indices)
            guard let mesh = try? MeshResource.generate(from: [descriptor]) else { return }
            parent.addChild(ModelEntity(mesh: mesh, materials: [Clay.matte(hex, roughness: roughness)]))
        }
    }
}

extension Entity {
    /// Whether the top of an image is v = 1 or v = 0 on RealityKit's own planes, read from one so a mesh with its own
    /// coordinates matches.
    private static let planeTopV: Float = {
        let mesh = MeshResource.generatePlane(width: 1, height: 1)
        guard let part = mesh.contents.models.first?.parts.first, let coordinates = part.textureCoordinates else { return 1 }
        let positions = Array(part.positions.elements)
        let uvs = Array(coordinates.elements)
        guard positions.count == uvs.count,
              let top = positions.indices.max(by: { positions[$0].y < positions[$1].y }) else { return 1 }
        return uvs[top].y > 0.5 ? 1 : 0
    }()

    /// A tall wall standing on the floor from `start` to `end` (x, z), facing the side its left-to-right direction
    /// crosses up to, painted with a vertical `top`-to-`bottom` fade so the room has a ceiling shade and no edge.
    @discardableResult
    func fadedWall(from start: SIMD2<Float>, to end: SIMD2<Float>, height: Float, top: UInt32, bottom: UInt32) -> Entity? {
        guard let texture = Self.fadeTexture(top: top, bottom: bottom) else { return nil }
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(texture: .init(texture))
        material.roughness = .init(floatLiteral: 0.9)
        material.metallic = .init(floatLiteral: 0)
        material.faceCulling = .none
        let a = SIMD3<Float>(start.x, 0, start.y), b = SIMD3<Float>(end.x, 0, end.y)
        let normal = simd_normalize(simd_cross(b - a, [0, 1, 0]))
        let topIsOne = Self.planeTopV > 0.5
        let corners = [a, b, b + [0, height, 0], a + [0, height, 0]]
        let uvs: [SIMD2<Float>] = [[0, topIsOne ? 0 : 1], [1, topIsOne ? 0 : 1], [1, topIsOne ? 1 : 0], [0, topIsOne ? 1 : 0]]
        var piece = MeshDescriptor(name: "wall")
        piece.positions = MeshBuffers.Positions(corners)
        piece.normals = MeshBuffers.Normals(Array(repeating: normal, count: 4))
        piece.textureCoordinates = MeshBuffers.TextureCoordinates(uvs)
        piece.primitives = .triangles([0, 1, 2, 0, 2, 3])
        guard let mesh = try? MeshResource.generate(from: [piece]) else { return nil }
        let wall = ModelEntity(mesh: mesh, materials: [material])
        addChild(wall)
        return wall
    }

    private static func fadeTexture(top: UInt32, bottom: UInt32) -> TextureResource? {
        let size = CGSize(width: 4, height: 128)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let colors = [UIColor(hex: top).cgColor, UIColor(hex: bottom).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else {
                return
            }
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
        return image.cgImage.flatMap { try? TextureResource(image: $0, options: .init(semantic: .color)) }
    }
}
