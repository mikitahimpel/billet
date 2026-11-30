import Foundation
import simd

/// Three corners of a face, room metres.
typealias Facet = (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)

/// A piece's mesh turned into a grid of how deep each cell lies inside it, so a point of the cat is looked up
/// instead of tested against every triangle.
///
/// Inside is voted from rays along all three axes, each mesh part (faces joined by shared corners) on its own:
/// a part is a closed shell, so a ray is inside it between alternate crossings, and parts that overlap (a leg
/// into a seat) still add up. Two votes of three make a cell inside, which rides over a small hole or a ray that
/// grazes an edge. Depth is the distance from a cell to the nearest cell outside.
final class SolidField {
  /// Grid spacing, metres: depth is good to about half of it.
  static let step: Float = 0.003

  let lo: SIMD3<Float>
  let counts: SIMD3<Int>
  private let depth: [Float]
  /// Parts that are no closed shell (a plane, a ribbon), whose inside the rays cannot tell.
  let openParts: Int

  init(_ facets: [Facet]) {
    let step = Self.step
    var low = SIMD3<Float>(repeating: .infinity)
    var high = SIMD3<Float>(repeating: -.infinity)
    for facet in facets {
      for corner in [facet.0, facet.1, facet.2] {
        low = simd_min(low, corner)
        high = simd_max(high, corner)
      }
    }
    // Two cells of air all round, so every inside cell has an outside one to measure to.
    let pad = 2 * step
    lo = low - pad
    let span = high + pad - lo
    counts = SIMD3<Int>(Int((span.x / step).rounded(.up)) + 1, Int((span.y / step).rounded(.up)) + 1,
                        Int((span.z / step).rounded(.up)) + 1)
    let parts = Self.parts(facets)
    openParts = parts.filter { !Self.isClosed($0, facets) }.count
    var votes = [UInt8](repeating: 0, count: counts.x * counts.y * counts.z)
    for axis in 0..<3 {
      for part in parts {
        Self.cast(along: axis, part.map { facets[$0] }, lo: lo, counts: counts, step: step, votes: &votes)
      }
    }
    let inside = votes.map { $0.nonzeroBitCount >= 2 }
    depth = Self.distances(inside, counts: counts, step: step)
  }

  /// How deep `point` (in the field's frame) is inside, and how far it is up to where the solid ends above it;
  /// nil outside.
  func probe(_ point: SIMD3<Float>) -> (depth: Float, toTop: Float)? {
    guard let cell = cell(point) else { return nil }
    let d = depth[index(cell)]
    guard d > 0 else { return nil }
    var up = cell
    while up.y < counts.y - 1, depth[index(up)] > 0 { up.y += 1 }
    let top = lo.y + (Float(up.y) - 0.5) * Self.step
    return (d, top - point.y)
  }

  var high: SIMD3<Float> {
    lo + SIMD3<Float>(Float(counts.x - 1), Float(counts.y - 1), Float(counts.z - 1)) * Self.step
  }

  private func cell(_ point: SIMD3<Float>) -> SIMD3<Int>? {
    let at = ((point - lo) / Self.step).rounded(.toNearestOrAwayFromZero)
    let cell = SIMD3<Int>(Int(at.x), Int(at.y), Int(at.z))
    guard cell.x >= 0, cell.y >= 0, cell.z >= 0, cell.x < counts.x, cell.y < counts.y, cell.z < counts.z
    else { return nil }
    return cell
  }

  private func index(_ cell: SIMD3<Int>) -> Int { (cell.z * counts.y + cell.y) * counts.x + cell.x }

  /// Faces grouped into parts by corners they share, a corner being its position to a hundredth of a millimetre.
  private static func parts(_ facets: [Facet]) -> [[Int]] {
    var parent = Array(0..<facets.count)
    func root(_ i: Int) -> Int {
      var i = i
      while parent[i] != i {
        parent[i] = parent[parent[i]]
        i = parent[i]
      }
      return i
    }
    var owner: [SIMD3<Int32>: Int] = [:]
    for (i, facet) in facets.enumerated() {
      for corner in [facet.0, facet.1, facet.2] {
        let key = Self.key(corner)
        if let other = owner[key] {
          parent[root(i)] = root(other)
        } else {
          owner[key] = i
        }
      }
    }
    var groups: [Int: [Int]] = [:]
    for i in facets.indices { groups[root(i), default: []].append(i) }
    return Array(groups.values)
  }

  private static func key(_ p: SIMD3<Float>) -> SIMD3<Int32> {
    SIMD3<Int32>(Int32((p.x * 1e5).rounded()), Int32((p.y * 1e5).rounded()), Int32((p.z * 1e5).rounded()))
  }

  /// Every edge of a closed shell borders two faces.
  private static func isClosed(_ part: [Int], _ facets: [Facet]) -> Bool {
    var edges: [SIMD2<Int64>: Int] = [:]
    var ids: [SIMD3<Int32>: Int64] = [:]
    func id(_ p: SIMD3<Float>) -> Int64 {
      let k = key(p)
      if let found = ids[k] { return found }
      let next = Int64(ids.count)
      ids[k] = next
      return next
    }
    for i in part {
      let corners = [id(facets[i].0), id(facets[i].1), id(facets[i].2)]
      for (a, b) in [(corners[0], corners[1]), (corners[1], corners[2]), (corners[2], corners[0])] {
        edges[SIMD2(min(a, b), max(a, b)), default: 0] += 1
      }
    }
    let open = edges.values.filter { $0 != 2 }.count
    // A shell with a few seams that do not meet corner to corner still bounds its inside for nearly every ray.
    return Double(open) <= 0.02 * Double(edges.count)
  }

  /// Rays along `axis` through every column of cells: a cell between an odd and an even crossing of the part
  /// gets this axis's vote.
  private static func cast(
    along axis: Int, _ facets: [Facet], lo: SIMD3<Float>, counts: SIMD3<Int>, step: Float, votes: inout [UInt8]
  ) {
    let (u, v) = axis == 0 ? (1, 2) : axis == 1 ? (0, 2) : (0, 1)
    // A ray a hair off the grid's lines, so it never runs exactly along an edge shared by two faces.
    let jitter: SIMD2<Float> = [0.000_137, 0.000_291]
    let bucket = 4
    let bucketsU = counts[u] / bucket + 1
    let bucketsV = counts[v] / bucket + 1
    var buckets = [[Int]](repeating: [], count: bucketsU * bucketsV)
    for (i, f) in facets.enumerated() {
      let lowU = min(f.0[u], f.1[u], f.2[u]), highU = max(f.0[u], f.1[u], f.2[u])
      let lowV = min(f.0[v], f.1[v], f.2[v]), highV = max(f.0[v], f.1[v], f.2[v])
      let u0 = max(0, Int((lowU - lo[u]) / step) / bucket), u1 = min(bucketsU - 1, Int((highU - lo[u]) / step) / bucket)
      let v0 = max(0, Int((lowV - lo[v]) / step) / bucket), v1 = min(bucketsV - 1, Int((highV - lo[v]) / step) / bucket)
      guard u0 <= u1, v0 <= v1 else { continue }
      for bu in u0...u1 {
        for bv in v0...v1 { buckets[bv * bucketsU + bu].append(i) }
      }
    }
    let bit = UInt8(1 << axis)
    var hits: [Float] = []
    for iv in 0..<counts[v] {
      for iu in 0..<counts[u] {
        let pu = lo[u] + Float(iu) * step + jitter.x
        let pv = lo[v] + Float(iv) * step + jitter.y
        hits.removeAll(keepingCapacity: true)
        for i in buckets[(iv / bucket) * bucketsU + iu / bucket] {
          let f = facets[i]
          if let t = crossing(f, u: u, v: v, axis: axis, at: SIMD2(pu, pv)) { hits.append(t) }
        }
        guard hits.count >= 2 else { continue }
        hits.sort()
        var k = 0
        while k + 1 < hits.count {
          let first = Int(((hits[k] - lo[axis]) / step).rounded(.up))
          let last = Int(((hits[k + 1] - lo[axis]) / step).rounded(.down))
          if first <= last {
            for w in max(first, 0)...min(last, counts[axis] - 1) {
              var cell = SIMD3<Int>(0, 0, 0)
              cell[axis] = w
              cell[u] = iu
              cell[v] = iv
              votes[(cell.z * counts.y + cell.y) * counts.x + cell.x] |= bit
            }
          }
          k += 2
        }
      }
    }
  }

  /// Where the line through `at` (in the u, v plane) along `axis` crosses the face, if it does.
  private static func crossing(_ f: Facet, u: Int, v: Int, axis: Int, at p: SIMD2<Float>) -> Float? {
    let a = SIMD2(f.0[u], f.0[v]), b = SIMD2(f.1[u], f.1[v]), c = SIMD2(f.2[u], f.2[v])
    func edge(_ x: SIMD2<Float>, _ y: SIMD2<Float>) -> Float { (y.x - x.x) * (p.y - x.y) - (y.y - x.y) * (p.x - x.x) }
    let area = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
    guard abs(area) > 1e-12 else { return nil }
    let wa = edge(b, c) / area, wb = edge(c, a) / area, wc = edge(a, b) / area
    guard wa >= 0, wb >= 0, wc >= 0 else { return nil }
    return wa * f.0[axis] + wb * f.1[axis] + wc * f.2[axis]
  }

  /// Each inside cell's distance to the nearest outside cell, metres (Felzenszwalb and Huttenlocher's exact
  /// squared distance transform, one axis at a time); 0 outside.
  private static func distances(_ inside: [Bool], counts: SIMD3<Int>, step: Float) -> [Float] {
    let far: Float = 1e10
    var grid = inside.map { $0 ? far : 0 }
    func line(_ length: Int, _ get: (Int) -> Float, _ set: (Int, Float) -> Void) {
      var f = [Float](repeating: 0, count: length)
      for i in 0..<length { f[i] = get(i) }
      var v = [Int](repeating: 0, count: length)
      var z = [Float](repeating: 0, count: length + 1)
      var k = 0
      z[0] = -.infinity
      z[1] = .infinity
      for q in 1..<length {
        func meet(_ p: Int) -> Float { ((f[q] + Float(q * q)) - (f[p] + Float(p * p))) / Float(2 * q - 2 * p) }
        // z[0] is minus infinity, so k never drops below 0.
        var s = meet(v[k])
        while s <= z[k] {
          k -= 1
          s = meet(v[k])
        }
        k += 1
        v[k] = q
        z[k] = s
        z[k + 1] = .infinity
      }
      k = 0
      for q in 0..<length {
        while z[k + 1] < Float(q) { k += 1 }
        let d = Float(q - v[k])
        set(q, d * d + f[v[k]])
      }
    }
    let (nx, ny, nz) = (counts.x, counts.y, counts.z)
    func at(_ x: Int, _ y: Int, _ z: Int) -> Int { (z * ny + y) * nx + x }
    for z in 0..<nz {
      for y in 0..<ny { line(nx, { grid[at($0, y, z)] }, { grid[at($0, y, z)] = $1 }) }
    }
    for z in 0..<nz {
      for x in 0..<nx { line(ny, { grid[at(x, $0, z)] }, { grid[at(x, $0, z)] = $1 }) }
    }
    for y in 0..<ny {
      for x in 0..<nx { line(nz, { grid[at(x, y, $0)] }, { grid[at(x, y, $0)] = $1 }) }
    }
    // A cell's centre is half a cell inside its face: the surface lies half a step nearer than the cell beyond.
    return grid.map { $0 > 0 ? max(0, ($0.squareRoot() - 0.5) * step) : 0 }
  }
}
