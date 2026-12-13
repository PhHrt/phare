// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Phare",
    platforms: [.macOS(.v26), .iOS(.v26)],
    products: [
        .library(name: "PhareCore", targets: ["PhareCore"]),
        .library(name: "PortalKit", targets: ["PortalKit"]),
        .library(name: "PhareUI", targets: ["PhareUI"]),
    ],
    dependencies: [
        // Mises à jour automatiques (DMG publiés sur GitHub), version épinglée.
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1")
    ],
    targets: [
        // Logique pure, sans UI ni API système : testée par `swift test`.
        .target(
            name: "PhareCore",
            path: "Sources/PhareCore"
        ),
        // Transport Portal (iPhone -> Mac), partagé par l'app Mac et l'app iPhone.
        .target(
            name: "PortalKit",
            path: "Sources/PortalKit"
        ),
        // L'app en bibliothèque : tout sauf le point d'entrée, pour qu'une autre édition puisse la réutiliser.
        .target(
            name: "PhareUI",
            dependencies: [
                "PhareCore", "PortalKit",
                .product(name: "Sparkle", package: "Sparkle", condition: .when(platforms: [.macOS])),
            ],
            path: "Sources/PhareUI"
        ),
        // Édition classique : le point d'entrée seulement.
        .executableTarget(
            name: "Phare",
            dependencies: ["PhareUI"],
            path: "Sources/Phare",
            // Sparkle.framework est rangé dans Phare.app/Contents/Frameworks.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        // Lighthouse : logique pure (contrat de l'API de Portal, fraîcheur, choix et hauteurs des cartes).
        .target(
            name: "LighthouseCore",
            dependencies: ["PhareCore"],
            path: "Sources/LighthouseCore"
        ),
        // Lighthouse : client local, trousseau, pages du tiroir, réglages. Dépend de Phare, jamais l'inverse.
        .target(
            name: "LighthouseKit",
            dependencies: ["LighthouseCore", "PhareCore", "PhareUI"],
            path: "Sources/LighthouseKit"
        ),
        // Édition Lighthouse : le point d'entrée seulement.
        .executableTarget(
            name: "Lighthouse",
            dependencies: ["PhareUI", "LighthouseKit"],
            path: "Sources/Lighthouse",
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        // Outil de test : envoie un fichier ou du texte à Phare depuis le Mac, comme le ferait l'iPhone.
        .executableTarget(
            name: "portal-send",
            dependencies: ["PortalKit"],
            path: "Sources/PortalSend"
        ),
        .testTarget(
            name: "PhareCoreTests",
            dependencies: ["PhareCore"],
            path: "Tests/PhareCoreTests"
        ),
        .testTarget(
            name: "LighthouseCoreTests",
            dependencies: ["LighthouseCore"],
            path: "Tests/LighthouseCoreTests",
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "PortalKitTests",
            dependencies: ["PortalKit"],
            path: "Tests/PortalKitTests"
        ),
    ]
)
