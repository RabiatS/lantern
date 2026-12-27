// swift-tools-version: 6.0
// The Kokoro voice for MLX, carried here as a local package. See README.md.
import PackageDescription

let package = Package(
    name: "KokoroKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "Kokoro", targets: ["Kokoro"]),
    ],
    dependencies: [
        .package(url: "https://github.com/ml-explore/mlx-swift", .upToNextMinor(from: "0.31.4")),
    ],
    targets: [
        .target(
            name: "Kokoro",
            dependencies: [
                .product(name: "MLX", package: "mlx-swift"),
                .product(name: "MLXNN", package: "mlx-swift"),
                .product(name: "MLXFFT", package: "mlx-swift"),
                .product(name: "MLXRandom", package: "mlx-swift"),
                .product(name: "MLXFast", package: "mlx-swift"),
            ],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
