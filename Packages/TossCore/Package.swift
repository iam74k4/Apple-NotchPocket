// swift-tools-version: 6.2
import PackageDescription

// TossCore — 画面にも端末にも依存しない純粋なロジック（項目、ポケット、スラムの判定、行き先の並び順、理解の型）。
// AppKit / SwiftUI / FoundationModels はここに入れない（アプリ側に置く）。`swift test` だけで秒単位に回すため。
let package = Package(
    name: "TossCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TossCore", targets: ["TossCore"]),
    ],
    targets: [
        .target(name: "TossCore"),
        .testTarget(name: "TossCoreTests", dependencies: ["TossCore"]),
    ]
)
