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
  dependencies: [
    .package(url: "https://github.com/swiftlang/swift-docc-plugin.git", from: "1.5.0")
  ],
  targets: [
    .target(name: "TabKit", resources: [.process("Resources")], swiftSettings: [.defaultIsolation(MainActor.self)]),
    .executableTarget(name: "TabKitDemo", dependencies: ["TabKit"], resources: [.process("Resources")], swiftSettings: [.defaultIsolation(MainActor.self)]),
    .testTarget(name: "TabKitTests", dependencies: ["TabKit"], swiftSettings: [.defaultIsolation(MainActor.self)])
  ],
  swiftLanguageModes: [.v6]
)
