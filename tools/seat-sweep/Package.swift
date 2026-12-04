// swift-tools-version: 6.0
import PackageDescription

// Writes the cat's body points through the jumps the Living room plans, for check_sweep.py. Builds on Linux.
let package = Package(
  name: "SeatSweep",
  dependencies: [.package(path: "../../packages/ios/features")],
  targets: [
    .executableTarget(
      name: "seat-sweep", dependencies: [.product(name: "DecorInterface", package: "features")])
  ]
)
