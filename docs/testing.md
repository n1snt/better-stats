# Testing

With Xcode 26 or later, run `make test` to run the suite and `make app` to build the Release app. To test before every commit in a fresh clone, run `git config --local core.hooksPath .githooks`.

The pre-commit hook ran `make test`: **60 XCTest cases and 16 Swift Testing cases** passed on an M1 Pro. `make app` built `.build/Better Stats.app` and verified its local signature. The release links against the installed macOS SDK and keeps macOS 12 as its minimum.

| Passing coverage | What it establishes |
|---|---|
| [CPU load/process](../Tests/CPUFeatureTests/CPUSampleTests.swift), [frequency](../Tests/CPUFeatureTests/CPUFrequencyTests.swift) | Tick deltas, wrap, PID reuse; synthetic M1/M5 channel roles, weighted MHz, voltage table units, idle/malformed data. Not live calibration across models. |
| [RAM VM](../Tests/RAMFeatureTests/RAMReaderTests.swift), [processes](../Tests/RAMFeatureTests/RAMProcessTests.swift) | VM math, pressure, missing values and live smoke reads; grouping/ranking. Names and sizes from [Stats RAM tests](../../stats/Tests/RAM.swift) are adapted for typed bytes, not a `top` parser port. |
| [Network counters](../Tests/NetworkFeatureTests/NetworkReaderTests.swift), [configuration](../Tests/NetworkFeatureTests/NetworkConfigurationTests.swift), [totals](../Tests/NetworkFeatureTests/NetworkTotalsTests.swift) | Elapsed rates, gaps, manual loopback, tunnel fallback, interface-specific IP/DNS; flush/relaunch/reset preserves byte totals, not bandwidth. Corrupt data does not become zero. |
| [SMC decoding](../Tests/SensorsFeatureTests/SMCNumberTests.swift), [sensor reader](../Tests/SensorsFeatureTests/SensorsReaderTests.swift) | Cases adapted from [Stats SMC](../../stats/Tests/SMC.swift); injected readings exercise energy integration, IOReport delta math, failed reads and sharing. No physical fan tests. |
| [Alerts](../Tests/AlertFeatureTests/AlertMonitorTests.swift), [cache](../Tests/HistoryFeatureTests/LastReadingCacheTests.swift) | Fake delivery checks thresholds, rearm, persisted settings and interface changes. The [app](../Sources/BetterStats/AppAlerts.swift) enables only CPU-total/RAM-used alerts. Cache tests cover throttling, reset, corruption and failed replacement, not chart restoration. |
| [Defaults](../Tests/MonitoringCoreTests/MonitorPreferencesTests.swift), [schedule](../Tests/MonitoringCoreTests/SamplingScheduleTests.swift), [widgets](../Tests/StatsUITests/MenuBarWidgetTests.swift), [popup](../Tests/PopupUITests/PopupTests.swift) | Saved choices, shared deadlines, [Stats speed strings](../../stats/Tests/Kit.swift), first/missing readings, chart gaps, row reuse, panel placement and pin behavior. These tests do not compare screenshots. |

## Still to verify

- Check the native UI live in light and dark appearance, with and without Reduce Transparency. Offscreen checks cover alignment, missing and long values, and accessibility labels. They can't show how glass looks against a real desktop. Test actual VoiceOver, sleep/wake and notification delivery separately ([app lifecycle](../Sources/BetterStats/AppDelegate.swift), [delivery](../Sources/AlertFeature/UserAlertDelivery.swift)).
- Compare [frequency/limits and temperature](../Sources/BetterStats/MetricCollector.swift) on Intel and multiple Apple silicon models; verify [sensor channels](../Sources/SensorsFeature/SensorsReader.swift) on fanless and fan-equipped machines. Check [interface selection](../Sources/NetworkFeature/NetworkReader.swift) across Wi-Fi/Ethernet/VPN handoff and disconnect/reconnect. Synthetic channels and loopback do not establish those results.
- Use isolated preferences and sanitized captures; record machine, OS, units, timestamps and fixture origin. Never install a helper or change fan speeds for comparison. On a failed read, expect missing data, not Stats’ occasional [network zero](../../stats/Modules/Net/readers.swift#L282-L354) or [substituted temperature](../../stats/Modules/Sensors/readers.swift#L161-L175).
