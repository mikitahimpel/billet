// swift-tools-version: 6.2
import PackageDescription

// Sources/kitchen-props/App holds links to the app's own kitchen builders (apps/ios/Nooki/Room/Kitchen and
// MeshBatch), so the contact sheets show exactly the geometry the app draws.
let package = Package(
  name: "KitchenProps",
  platforms: [.macOS(.v15)],
  dependencies: [.package(path: "../../packages/ios/features")],
  targets: [
    .executableTarget(
      name: "kitchen-props",
      dependencies: [.product(name: "KitchenInterface", package: "features")],
      swiftSettings: [.swiftLanguageMode(.v6), .defaultIsolation(MainActor.self)]
    )
  ]
)
