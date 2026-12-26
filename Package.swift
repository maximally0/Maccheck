// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacCheck",
    platforms: [.macOS(.v13)],
    products: [.library(name: "MacCheckCore", targets: ["MacCheckCore"])],
    targets: [
        .target(name: "ProbeSMART", linkerSettings: [.linkedFramework("IOKit", .when(platforms: [.macOS]))]),
        .target(name: "MacCheckCore", dependencies: ["ProbeSMART"]),
        .testTarget(name: "MacCheckCoreTests", dependencies: ["MacCheckCore"])
    ]
)

#if os(macOS)
package.products.append(.executable(name: "MacCheck", targets: ["MacCheck"]))
package.targets.append(.executableTarget(name: "MacCheck", dependencies: ["MacCheckCore"]))
#endif
