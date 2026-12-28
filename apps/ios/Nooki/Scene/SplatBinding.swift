import Foundation
import simd
import Synchronization

/// A splat body bound to the triangles of its mesh (`<name>.mesh` and `<name>.bind`, written by the night pipeline's
/// night/fur/bindfile.py): each splat rides one triangle, placed by barycentric weights and an offset along the
/// normal, turned and stretched with the triangle. Splats bound to no triangle (the collar and bell, the lids) follow
/// their skin row as every splat does without a binding. Laid out for `SplatSkinner`'s passes.
nonisolated struct SplatBinding {
    static let unbound = UInt32.max
    /// Words a splat's record takes: triangle, u, v, offset, rotation (w, x, y, z) in the rest triangle's frame, log
    /// scale (3), a pad.
    static let recordWords = 12
    /// Floats each rest triangle takes in `rest`: its edge matrix inverted, its orthonormal frame, its size, a pad.
    static let restFloats = 20

    nonisolated enum Failure: Error, Equatable {
        case missing(String)
        case malformed(String)
    }

    /// Rest vertices, 4 floats each (the 4th 0).
    let vertices: [Float]
    /// Per vertex 4 bone indices then 4 weights out of 255, as skin rows.
    let vertexSkin: [UInt8]
    /// Corners of each triangle, 4 words each (the 4th 0).
    let triangles: [UInt32]
    /// Per triangle, columns first: E⁻¹ for E = [e1 | e2 | n·s], the frame [t | n×t | n], s = √|e1×e2|, a pad.
    let rest: [Float]
    /// Per splat, in the splat file's order: raw little-endian words, floats as their bits.
    private(set) var records: [UInt32]
    /// Pose-space offsets of the mesh's rest vertices (`<name>.correctives`), nil without the file.
    let correctives: SplatCorrectives?

    private static let used = Mutex(true)

    /// Labs → Performance draws her splats by their bones alone, to tell what the binding costs. Read when she loads.
    static func setUsed(_ on: Bool) { used.withLock { $0 = on } }
    static var isUsed: Bool { used.withLock { $0 } }

    var vertexCount: Int { vertices.count / 4 }
    var triangleCount: Int { triangles.count / 4 }
    var splatCount: Int { records.count / Self.recordWords }

    /// Whether splat `i` rides no triangle and follows its bones alone.
    func isUnbound(_ i: Int) -> Bool { records[Self.recordWords * i] == Self.unbound }

    init(named name: String, splats count: Int, in bundle: Bundle) throws {
        guard let mesh = bundle.url(forResource: name, withExtension: "mesh"),
              let bind = bundle.url(forResource: name, withExtension: "bind")
        else { throw Failure.missing(name) }
        let correctives = try bundle.url(forResource: name, withExtension: "correctives")
            .map { try Data(contentsOf: $0) }
        try self.init(mesh: Data(contentsOf: mesh), bind: Data(contentsOf: bind), correctives: correctives,
                      splats: count)
    }

    init(mesh: Data, bind: Data, correctives: Data? = nil, splats count: Int) throws {
        let mesh = Reader(mesh)
        guard mesh.magic == "MOMESH1" else { throw Failure.malformed("mesh magic") }
        let v = Int(mesh.word(8)), f = Int(mesh.word(12))
        let skinStart = 16 + 12 * v, facesStart = skinStart + 8 * v
        guard mesh.count == facesStart + 12 * f else { throw Failure.malformed("mesh size") }
        var vertices = [Float](repeating: 0, count: 4 * v)
        for i in 0..<v {
            for k in 0..<3 { vertices[4 * i + k] = mesh.float(16 + 12 * i + 4 * k) }
        }
        var triangles = [UInt32](repeating: 0, count: 4 * f)
        for i in 0..<f {
            for k in 0..<3 {
                let corner = mesh.word(facesStart + 12 * i + 4 * k)
                guard corner < v else { throw Failure.malformed("triangle corner") }
                triangles[4 * i + k] = corner
            }
        }

        let bind = Reader(bind)
        guard bind.magic == "MOBIND1" else { throw Failure.malformed("bind magic") }
        let n = Int(bind.word(8))
        guard n == count, bind.count == 12 + 4 * Self.recordWords * n else { throw Failure.malformed("bind size") }
        var records = [UInt32](repeating: 0, count: Self.recordWords * n)
        for i in 0..<records.count { records[i] = bind.word(12 + 4 * i) }
        for i in 0..<n where records[Self.recordWords * i] != Self.unbound && records[Self.recordWords * i] >= f {
            throw Failure.malformed("splat triangle")
        }

        self.vertices = vertices
        vertexSkin = [UInt8](mesh.data[skinStart..<facesStart])
        self.triangles = triangles
        rest = Self.restFrames(vertices, triangles)
        self.records = records
        self.correctives = try correctives.map { try SplatCorrectives($0, vertices: v) }
    }

    /// Each rest triangle's E⁻¹, frame and size, as night/fur/bindfile.py makes them.
    private static func restFrames(_ vertices: [Float], _ triangles: [UInt32]) -> [Float] {
        let f = triangles.count / 4
        var rest = [Float](repeating: 0, count: restFloats * f)
        func corner(_ i: Int, _ k: Int) -> SIMD3<Float> {
            let at = 4 * Int(triangles[4 * i + k])
            return SIMD3(vertices[at], vertices[at + 1], vertices[at + 2])
        }
        for i in 0..<f {
            let e1 = corner(i, 1) - corner(i, 0), e2 = corner(i, 2) - corner(i, 0)
            let cross = simd_cross(e1, e2)
            let doubleArea = max(simd_length(cross), 1e-12)
            let n = cross / doubleArea
            let size = doubleArea.squareRoot()
            let edges = simd_float3x3(columns: (e1, e2, n * size))
            // A collapsed rest triangle has no inverse; its splats then keep their rest shape.
            let inverse = abs(edges.determinant) > 1e-18 ? edges.inverse : matrix_identity_float3x3
            let t = simd_normalize(e1)
            let frame = simd_float3x3(columns: (t, simd_cross(n, t), n))
            let at = restFloats * i
            for c in 0..<3 {
                for r in 0..<3 {
                    rest[at + 3 * c + r] = inverse[c][r]
                    rest[at + 9 + 3 * c + r] = frame[c][r]
                }
            }
            rest[at + 18] = size
        }
        return rest
    }

    /// The splats at `kept` only, in that order, each one's log scale raised by `boost`, as `SplatReduction` thins and
    /// fattens the splats themselves.
    func keeping(_ kept: [Int], logScaleBoost boost: Float) -> SplatBinding {
        keeping(kept, logScaleBoosts: [Float](repeating: boost, count: kept.count))
    }

    /// As above, with a boost of its own for each kept splat, in `kept`'s order.
    func keeping(_ kept: [Int], logScaleBoosts boosts: [Float]) -> SplatBinding {
        var copy = self
        var records = [UInt32]()
        records.reserveCapacity(Self.recordWords * kept.count)
        for (i, boost) in zip(kept, boosts) {
            var record = Array(self.records[Self.recordWords * i..<Self.recordWords * (i + 1)])
            if record[0] != Self.unbound {
                for k in 8..<11 { record[k] = (Float(bitPattern: record[k]) + boost).bitPattern }
            }
            records.append(contentsOf: record)
        }
        copy.records = records
        return copy
    }

    fileprivate struct Reader {
        let data: Data
        var count: Int { data.count }
        init(_ data: Data) { self.data = Data(data) }
        var magic: String {
            guard data.count >= 8 else { return "" }
            return String(decoding: data.prefix(7), as: UTF8.self)
        }
        func word(_ at: Int) -> UInt32 {
            guard at + 4 <= data.count else { return 0 }
            return data.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: at, as: UInt32.self)) }
        }
        func float(_ at: Int) -> Float { Float(bitPattern: word(at)) }
    }
}

/// Pose-space corrective shapes for the mesh (`<name>.correctives`, mochi-base fur/export_newbase.py), little-endian:
///
///     char[8] "MOCORR1\0", uint32 K, float32 sigma (degrees)
///     K × { char[16] bone, char[16] second bone, float32 q1[4], q2[4] (x, y, z, w), uint32 N,
///           N × (uint32 vertex, float32 dx, dy, dz) }
///
/// Shapes driven by the same two bones are one side. Per side each shape's weight is a Gaussian of how far the two
/// bones' rotations (relative to their parents, in world axes at rest, as `BonePose.q`) are from its key pose,
/// d = hypot(angle(q, q1), angle(q', q2)) and phi = exp(-(d / sigma)²), over the sum of the side's phis and the rest
/// pose's, a key carrying no offset: standing and walking get none. The weighted offsets (rest space, metres) are added
/// to the rest vertices before they are skinned.
nonisolated struct SplatCorrectives {
    nonisolated struct Shape {
        let bones: (String, String)
        let keys: (simd_quatf, simd_quatf)
    }

    let sigmaDegrees: Float
    let shapes: [Shape]
    /// Per vertex, each shape's offset: 4 floats (the 4th 0) times the shape count, vertex by vertex.
    let offsets: [Float]

    init(_ data: Data, vertices count: Int) throws {
        let reader = SplatBinding.Reader(data)
        guard reader.magic == "MOCORR1" else { throw SplatBinding.Failure.malformed("correctives magic") }
        let k = Int(reader.word(8))
        sigmaDegrees = reader.float(12)
        guard sigmaDegrees > 0 else { throw SplatBinding.Failure.malformed("correctives sigma") }
        var shapes: [Shape] = []
        var offsets = [Float](repeating: 0, count: 4 * k * count)
        var at = 16
        func name(_ start: Int) -> String {
            guard start + 16 <= data.count else { return "" }
            let bytes = data[data.startIndex + start..<data.startIndex + start + 16].prefix { $0 != 0 }
            return String(decoding: bytes, as: UTF8.self)
        }
        func quat(_ start: Int) -> simd_quatf {
            simd_quatf(vector: SIMD4((0..<4).map { reader.float(start + 4 * $0) }))
        }
        for shape in 0..<k {
            guard at + 68 <= data.count else { throw SplatBinding.Failure.malformed("correctives size") }
            shapes.append(Shape(bones: (name(at), name(at + 16)), keys: (quat(at + 32), quat(at + 48))))
            let n = Int(reader.word(at + 64))
            at += 68
            guard at + 16 * n <= data.count else { throw SplatBinding.Failure.malformed("correctives size") }
            for row in 0..<n {
                let vertex = Int(reader.word(at + 16 * row))
                guard vertex < count else { throw SplatBinding.Failure.malformed("corrective vertex") }
                for axis in 0..<3 {
                    offsets[4 * (k * vertex + shape) + axis] = reader.float(at + 16 * row + 4 + 4 * axis)
                }
            }
            at += 16 * n
        }
        guard at == data.count else { throw SplatBinding.Failure.malformed("correctives size") }
        self.shapes = shapes
        self.offsets = offsets
    }

    /// Each shape's weight with the bones turned by `rotation` (by bone name; a bone it lacks rests).
    func weights(_ rotation: (String) -> simd_quatf?) -> [Float] {
        let rest = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        func degrees(_ a: simd_quatf, _ b: simd_quatf) -> Float {
            2 * acos(min(1, abs(simd_dot(a.vector, b.vector)))) * 180 / .pi
        }
        func phi(_ q: (simd_quatf, simd_quatf), _ key: (simd_quatf, simd_quatf)) -> Float {
            let d = hypot(degrees(q.0, key.0), degrees(q.1, key.1)) / sigmaDegrees
            return exp(-d * d)
        }
        var weights = [Float](repeating: 0, count: shapes.count)
        var sides: [String: [Int]] = [:]
        for (k, shape) in shapes.enumerated() { sides["\(shape.bones.0)/\(shape.bones.1)", default: []].append(k) }
        for members in sides.values {
            let bones = shapes[members[0]].bones
            let q = (rotation(bones.0) ?? rest, rotation(bones.1) ?? rest)
            let phis = members.map { phi(q, shapes[$0].keys) }
            // Far from every key, rest included, every phi underflows; the shapes then weigh nothing.
            let total = max(phis.reduce(phi(q, (rest, rest)), +), 1e-9)
            for (k, value) in zip(members, phis) { weights[k] = value / total }
        }
        return weights
    }
}
