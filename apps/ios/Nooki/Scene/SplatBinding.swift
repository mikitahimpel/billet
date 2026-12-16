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

    private static let used = Mutex(true)

    /// Labs → Performance draws her splats by their bones alone, to tell what the binding costs. Read when she loads.
    static func setUsed(_ on: Bool) { used.withLock { $0 = on } }
    static var isUsed: Bool { used.withLock { $0 } }

    var vertexCount: Int { vertices.count / 4 }
    var triangleCount: Int { triangles.count / 4 }
    var splatCount: Int { records.count / Self.recordWords }

    init(named name: String, splats count: Int, in bundle: Bundle) throws {
        guard let mesh = bundle.url(forResource: name, withExtension: "mesh"),
              let bind = bundle.url(forResource: name, withExtension: "bind")
        else { throw Failure.missing(name) }
        try self.init(mesh: Data(contentsOf: mesh), bind: Data(contentsOf: bind), splats: count)
    }

    init(mesh: Data, bind: Data, splats count: Int) throws {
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
        var copy = self
        var records = [UInt32]()
        records.reserveCapacity(Self.recordWords * kept.count)
        for i in kept {
            var record = Array(self.records[Self.recordWords * i..<Self.recordWords * (i + 1)])
            if record[0] != Self.unbound {
                for k in 8..<11 { record[k] = (Float(bitPattern: record[k]) + boost).bitPattern }
            }
            records.append(contentsOf: record)
        }
        copy.records = records
        return copy
    }

    private struct Reader {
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
