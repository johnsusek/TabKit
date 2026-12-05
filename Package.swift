// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "TabKit",
  defaultLocalization: "en",
  platforms: [.macOS(.v26)],
  products: [
    .library(name: "TabKit", targets: ["TabKit"]),
    .executable(name: "TabKitDemo", targets: ["TabKitDemo"])
  ],
  targets: [
    .target(name: "TabKit", resources: [.process("Resources")]),
    .executableTarget(name: "TabKitDemo", dependencies: ["TabKit"], resources: [.process("Resources")]),
    .testTarget(name: "TabKitTests", dependencies: ["TabKit"])
  ]
)
