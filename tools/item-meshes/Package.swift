// swift-tools-version: 6.2
import PackageDescription

// Sources/BedroomPieces/App and Sources/item-meshes/ItemMeshes.swift are links: the Bedroom's own furniture is the
// app's own builder code (apps/ios/Nooki/Scene), and the meshes are read by the file cat-motion compiles.
let isolated: [SwiftSetting] = [
  .swiftLanguageMode(.v6),
  .defaultIsolation(MainActor.self),
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
  .enableUpcomingFeature("InferIsolatedConformances"),
]

let package = Package(
  name: "ItemMeshes",
  platforms: [.macOS(.v15)],
  products: [.library(name: "BedroomPieces", targets: ["BedroomPieces"])],
  dependencies: [.package(path: "../../packages/ios/features")],
  targets: [
    .target(name: "UIKit", swiftSettings: [.swiftLanguageMode(.v6)]),
    .target(
      name: "BedroomPieces",
      dependencies: ["UIKit", .product(name: "DecorInterface", package: "features")],
      swiftSettings: isolated
    ),
    .executableTarget(
      name: "item-meshes",
      dependencies: ["BedroomPieces", .product(name: "DecorInterface", package: "features")],
      swiftSettings: isolated
    ),
  ]
)
