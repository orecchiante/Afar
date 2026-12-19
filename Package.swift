// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Descanso",
    platforms: [.macOS(.v13)],
    targets: [
        // Lógica pura del temporizador (sin interfaz), probada con tests.
        .target(name: "DescansoCore"),
        // La app de barra de menús.
        .executableTarget(name: "Descanso", dependencies: ["DescansoCore"]),
        .testTarget(name: "DescansoCoreTests", dependencies: ["DescansoCore"]),
    ]
)
