// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Phare",
    platforms: [.macOS(.v26), .iOS(.v26)],
    products: [
        .library(name: "PhareCore", targets: ["PhareCore"]),
        .library(name: "PortalKit", targets: ["PortalKit"]),
    ],
    dependencies: [
        // Mises à jour automatiques (DMG publiés sur GitHub), version épinglée.
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        // Logique pure, sans UI ni API système : testée par `swift test`.
        .target(
            name: "PhareCore",
            path: "Sources/PhareCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Transport Portal (iPhone -> Mac), partagé par l'app Mac et l'app iPhone.
        .target(
            name: "PortalKit",
            path: "Sources/PortalKit",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "Phare",
            dependencies: ["PhareCore", "PortalKit",
                           .product(name: "Sparkle", package: "Sparkle", condition: .when(platforms: [.macOS]))],
            path: "Sources/Phare",
            swiftSettings: [.swiftLanguageMode(.v5)],
            // Sparkle.framework est rangé dans Phare.app/Contents/Frameworks.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        // Outil de test : envoie un fichier ou du texte à Phare depuis le Mac, comme le ferait l'iPhone.
        .executableTarget(
            name: "portal-send",
            dependencies: ["PortalKit"],
            path: "Sources/PortalSend",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "PhareCoreTests",
            dependencies: ["PhareCore"],
            path: "Tests/PhareCoreTests"
        ),
        .testTarget(
            name: "PortalKitTests",
            dependencies: ["PortalKit"],
            path: "Tests/PortalKitTests"
        ),
    ]
)
