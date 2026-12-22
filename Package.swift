// swift-tools-version:5.9
import PackageDescription

var targets: [Target] = [
    // Everything that isn't UI. Foundation only, so it also builds and tests on Linux.
    .target(name: "DaybreakCore"),
    .testTarget(name: "DaybreakCoreTests", dependencies: ["DaybreakCore"]),
]
#if os(macOS)
targets.append(.executableTarget(name: "Daybreak", dependencies: ["DaybreakCore"]))
#endif

let package = Package(name: "Daybreak", platforms: [.macOS(.v13)], targets: targets)
