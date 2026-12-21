// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Afar",
    platforms: [.macOS(.v14)],
    targets: [
        // Lógica pura del temporizador (sin interfaz), probada con tests.
        .target(name: "AfarCore"),
        // La app de barra de menús.
        .executableTarget(name: "Afar", dependencies: ["AfarCore"]),
        .testTarget(name: "AfarCoreTests", dependencies: ["AfarCore"]),
    ]
)
