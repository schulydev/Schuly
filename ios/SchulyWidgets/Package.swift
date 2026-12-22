// swift-tools-version:5.9
import PackageDescription

// Test harness for the plain Foundation files in Core/. The widget extension compiles the same files directly.
let package = Package(
    name: "SchulyWidgetsCore",
    products: [.library(name: "SchulyCore", targets: ["SchulyCore"])],
    targets: [
        .target(name: "SchulyCore", path: "Core"),
        .testTarget(name: "SchulyWidgetsCoreTests", dependencies: ["SchulyCore"], path: "Tests/SchulyWidgetsCoreTests"),
    ]
)
