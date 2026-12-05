// swift-tools-version:5.9
import PackageDescription

// 刻意不宣告任何 dependencies：建置與執行都不需要連網。
let package = Package(
    name: "keyfold",
    platforms: [.macOS(.v13)],
    targets: [
        // 純邏輯：緩衝區比對、設定解析、App Filter、注入模式判定、變數。不依賴 AppKit。
        .target(name: "ExpanderCore"),
        // macOS 系統橋接層與注入器。
        .target(name: "MacBridge", dependencies: ["ExpanderCore"]),
        .executableTarget(
            name: "Keyfold",
            dependencies: ["ExpanderCore", "MacBridge"]
        ),
        .testTarget(name: "ExpanderCoreTests", dependencies: ["ExpanderCore"]),
        .testTarget(name: "MacBridgeTests", dependencies: ["MacBridge"]),
    ]
)
