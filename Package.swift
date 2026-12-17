// swift-tools-version:6.0
// Linux-only harness: type-checks and unit-tests the Foundation/Supabase core of the app (KDramaVerse/Core)
// without a Mac. The iOS app itself is built by XcodeGen + xcodebuild on GitHub Actions.
import PackageDescription

let package = Package(
    name: "KDramaVerseCore",
    platforms: [.iOS(.v18), .macOS(.v14)],
    products: [.library(name: "KDramaVerseCore", targets: ["KDramaVerseCore"])],
    dependencies: [.package(url: "https://github.com/supabase/supabase-swift", from: "2.55.0")],
    targets: [
        .target(name: "KDramaVerseCore", dependencies: [.product(name: "Supabase", package: "supabase-swift")], path: "KDramaVerse/Core"),
        .testTarget(name: "KDramaVerseCoreTests", dependencies: ["KDramaVerseCore"], path: "Tests/UnitTests"),
    ],
    swiftLanguageModes: [.v6]
)
