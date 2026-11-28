// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BetterStats",
    platforms: [.macOS(.v12)],
    products: [.executable(name: "BetterStats", targets: ["BetterStats"])],
    targets: [
        .target(name: "MonitoringCore"),
        .systemLibrary(name: "CCPUReport"),
        .target(name: "CPUFeature", dependencies: ["CCPUReport"]),
        .target(name: "RAMFeature"),
        .target(name: "NetworkFeature", dependencies: ["HistoryFeature"]),
        .target(name: "HistoryFeature"),
        .target(name: "AlertFeature"),
        .target(name: "SensorsFeature"),
        .target(name: "StatsUI"),
        .target(name: "PopupUI", dependencies: ["MonitoringCore"]),
        .target(name: "SettingsUI", dependencies: ["MonitoringCore", "StatsUI", "AlertFeature", "PopupUI"]),
        .executableTarget(name: "BetterStats", dependencies: [
            "MonitoringCore", "CCPUReport", "CPUFeature", "RAMFeature", "NetworkFeature",
            "SensorsFeature", "StatsUI", "PopupUI", "SettingsUI", "AlertFeature",
        ]),
        .testTarget(name: "MonitoringCoreTests", dependencies: ["MonitoringCore"]),
        .testTarget(name: "BetterStatsTests", dependencies: ["BetterStats", "MonitoringCore", "PopupUI", "SensorsFeature"]),
        .testTarget(name: "CPUFeatureTests", dependencies: ["CPUFeature"]),
        .testTarget(name: "RAMFeatureTests", dependencies: ["RAMFeature"]),
        .testTarget(name: "NetworkFeatureTests", dependencies: ["NetworkFeature"]),
        .testTarget(name: "SensorsFeatureTests", dependencies: ["SensorsFeature"]),
        .testTarget(name: "StatsUITests", dependencies: ["StatsUI"]),
        .testTarget(name: "SettingsUITests", dependencies: ["SettingsUI", "MonitoringCore"]),
        .testTarget(name: "PopupUITests", dependencies: ["PopupUI"]),
        .testTarget(name: "AlertFeatureTests", dependencies: ["AlertFeature"]),
        .testTarget(name: "HistoryFeatureTests", dependencies: ["HistoryFeature"]),
    ],
    swiftLanguageModes: [.v6]
)
