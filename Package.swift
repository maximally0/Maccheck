// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacCheck",
    platforms: [.macOS(.v13)],
    products: [.library(name: "MacCheckCore", targets: ["MacCheckCore"])],
    targets: [
        .target(name: "ProbeSMART", linkerSettings: [.linkedFramework("IOKit", .when(platforms: [.macOS]))]),
        .systemLibrary(name: "CZLib", path: "Vendor/ZIPFoundation/Sources/CZLib"),
        .target(
            name: "ZIPFoundation",
            dependencies: [.target(name: "CZLib", condition: .when(platforms: [.linux]))],
            path: "Vendor/ZIPFoundation/Sources/ZIPFoundation",
            exclude: ["Resources"],
            cSettings: [.define("_GNU_SOURCE", to: "1", .when(platforms: [.linux]))],
            linkerSettings: [.linkedLibrary("z", .when(platforms: [.linux]))]
        ),
        .target(name: "MacCheckCore", dependencies: ["ProbeSMART", "ZIPFoundation"]),
        .testTarget(name: "MacCheckCoreTests", dependencies: ["MacCheckCore", "ZIPFoundation"])
    ]
)

#if os(macOS)
package.products.append(.executable(name: "MacCheck", targets: ["MacCheck"]))
package.targets.append(.executableTarget(name: "MacCheck", dependencies: ["MacCheckCore"]))
#endif
