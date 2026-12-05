// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "MacTabs",
  defaultLocalization: "en",
  platforms: [.macOS(.v26)],
  products: [
    .library(name: "MacTabs", targets: ["MacTabs"]),
    .executable(name: "MacTabsDemo", targets: ["MacTabsDemo"])
  ],
  targets: [
    .target(name: "MacTabs", resources: [.process("Resources")]),
    .executableTarget(name: "MacTabsDemo", dependencies: ["MacTabs"], resources: [.process("Resources")]),
    .testTarget(name: "MacTabsTests", dependencies: ["MacTabs"])
  ]
)
