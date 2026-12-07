// swift-tools-version:5.10
import PackageDescription

// Reines Test-Package fuer die Navigationslogik. Die App selbst wird weiterhin
// ueber MCindooroApp.xcodeproj gebaut; dieses Package referenziert nur die
// plattformunabhaengigen Quelldateien und aendert den App-Build nicht.
let package = Package(
    name: "IndooroNavigationCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "IndooroNavigationCore", targets: ["IndooroNavigationCore"])
    ],
    dependencies: [
        // Lokales Paket mit den Datenmodellen (Phase 4 von modernize-ios-client-architecture).
        .package(path: "Packages/IndooroKit")
    ],
    targets: [
        .target(name: "IndooroPilotSupport", dependencies: [.product(name: "IndooroNavigation", package: "IndooroKit")], path: "indooroApp", sources: ["App/AppEnvironment.swift", "Utilities/PilotNetworking.swift", "Models/StudyModels.swift", "Managers/StudySessionStore.swift"]),
        .testTarget(name: "IndooroPilotSupportTests", dependencies: ["IndooroPilotSupport"], path: "Tests/IndooroPilotSupportTests"),
        .target(
            name: "IndooroNavigationCore",
            dependencies: [
                .product(name: "IndooroModels", package: "IndooroKit"),
                .product(name: "IndooroNavigation", package: "IndooroKit"),
                .product(name: "IndooroPositioning", package: "IndooroKit")
            ],
            // Paketwurzel statt `indooroApp`; die App-Quellen unter `indooroApp/` bleiben unveraendert.
            path: ".",
            // Alles ausserhalb von `indooroApp/` gehoert nicht zu diesem Ziel.
            exclude: [
                "Packages", "Tests", "NavigationFixtures", "MCindooroApp.xcodeproj", "MCindooroAppTests",
                "MCindooroAppUITests", "Config", "Fixtures", "docs", "TESTING.md", "Positioning"
            ],
            sources: [
                "indooroApp/Utilities/AppLog.swift",
                "indooroApp/Utilities/AnchorPayload.swift",
                "indooroApp/Utilities/AccessibilityText.swift",
                "indooroApp/Utilities/AccessibilityPalette.swift",
                "indooroApp/Utilities/ArrivalSuggestionDetector.swift",
                "indooroApp/Utilities/TargetGuidance.swift"
            ]
        ),
        .testTarget(
            name: "IndooroNavigationCoreTests",
            dependencies: [
                "IndooroNavigationCore",
                "IndooroPilotSupport",
                .product(name: "IndooroModels", package: "IndooroKit"),
                .product(name: "IndooroNavigation", package: "IndooroKit"),
                .product(name: "IndooroNavigationTestKit", package: "IndooroKit")
            ],
            path: "Tests/IndooroNavigationCoreTests"
        )
    ]
)
