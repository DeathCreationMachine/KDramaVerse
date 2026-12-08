// swift-tools-version:6.0
// Linux-only harness: type-checks and unit-tests the Foundation/Supabase core of the app (Dramaverse/Core)
// without a Mac. The iOS app itself is built by XcodeGen + xcodebuild on GitHub Actions.
import PackageDescription

let package = Package(
    name: "DramaverseCore",
    platforms: [.iOS(.v18), .macOS(.v14)],
    products: [.library(name: "DramaverseCore", targets: ["DramaverseCore"])],
    dependencies: [.package(url: "https://github.com/supabase/supabase-swift", from: "2.55.0")],
    targets: [
        .target(name: "DramaverseCore", dependencies: [.product(name: "Supabase", package: "supabase-swift")], path: "Dramaverse/Core"),
        .testTarget(name: "DramaverseCoreTests", dependencies: ["DramaverseCore"], path: "Tests/UnitTests"),
    ],
    swiftLanguageModes: [.v6]
)
