import KitchenInterface
import RealityKit

/// What each baked model is made of. The bake gives every model one material, its colour atlas at one roughness
/// (tools/kitchen-art/blender/bake.js); this sets the surface per model once it loads: oiled wood, glazed ceramic
/// with a highlight, enamel on the appliances, and a steel blade on the knife, so they don't read as one plastic.
@MainActor
enum KitchenFinish {
    private struct Surface {
        var roughness: Float
        var clearcoat: Float = 0
        var clearcoatRoughness: Float = 0.1
        var metallic: Float = 0
    }

    private static let wood = Surface(roughness: 0.55, clearcoat: 0.15, clearcoatRoughness: 0.4)
    private static let glaze = Surface(roughness: 0.3, clearcoat: 0.9, clearcoatRoughness: 0.06)
    private static let glass = Surface(roughness: 0.06, clearcoat: 1, clearcoatRoughness: 0.02)
    private static let enamel = Surface(roughness: 0.35, clearcoat: 0.5, clearcoatRoughness: 0.12)
    private static let iron = Surface(roughness: 0.42, clearcoat: 0.2, clearcoatRoughness: 0.3)
    /// Polished: smooth enough that the light lies along the blade as one bright streak.
    private static let steel = Surface(roughness: 0.14, metallic: 1)
    private static let brushed = Surface(roughness: 0.34, metallic: 0.85)
    /// Fruit and vegetables: a soft sheen, short of wet.
    private static let produce = Surface(roughness: 0.48, clearcoat: 0.12, clearcoatRoughness: 0.35)

    /// The knife's blade and bolster are the model's -x end, in metres: its handle starts at 3.5 mm.
    private static let bladeEnd: Float = 0.0035

    static func apply(_ asset: KitchenAsset, to model: Entity) {
        switch asset {
        case .food: finish(model, produce)
        case .dish, .garnish: break
        case .appliance: finish(model, enamel)
        case .tool(let tool):
            switch tool {
            case .board, .spoon, .spatula: finish(model, wood)
            case .bowl, .plate, .shaker: finish(model, glaze)
            case .glass: finish(model, glass)
            case .pot: finish(model, enamel)
            case .pan, .tray: finish(model, iron)
            case .cloche, .whisk: finish(model, brushed)
            case .knife:
                finish(model, wood)
                for entity in model.models { splitBlade(entity) }
            }
        }
    }

    private static func finish(_ model: Entity, _ surface: Surface) {
        for entity in model.models {
            guard var component = entity.components[ModelComponent.self] else { continue }
            component.materials = component.materials.map { finished($0, surface) }
            entity.components.set(component)
        }
    }

    private static func finished(_ material: any Material, _ surface: Surface) -> any Material {
        guard var pbr = material as? PhysicallyBasedMaterial else { return material }
        pbr.roughness = .init(floatLiteral: surface.roughness)
        pbr.metallic = .init(floatLiteral: surface.metallic)
        pbr.clearcoat = .init(floatLiteral: surface.clearcoat)
        pbr.clearcoatRoughness = .init(floatLiteral: surface.clearcoatRoughness)
        return pbr
    }

    /// Gives the triangles of the blade end their own steel material: the bake merged blade, bolster and handle.
    private static func splitBlade(_ entity: Entity) {
        guard var component = entity.components[ModelComponent.self], let handle = component.materials.first else {
            return
        }
        var contents = component.mesh.contents
        var models: [MeshResource.Model] = []
        for var model in contents.models {
            var parts: [MeshResource.Part] = []
            for part in model.parts {
                let (blade, rest) = split(part)
                parts += [rest, blade].compactMap { $0 }
            }
            model.parts = MeshPartCollection(parts)
            models.append(model)
        }
        contents.models = MeshModelCollection(models)
        // In place: the model has just loaded, so no clone shares this mesh yet. A mesh that can't be rebuilt keeps
        // the knife whole, in wood.
        do {
            try component.mesh.replace(with: contents)
        } catch {
            return
        }
        component.materials = [handle, finished(handle, steel)]
        entity.components.set(component)
    }

    /// The part's triangles past `bladeEnd` toward -x as a part on material 1, and the rest on material 0.
    private static func split(_ part: MeshResource.Part) -> (blade: MeshResource.Part?, rest: MeshResource.Part?) {
        guard let indices = part.triangleIndices?.elements else { return (nil, part) }
        let positions = part.positions.elements
        var blade: [UInt32] = []
        var rest: [UInt32] = []
        for start in stride(from: 0, to: indices.count - 2, by: 3) {
            let triangle = indices[start..<start + 3]
            let middle = triangle.reduce(Float(0)) { $0 + positions[Int($1)].x } / 3
            if middle < bladeEnd {
                blade += triangle
            } else {
                rest += triangle
            }
        }
        return (piece(part, blade, id: "blade", material: 1), piece(part, rest, id: "rest", material: 0))
    }

    private static func piece(_ part: MeshResource.Part, _ indices: [UInt32], id: String, material: Int)
        -> MeshResource.Part? {
        guard !indices.isEmpty else { return nil }
        var piece = part
        piece.id = "\(part.id)-\(id)"
        piece.triangleIndices = MeshBuffer(indices)
        piece.materialIndex = material
        return piece
    }
}

private extension Entity {
    /// This entity and every one under it that draws a mesh.
    var models: [Entity] {
        (components.has(ModelComponent.self) ? [self] : []) + children.flatMap(\.models)
    }
}
