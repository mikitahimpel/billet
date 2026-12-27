import simd

// The app takes these from its Scene/Kit.swift, which needs RealityKit.
extension simd_quatf {
  static let identity = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
  static func x(_ a: Float) -> simd_quatf { simd_quatf(angle: a, axis: [1, 0, 0]) }
  static func y(_ a: Float) -> simd_quatf { simd_quatf(angle: a, axis: [0, 1, 0]) }
  static func z(_ a: Float) -> simd_quatf { simd_quatf(angle: a, axis: [0, 0, 1]) }
}
