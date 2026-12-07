// swift-tools-version: 6.0
import PackageDescription
import Foundation

// Linux builds only the portable target set (Models, Navigation, Upsell, their tests and test support).
// On a Mac, `INDOORO_CORE_ONLY=1 swift test` reproduces exactly that set.
let coreOnly: Bool = {
    #if os(Linux)
    return true
    #else
    return Context.environment["INDOORO_CORE_ONLY"] == "1"
    #endif
}()


// Lokales Paket IndooroKit (Phase 1 von modernize-ios-client-architecture):
// IndooroNetworking enthaelt die Swift-Typen, die swift-openapi-generator (nur Typen)
// aus api/openapi/indooro-mobile.yaml erzeugt, sowie die Endpoint-URL-Builder der App.
// iOS-Ziel bleibt identisch zum App-Target (IPHONEOS_DEPLOYMENT_TARGET 18.5); macOS
// dient nur dazu, `swift test` auf dem Host auszufuehren.

// MARK: Portable targets (built on every platform, including Linux)

let portableProducts: [Product] = [
    // Statisch: die App und ihr Test-Bundle binden das Paket ein, ohne eigene dynamische Frameworks.
    .library(name: "IndooroModels", type: .static, targets: ["IndooroModels"]),
    .library(name: "IndooroNavigation", type: .static, targets: ["IndooroNavigation"]),
    .library(name: "IndooroUpsell", type: .static, targets: ["IndooroUpsell"]),
    // Offline store package: sync, verified storage, offline catalogue search (EP-74). Foundation only.
    .library(name: "IndooroOfflinePackage", type: .static, targets: ["IndooroOfflinePackage"]),
    // Nur fuer Tests: synthetische Aufzeichnungen, Layouts und assertClose-Helfer (auch vom Root-Paket genutzt).
    .library(name: "IndooroNavigationTestKit", targets: ["IndooroNavigationTestKit"]),
    // Headless replay of recordings through N positioning strategies (add-positioning-strategy-interface).
    .library(name: "IndooroReplay", targets: ["IndooroReplay"]),
    .executable(name: "indooro-replay", targets: ["IndooroReplayCLI"]),
    // Fit, check and rebase per-receiver RSSI offset tables (add-device-rssi-offset-calibration).
    .executable(name: "indooro-device-offsets", targets: ["IndooroDeviceOffsetsCLI"]),
]

let portableTargets: [Target] = [
    // Reine Datenmodelle (Phase 4): keine Abhaengigkeiten, keine UI- oder Apple-Radio-Frameworks.
    // Enthaelt die `simd_*`-Funktionen nur dort, wo das Modul `simd` fehlt (SIMDShim.swift).
    .target(
        name: "IndooroModels"
    ),
    // Nur für Tests: JSON-Fixtures als Paketressource (Task 3.4). Kein Produkt, wird nie in die App gelinkt.
    .target(
        name: "IndooroTestSupport",
        resources: [.copy("Resources")]
    ),
    // Nur fuer Tests: SplitMix64, Property-Runner `forAll`, JSONMutator, Generatoren. Foundation only,
    // kein XCTest, kein Produkt (add-swift-core-property-and-fuzz-tests).
    .target(
        name: "IndooroPropertyKit",
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    .testTarget(
        name: "IndooroPropertyKitTests",
        dependencies: ["IndooroPropertyKit"],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    .testTarget(
        name: "IndooroModelsTests",
        dependencies: ["IndooroModels", "IndooroTestSupport", "IndooroPropertyKit"]
    ),
    // Navigationskern (Phase 5): Graph, Positionierung, Session, Tourplanung, Replay.
    // Die Quellen wurden fuer Swift 5 geschrieben; Umstellung auf Swift 6 folgt in Task 11.1.
    .target(
        name: "IndooroNavigation",
        dependencies: ["IndooroModels"],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    // Nur fuer Tests: SplitMix64, SyntheticWalk, SyntheticRecording, TestLayouts, assertClose.
    // Nutzt nur oeffentliche API von IndooroNavigation (kein @testable).
    .target(
        name: "IndooroNavigationTestKit",
        dependencies: ["IndooroNavigation", "IndooroModels", "IndooroPropertyKit"],
        resources: [.copy("Resources")],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    .testTarget(
        name: "IndooroNavigationTests",
        dependencies: ["IndooroNavigation", "IndooroModels", "IndooroNavigationTestKit", "IndooroPropertyKit"],
        resources: [.copy("Resources")],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    // Replay-Bibliothek: Wahrheitsspur, Kennzahlen, Strategielauf, Schema indooro-position-comparison/2.
    // Nur Foundation und IndooroNavigation; baut auf Linux und macOS.
    .target(
        name: "IndooroReplay",
        dependencies: ["IndooroNavigation", "IndooroModels"],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    .executableTarget(
        name: "IndooroReplayCLI",
        dependencies: ["IndooroReplay", "IndooroNavigation"],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    .executableTarget(
        name: "IndooroDeviceOffsetsCLI",
        dependencies: ["IndooroReplay"],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    .testTarget(
        name: "IndooroReplayTests",
        dependencies: ["IndooroReplay", "IndooroNavigation", "IndooroModels", "IndooroNavigationTestKit"],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    // Reine Upsell-Plan-Logik (kanonischer Einkaufszustand, Opportunity-Identitaet, Retry-Regel); Foundation only.
    .target(
        name: "IndooroUpsell",
        dependencies: ["IndooroModels"]
    ),
    .testTarget(
        name: "IndooroUpsellTests",
        dependencies: ["IndooroUpsell", "IndooroModels"]
    ),
    // Offline-Paket eines Marktes (add-ios-offline-store-package-client): SHA-256, Manifest, Speicher, Sync, Suche.
    // Nur Foundation; Transport, Uhr und Dateiwurzel werden injiziert.
    .target(
        name: "IndooroOfflinePackage",
        dependencies: ["IndooroModels"]
    ),
    .testTarget(
        name: "IndooroOfflinePackageTests",
        dependencies: ["IndooroOfflinePackage", "IndooroModels", "IndooroPropertyKit"]
    ),
    // Readiness waiter of the Xcode UI tests (stabilize-ios-store-card-opening-in-ui-tests). Foundation only; the one
    // source file is a symlink to MCindooroAppUITests/ReadinessWaiter.swift, which the UI test target compiles itself.
    .target(
        name: "IndooroUITestReadiness"
    ),
    .testTarget(
        name: "IndooroUITestReadinessTests",
        dependencies: ["IndooroUITestReadiness"]
    ),
]

// MARK: Apple-only targets (URLSession, os.Logger, CoreLocation, OpenAPI generator plugin)

let appleProducts: [Product] = [
    .library(name: "IndooroNetworking", type: .static, targets: ["IndooroNetworking"]),
    .library(name: "IndooroPersistence", type: .static, targets: ["IndooroPersistence"]),
    .library(name: "IndooroPositioning", type: .static, targets: ["IndooroPositioning"]),
]

let appleTargets: [Target] = [
    // Persistenz (Phase 8): ShoppingListRepository (Schema v2, Migration aus UserDefaults) und LayoutCacheStore.
    .target(
        name: "IndooroPersistence",
        dependencies: ["IndooroModels"]
    ),
    .testTarget(
        name: "IndooroPersistenceTests",
        dependencies: ["IndooroPersistence", "IndooroModels"]
    ),
    // Ortung (Phase 9): Funk-Protokolle, `PositioningEngine`, `StoreDetectionService`, `LayoutRepository`.
    // Parallel zu `BeaconManager`, in der App hinter einem Flag (Standard AUS).
    .target(
        name: "IndooroPositioning",
        dependencies: ["IndooroModels", "IndooroNavigation", "IndooroNetworking", "IndooroPersistence", "IndooroOfflinePackage"]
    ),
    // Nur fuer Tests: FakeBeaconRadio, TestClock (haengen an IndooroPositioning, daher nicht in IndooroTestSupport).
    .target(
        name: "IndooroPositioningTestSupport",
        dependencies: ["IndooroPositioning"]
    ),
    .testTarget(
        name: "IndooroPositioningTests",
        dependencies: [
            "IndooroPositioning", "IndooroModels", "IndooroNavigation", "IndooroOfflinePackage",
            "IndooroTestSupport", "IndooroPositioningTestSupport",
        ]
    ),
    .target(
        name: "IndooroNetworking",
        dependencies: [
            .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
        ],
        plugins: [
            .plugin(name: "OpenAPIGenerator", package: "swift-openapi-generator"),
        ]
    ),
    .testTarget(
        name: "IndooroNetworkingTests",
        dependencies: ["IndooroNetworking", "IndooroModels", "IndooroTestSupport"]
    ),
]

let package = Package(
    name: "IndooroKit",
    platforms: [
        .iOS("18.5"),
        .macOS(.v14),
    ],
    products: coreOnly ? portableProducts : portableProducts + appleProducts,
    dependencies: coreOnly ? [] : [
        .package(url: "https://github.com/apple/swift-openapi-generator", from: "1.6.0"),
        .package(url: "https://github.com/apple/swift-openapi-runtime", from: "1.7.0"),
    ],
    targets: coreOnly ? portableTargets : portableTargets + appleTargets
)
