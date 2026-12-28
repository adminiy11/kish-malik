// swift-tools-version: 6.0
import PackageDescription

// The engine is always optimized, also in a debug build of the app, where it
// would otherwise be many times slower. No link-time optimization: the network
// is embedded with .incbin, which that does not support.
let engineFlags = [
  "-O3", "-DNDEBUG", "-fno-exceptions", "-funroll-loops",
  "-DUSE_PTHREADS", "-DIS_64BIT", "-DUSE_POPCNT",
  "-Xarch_arm64", "-DUSE_NEON=8",
  "-Xarch_x86_64", "-mpopcnt",
  // The engine's own warnings are for its authors.
  "-w",
]

let package = Package(
  name: "Stockfish",
  platforms: [.iOS(.v17), .macOS(.v14)],
  products: [
    .library(name: "ChessEngine", targets: ["ChessEngine"]),
    .library(name: "FakeEngine", targets: ["FakeEngine"]),
  ],
  dependencies: [.package(path: "../ChessCore")],
  targets: [
    .target(
      name: "CStockfish",
      exclude: [
        "nnue/nn-61e7af4bb97d.nnue",
        "StockfishLight/AUTHORS",
        "StockfishLight/CITATION.cff",
        "StockfishLight/CONTRIBUTING.md",
        "StockfishLight/Copying.txt",
        "StockfishLight/README.md",
        "StockfishLight/Top CPU Contributors.txt",
        "StockfishLight/src/Makefile",
        "StockfishLight/src/incbin/UNLICENCE",
        "StockfishLight/src/main.cpp",
      ],
      cxxSettings: [
        .headerSearchPath("include/multistockfish_light"),
        .headerSearchPath("StockfishLight/src"),
        .headerSearchPath("nnue"),
        .unsafeFlags(engineFlags),
      ]
    ),
    .target(
      name: "ChessEngine",
      dependencies: ["CStockfish", .product(name: "ChessCore", package: "ChessCore")]
    ),
    // Stands in for Stockfish in tests, here and in the app.
    .target(
      name: "FakeEngine",
      dependencies: ["ChessEngine", .product(name: "ChessCore", package: "ChessCore")]
    ),
    .testTarget(name: "ChessEngineTests", dependencies: ["ChessEngine", "FakeEngine"]),
  ],
  cxxLanguageStandard: .cxx17
)
