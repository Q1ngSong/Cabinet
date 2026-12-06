// swift-tools-version: 6.2
import PackageDescription
import Foundation

let excluded = try FileManager.default.contentsOfDirectory(atPath: Context.packageDirectory)
    .filter { !["Sources", "Localization", "Package.swift"].contains($0) }
var targets: [Target] = [
    .executableTarget(name: "Cabinet", dependencies: [.product(name: "Sparkle", package: "Sparkle")],
                      path: ".", exclude: excluded,
                      resources: [.copy("Localization"), .copy("Sources/Resources/Help"), .copy("Sources/Resources/MenuBarIcons")],
                      linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])])
]
if FileManager.default.fileExists(atPath: Context.packageDirectory + "/Tests/CabinetTests") {
    targets.append(.testTarget(name: "CabinetTests", dependencies: ["Cabinet", .product(name: "Sparkle", package: "Sparkle")]))
}

let package = Package(
    name: "Cabinet",
    defaultLocalization: "en",
    platforms: [.macOS("27.0")],
    products: [.executable(name: "Cabinet", targets: ["Cabinet"])],
    dependencies: [.package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.0")],
    targets: targets,
    swiftLanguageModes: [.v5]
)
