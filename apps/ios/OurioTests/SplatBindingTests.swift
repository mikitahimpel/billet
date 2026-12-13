import Foundation
import simd
import Testing
@testable import Billet

struct SplatBindingTests {
    /// One triangle at the rest corners `corners`, every vertex on bone 0.
    private static func mesh(_ corners: [SIMD3<Float>] = [[0, 0, 0], [0.02, 0, 0], [0, 0.03, 0]],
                             triangle: [UInt32] = [0, 1, 2], magic: String = "MOMESH1") -> Data {
        var data = Data(magic.utf8) + Data([0])
        data.append(words([UInt32(corners.count), 1]))
        for corner in corners { data.append(words([corner.x, corner.y, corner.z].map(\.bitPattern))) }
        for _ in corners { data.append(contentsOf: [0, 0, 0, 0, 255, 0, 0, 0]) }
        data.append(words(triangle))
        return data
    }

    /// Splats on triangle 0 at (u, v) with a log scale of -5 on each axis, or on none for `nil`.
    private static func bind(_ splats: [(u: Float, v: Float)?], magic: String = "MOBIND1") -> Data {
        var data = Data(magic.utf8) + Data([0])
        data.append(words([UInt32(splats.count)]))
        for splat in splats {
            guard let splat else {
                data.append(words([SplatBinding.unbound] + Array(repeating: 0, count: 11)))
                continue
            }
            let floats: [Float] = [splat.u, splat.v, 0.5, 1, 0, 0, 0, -5, -5, -5, 0]
            data.append(words([0] + floats.map(\.bitPattern)))
        }
        return data
    }

    private static func words(_ values: [UInt32]) -> Data {
        values.reduce(into: Data()) { data, value in withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
    }

    @Test func aBindingReadsItsMeshAndFramesEachRestTriangle() throws {
        let binding = try SplatBinding(mesh: Self.mesh(), bind: Self.bind([(0.2, 0.3), nil]), splats: 2)
        #expect(binding.vertexCount == 3 && binding.triangleCount == 1 && binding.splatCount == 2)
        #expect(Array(binding.vertexSkin.prefix(8)) == [0, 0, 0, 0, 255, 0, 0, 0])
        let r = binding.rest
        let inverse = simd_float3x3(columns: (SIMD3(r[0], r[1], r[2]), SIMD3(r[3], r[4], r[5]), SIMD3(r[6], r[7], r[8])))
        let size = (Float(0.02) * 0.03).squareRoot()
        let edges = simd_float3x3(columns: ([0.02, 0, 0], [0, 0.03, 0], [0, 0, size]))
        let identity = inverse * edges
        for c in 0..<3 {
            for row in 0..<3 { #expect(abs(identity[c][row] - (c == row ? 1 : 0)) < 1e-4) }
        }
        // The frame: first edge, normal × edge, normal (+z for these corners).
        #expect(simd_distance(SIMD3(r[9], r[10], r[11]), [1, 0, 0]) < 1e-6)
        #expect(simd_distance(SIMD3(r[12], r[13], r[14]), [0, 1, 0]) < 1e-6)
        #expect(simd_distance(SIMD3(r[15], r[16], r[17]), [0, 0, 1]) < 1e-6)
        #expect(abs(r[18] - size) < 1e-6)
    }

    @Test func aBindingThatDoesNotFitIsRefused() {
        #expect(throws: SplatBinding.Failure.malformed("mesh magic")) {
            try SplatBinding(mesh: Self.mesh(magic: "NOTMESH"), bind: Self.bind([(0, 0)]), splats: 1)
        }
        #expect(throws: SplatBinding.Failure.malformed("bind size")) {
            try SplatBinding(mesh: Self.mesh(), bind: Self.bind([(0, 0)]), splats: 2)
        }
        #expect(throws: SplatBinding.Failure.malformed("triangle corner")) {
            try SplatBinding(mesh: Self.mesh(triangle: [0, 1, 7]), bind: Self.bind([(0, 0)]), splats: 1)
        }
        #expect(throws: SplatBinding.Failure.malformed("mesh size")) {
            try SplatBinding(mesh: Self.mesh().dropLast(), bind: Self.bind([(0, 0)]), splats: 1)
        }
    }

    @Test func keepingSomeSplatsKeepsTheirRecordsAndFattensOnlyTheBoundOnes() throws {
        let binding = try SplatBinding(mesh: Self.mesh(), bind: Self.bind([(0.1, 0.1), nil, (0.4, 0.2)]), splats: 3)
        let kept = binding.keeping([2, 1], logScaleBoost: 0.25)
        #expect(kept.splatCount == 2)
        let words = SplatBinding.recordWords
        let first = binding.keeping([0, 1, 2], logScaleBoost: 0)
        #expect(Float(bitPattern: kept.records[1]) == 0.4)
        #expect(Float(bitPattern: kept.records[8]) == -4.75)
        #expect(kept.records[words] == SplatBinding.unbound)
        #expect(kept.records[words + 8] == 0)
        #expect(first.records == binding.records)
    }

    @Test func theShippedOneBodyIsBoundToItsMesh() throws {
        let files = try CatRig.Files(named: "MochiOne", drawn: true, in: .main)
        let binding = try #require(files.binding)
        #expect(binding.splatCount == files.splat?.count)
        #expect(binding.triangleCount > 0)
    }
}
