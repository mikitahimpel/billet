import Foundation
import simd

/// Static clay geometry merged per material: a whole set of cabinets, tiles and fruit becomes a handful of meshes, so
/// RealityKit draws a handful of things where a model per box would draw hundreds. Nothing here moves after `commit`.
struct MeshBatch {
    private struct Key: Hashable {
        let hex: UInt32
        let roughness: Float
    }

    private struct Bucket {
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []

        mutating func add(_ corners: [SIMD3<Float>], _ normal: SIMD3<Float>) {
            let base = UInt32(positions.count)
            positions += corners
            normals += Array(repeating: normal, count: corners.count)
            indices += [base, base + 1, base + 2, base, base + 2, base + 3]
        }
    }

    private var buckets: [Key: Bucket] = [:]

    mutating func box(_ size: SIMD3<Float>, at center: SIMD3<Float>, rotation: simd_quatf = .identity,
                      _ hex: UInt32, roughness: Float = 0.82) {
        let h = size / 2
        let faces: [(normal: SIMD3<Float>, u: SIMD3<Float>, v: SIMD3<Float>)] = [
            ([0, 0, 1], [1, 0, 0], [0, 1, 0]), ([0, 0, -1], [-1, 0, 0], [0, 1, 0]),
            ([1, 0, 0], [0, 0, -1], [0, 1, 0]), ([-1, 0, 0], [0, 0, 1], [0, 1, 0]),
            ([0, 1, 0], [1, 0, 0], [0, 0, -1]), ([0, -1, 0], [1, 0, 0], [0, 0, 1]),
        ]
        var bucket = buckets[Key(hex: hex, roughness: roughness)] ?? Bucket()
        for face in faces {
            let n = face.normal * h
            let u = face.u * h, v = face.v * h
            let corners = [n - u - v, n + u - v, n + u + v, n - u + v].map { center + rotation.act($0) }
            bucket.add(corners, rotation.act(face.normal))
        }
        buckets[Key(hex: hex, roughness: roughness)] = bucket
    }

    /// A cylinder standing along local y, turned by `rotation` about its center.
    mutating func cylinder(height: Float, radius: Float, at center: SIMD3<Float>, rotation: simd_quatf = .identity,
                           _ hex: UInt32, roughness: Float = 0.82, sides: Int = 14) {
        var bucket = buckets[Key(hex: hex, roughness: roughness)] ?? Bucket()
        let half = height / 2
        for i in 0..<sides {
            let a0 = Float(i) / Float(sides) * 2 * .pi, a1 = Float(i + 1) / Float(sides) * 2 * .pi
            let p0 = SIMD3<Float>(cos(a0), 0, sin(a0)), p1 = SIMD3<Float>(cos(a1), 0, sin(a1))
            func place(_ p: SIMD3<Float>, _ y: Float) -> SIMD3<Float> { center + rotation.act(p * radius + [0, y, 0]) }
            let base = UInt32(bucket.positions.count)
            bucket.positions += [place(p0, -half), place(p1, -half), place(p1, half), place(p0, half)]
            bucket.normals += [rotation.act(p0), rotation.act(p1), rotation.act(p1), rotation.act(p0)]
            bucket.indices += [base, base + 2, base + 1, base, base + 3, base + 2]
            for (y, up) in [(half, Float(1)), (-half, Float(-1))] {
                let cap = UInt32(bucket.positions.count)
                bucket.positions += [place(.zero, y), place(p0, y), place(p1, y)]
                bucket.normals += Array(repeating: rotation.act([0, up, 0]), count: 3)
                bucket.indices += up > 0 ? [cap, cap + 2, cap + 1] : [cap, cap + 1, cap + 2]
            }
        }
        buckets[Key(hex: hex, roughness: roughness)] = bucket
    }

    mutating func sphere(radius: Float, at center: SIMD3<Float>, scale: SIMD3<Float> = .one,
                         rotation: simd_quatf = .identity, _ hex: UInt32, roughness: Float = 0.82) {
        var bucket = buckets[Key(hex: hex, roughness: roughness)] ?? Bucket()
        let rings = 7, sides = 12
        func point(_ r: Int, _ s: Int) -> (SIMD3<Float>, SIMD3<Float>) {
            let phi = Float(r) / Float(rings) * .pi, theta = Float(s) / Float(sides) * 2 * .pi
            let n = SIMD3<Float>(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
            return (center + rotation.act(n * radius * scale), rotation.act(simd_normalize(n / scale)))
        }
        for r in 0..<rings {
            for s in 0..<sides {
                let q = [point(r, s), point(r + 1, s), point(r + 1, s + 1), point(r, s + 1)]
                let base = UInt32(bucket.positions.count)
                bucket.positions += q.map { $0.0 }
                bucket.normals += q.map { $0.1 }
                bucket.indices += [base, base + 2, base + 1, base, base + 3, base + 2]
            }
        }
        buckets[Key(hex: hex, roughness: roughness)] = bucket
    }

    /// A surface turned about local y: `profile` is (radius, height) pairs in order, `scale` stretches it (an oval
    /// plate, a loaf), turned by `rotation` about `center`. The side facing out is the left of the profile's way
    /// round, so a profile that goes up the outside and back down the inside makes a bowl with both walls seen.
    mutating func lathe(_ profile: [SIMD2<Float>], at center: SIMD3<Float>, rotation: simd_quatf = .identity,
                        scale: SIMD3<Float> = .one, _ hex: UInt32, roughness: Float = 0.82, sides: Int = 18) {
        guard profile.count > 1 else { return }
        var bucket = buckets[Key(hex: hex, roughness: roughness)] ?? Bucket()
        let base = UInt32(bucket.positions.count)
        let rings = profile.count
        for (r, point) in profile.enumerated() {
            let before = profile[max(r - 1, 0)]
            let after = profile[min(r + 1, rings - 1)]
            // The profile's normal at this ring: its tangent turned a quarter outward.
            let tangent = after - before
            let flat = SIMD2<Float>(tangent.y, -tangent.x)
            let outward = simd_length(flat) > 1e-6 ? simd_normalize(flat) : SIMD2<Float>(0, 1)
            for s in 0...sides {
                let a = Float(s) / Float(sides) * 2 * .pi
                let around = SIMD3<Float>(cos(a), 0, sin(a))
                let local = SIMD3<Float>(around.x * point.x, point.y, around.z * point.x) * scale
                let normal = SIMD3<Float>(around.x * outward.x, outward.y, around.z * outward.x) / scale
                bucket.positions.append(center + rotation.act(local))
                bucket.normals.append(rotation.act(simd_normalize(normal)))
            }
        }
        let stride = UInt32(sides + 1)
        for r in 0..<UInt32(rings - 1) {
            for s in 0..<UInt32(sides) {
                let a = base + r * stride + s
                let b = a + stride
                bucket.indices += [a, b, a + 1, a + 1, b, b + 1]
            }
        }
        buckets[Key(hex: hex, roughness: roughness)] = bucket
    }

    /// A ring lying in local xz: `radius` to the tube's middle, `tube` its thickness.
    mutating func torus(radius: Float, tube: Float, at center: SIMD3<Float>, rotation: simd_quatf = .identity,
                        scale: SIMD3<Float> = .one, _ hex: UInt32, roughness: Float = 0.82, sides: Int = 18,
                        segments: Int = 8) {
        var bucket = buckets[Key(hex: hex, roughness: roughness)] ?? Bucket()
        let base = UInt32(bucket.positions.count)
        for i in 0...sides {
            let a = Float(i) / Float(sides) * 2 * .pi
            let around = SIMD3<Float>(cos(a), 0, sin(a))
            for j in 0...segments {
                let b = Float(j) / Float(segments) * 2 * .pi
                let normal = around * cos(b) + SIMD3<Float>(0, sin(b), 0)
                bucket.positions.append(center + rotation.act((around * radius + normal * tube) * scale))
                bucket.normals.append(rotation.act(simd_normalize(normal / scale)))
            }
        }
        let stride = UInt32(segments + 1)
        for i in 0..<UInt32(sides) {
            for j in 0..<UInt32(segments) {
                let a = base + i * stride + j
                let b = a + stride
                bucket.indices += [a, a + 1, b, a + 1, b + 1, b]
            }
        }
        buckets[Key(hex: hex, roughness: roughness)] = bucket
    }

    /// Each material's merged mesh: its colour, roughness and triangles.
    func forEachMesh(_ body: (_ hex: UInt32, _ roughness: Float, _ positions: [SIMD3<Float>],
                              _ normals: [SIMD3<Float>], _ indices: [UInt32]) -> Void) {
        for (key, bucket) in buckets where !bucket.indices.isEmpty {
            body(key.hex, key.roughness, bucket.positions, bucket.normals, bucket.indices)
        }
    }

    var triangleCount: Int { buckets.values.reduce(0) { $0 + $1.indices.count / 3 } }
}
