import DecorInterface
import Foundation
import RealityKit
import simd

/// One face of a piece's model, in room metres: the room's pivot, the floor's top at y 0.014, the walls
/// at x and z -0.5, the frame the cat's splats are drawn in.
struct Triangle: Equatable {
  let a, b, c: SIMD3<Float>
}

enum ItemMeshError: Error, CustomStringConvertible {
  case unknownItem(String)
  /// The Bedroom's own furniture is built in code (`BedroomFurniture`) and `ItemMeshes.build` is not set.
  case noModel(String)
  case missingFile(String)
  case emptyModel(String)

  var description: String {
    switch self {
    case .unknownItem(let id): "\(id) is not in the decor catalog"
    case .noModel(let id): "\(id) has no model file and no builder: the app builds it in code"
    case .missingFile(let name): "\(name).usdz is not in apps/ios/Nooki/Resources"
    case .emptyModel(let name): "\(name).usdz has no triangles"
    }
  }
}

/// The triangles of `item` standing at `placement`, from the model the room draws (`DecorItem.assetName`),
/// sized and placed as `DecorStage` does. The shift a piece is drawn with to lie flush against a wall
/// or a neighbour is left out, as the harness's footprints leave it out; the `in:` form adds it.
func itemTriangles(item: String, placement: Placement) throws -> [Triangle] {
  try ItemMeshes.triangles(item: item, placement: placement, shift: .zero)
}

/// As `itemTriangles(item:placement:)`, with the flush shift `layout` gives the piece.
func itemTriangles(item: String, placement: Placement, in layout: DecorLayout) throws -> [Triangle] {
  let room: DecorRoom = placement.space == .bedroom ? .bedroom : .home
  let flush = layout.flushShift(of: placement, in: room)
  return try ItemMeshes.triangles(
    item: item, placement: placement, shift: SIMD2(Float(flush.dx), Float(flush.dz)))
}

/// What never moves in the Home room (`Room_furniture.usdz`: the round window, the shelf, the picture,
/// the fairy lights' wire), which the app adds at the pivot's origin as it is.
func roomFixtureTriangles() throws -> [Triangle] {
  try ItemMeshes.model(named: "Room_furniture").triangles
}

enum ItemMeshes {
  /// `DecorStage.floorY`: the holder of a floor piece stands this high.
  static let floorY: Float = 0.014
  /// `DecorStage.wallInset`: the walls' inside faces.
  static let wallInset: Float = 0.5

  /// A model's triangles in its template's frame, the frame `DecorStage.Template.entity` gives its holder.
  struct Model {
    let triangles: [Triangle]
    /// Each edge's number of faces: 2 everywhere on a closed shell.
    let openEdges: Int
  }

  static let resources = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "apps/ios/Nooki/Resources")

  /// Builds a piece that has no model file, as the Bedroom's `DecorStage` does with its `build`:
  /// `bedroomPiece` from tools/item-meshes' BedroomPieces. Unset, such a piece throws `noModel`.
  static var build: ((DecorItem) -> Entity?)?

  private static var templates: [String: Model] = [:]
  private static var files: [String: URL]?

  static func triangles(item id: String, placement: Placement, shift: SIMD2<Float>) throws
    -> [Triangle]
  {
    let template = try model(for: id)
    let holder = holderTransform(placement: placement, shift: shift)
    return template.triangles.map { triangle in
      Triangle(a: holder(triangle.a), b: holder(triangle.b), c: holder(triangle.c))
    }
  }

  /// The model `id` draws, sized as `DecorStage.loaded` sizes it. A piece of the room's own furniture
  /// is modelled round its home cell and drawn as it is.
  static func model(for id: String) throws -> Model {
    guard let item = DecorItem.item(shopID: id) else { throw ItemMeshError.unknownItem(id) }
    let key = item.assetName.isEmpty ? id : item.isBase ? item.assetName : "\(item.assetName)@\(id)"
    if let known = templates[key] { return known }
    let made = try item.assetName.isEmpty ? built(item) : item.isBase ? model(named: item.assetName) : sized(item)
    templates[key] = made
    return made
  }

  /// A file's triangles where the app puts it unchanged.
  static func model(named name: String) throws -> Model {
    if let known = templates[name] { return known }
    let entity = try load(name)
    let made = try Model(triangles: triangles(of: entity, named: name))
    templates[name] = made
    return made
  }

  /// `DecorStage.load` with a builder: the built tree as it is.
  private static func built(_ item: DecorItem) throws -> Model {
    guard let entity = build?(item) else { throw ItemMeshError.noModel(item.id) }
    return try Model(triangles: triangles(of: entity, named: item.id))
  }

  /// `DecorStage.loaded` for a shop piece: `fit`'s measure scaled to `size`, the bottom middle (floor) or
  /// the back middle (wall) at the template's origin.
  private static func sized(_ item: DecorItem) throws -> Model {
    let entity = try load(item.assetName)
    let bounds = entity.visualBounds(relativeTo: nil)
    let measure = item.fit == .width ? bounds.extents.x : bounds.extents.y
    guard measure > 0 else { throw ItemMeshError.emptyModel(item.assetName) }
    let scale = Float(item.size) / measure
    entity.scale = .init(repeating: scale)
    switch item.mount {
    case .floor:
      entity.position = [-bounds.center.x * scale, -bounds.min.y * scale, -bounds.center.z * scale]
    case .wall:
      entity.position = [-bounds.center.x * scale, -bounds.center.y * scale, -bounds.min.z * scale]
    }
    let template = Entity()
    template.addChild(entity)
    return try Model(triangles: triangles(of: template, named: item.assetName))
  }

  /// `DecorStage.place`: where the holder stands and how it is turned.
  private static func holderTransform(placement: Placement, shift: SIMD2<Float>)
    -> (SIMD3<Float>) -> SIMD3<Float>
  {
    let along = Float(DecorGrid.metres(placement.u))
    let wallHeight = Float(DecorGrid.wallHeight)
    let position: SIMD3<Float>
    let orientation: simd_quatf
    switch placement.surface {
    case .floor:
      position = [along + shift.x, floorY, Float(DecorGrid.metres(placement.v)) + shift.y]
      orientation = simd_quatf(angle: Float(placement.angle), axis: [0, 1, 0])
    case .backWall:
      position = [along + shift.x, wallHeight, -wallInset]
      orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
    case .leftWall:
      position = [-wallInset, wallHeight, along + shift.y]
      orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
    }
    return { orientation.act($0) + position }
  }

  private static func load(_ name: String) throws -> Entity {
    guard let url = try file(named: name) else { throw ItemMeshError.missingFile(name) }
    return try Entity.load(contentsOf: url)
  }

  /// The bundle is flat on a phone; here the files lie in Resources' folders (Decor, Shop, Room).
  private static func file(named name: String) throws -> URL? {
    if let files { return files[name] }
    var found: [String: URL] = [:]
    let walk = FileManager.default.enumerator(at: resources, includingPropertiesForKeys: nil)
    while let url = walk?.nextObject() as? URL {
      guard url.pathExtension == "usdz" else { continue }
      found[url.deletingPathExtension().lastPathComponent] = url
    }
    files = found
    return found[name]
  }

  /// Every mesh part under `root`, through each entity's transform and each mesh instance's own.
  private static func triangles(of root: Entity, named name: String) throws -> [Triangle] {
    var out: [Triangle] = []
    var stack = [root]
    while let entity = stack.popLast() {
      stack.append(contentsOf: entity.children)
      guard let mesh = entity.components[ModelComponent.self]?.mesh else { continue }
      let toRoot = entity.transformMatrix(relativeTo: root)
      for instance in mesh.contents.instances {
        guard let model = mesh.contents.models[instance.model] else { continue }
        let toRootFromModel = toRoot * instance.transform
        for part in model.parts {
          out += triangles(of: part, through: toRootFromModel)
        }
      }
    }
    guard !out.isEmpty else { throw ItemMeshError.emptyModel(name) }
    return out
  }

  private static func triangles(of part: MeshResource.Part, through matrix: simd_float4x4)
    -> [Triangle]
  {
    let positions = part.positions.elements.map { point in
      let moved = matrix * SIMD4(point, 1)
      return SIMD3(moved.x, moved.y, moved.z)
    }
    let indices = part.triangleIndices?.elements.map(Int.init) ?? Array(positions.indices)
    return stride(from: 0, to: indices.count - 2, by: 3).map { start in
      Triangle(
        a: positions[indices[start]], b: positions[indices[start + 1]],
        c: positions[indices[start + 2]])
    }
  }
}

extension ItemMeshes.Model {
  init(triangles: [Triangle]) {
    self.init(triangles: triangles, openEdges: Self.openEdges(of: triangles))
  }

  /// Edges with one face only, vertices welded at 0.1 mm: a closed shell has none. A model made of
  /// several closed shells that touch still counts as closed.
  private static func openEdges(of triangles: [Triangle]) -> Int {
    let weld: Float = 10_000
    func key(_ point: SIMD3<Float>) -> SIMD3<Int32> {
      SIMD3(Int32((point.x * weld).rounded()), Int32((point.y * weld).rounded()),
        Int32((point.z * weld).rounded()))
    }
    struct Edge: Hashable {
      let a, b: SIMD3<Int32>
    }
    var faces: [Edge: Int] = [:]
    for triangle in triangles {
      let corners = [key(triangle.a), key(triangle.b), key(triangle.c)]
      for (from, to) in [(0, 1), (1, 2), (2, 0)] {
        let ordered = [corners[from], corners[to]].sorted { lhs, rhs in
          (lhs.x, lhs.y, lhs.z) < (rhs.x, rhs.y, rhs.z)
        }
        faces[Edge(a: ordered[0], b: ordered[1]), default: 0] += 1
      }
    }
    return faces.values.filter { $0 % 2 == 1 }.count
  }
}
