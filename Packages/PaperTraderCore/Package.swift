// swift-tools-version: 6.0
// Swift 6 tools => every target compiles in the Swift 6 language mode (strict concurrency).

import PackageDescription

let package = Package(
    name: "PaperTraderCore",
    // macOS is listed only so `swift test` runs on a Mac without a simulator.
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        // One product for the app to link; it still imports each layer separately.
        .library(name: "PaperTraderCore", targets: ["Domain", "DataLayer", "UseCases"]),
    ],
    targets: [
        // Pure business rules: models, money math, trading engine. Depends on nothing but Foundation.
        .target(name: "Domain", path: "Sources/Domain"),

        // Networking (Binance), persistence (SwiftData), connectivity.
        // Named "DataLayer", not "Data", so the module never clashes with Foundation's `Data` type.
        .target(name: "DataLayer", dependencies: ["Domain"], path: "Sources/Data"),

        // Application use cases (execute order, observe portfolio, ...). Depends only on Domain protocols;
        // the app wires the DataLayer implementations in.
        .target(name: "UseCases", dependencies: ["Domain"], path: "Sources/UseCases"),

        .testTarget(name: "DomainTests", dependencies: ["Domain"], path: "Tests/DomainTests"),
        .testTarget(name: "DataLayerTests", dependencies: ["DataLayer", "Domain"], path: "Tests/DataLayerTests"),
        .testTarget(name: "UseCasesTests", dependencies: ["UseCases", "Domain"], path: "Tests/UseCasesTests"),
    ]
)
