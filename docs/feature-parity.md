# Feature parity

Reference: `../stats` at `d57b39db7720ddf5cb1a9f25638d008e742faffb`. **Implemented** means connected to the Better Stats app. Parity here means readings, controls and workflow. The [visual design](decisions/0001-native-app.md) follows macOS.

## Readings and popups

| Module | Implemented in Better Stats | Still missing compared with Stats |
|---|---|---|
| CPU | [Usage popup](../Sources/BetterStats/UsagePopupSections.swift): total history, system/user/idle, per-core and cluster usage, uptime and 1/5/15-minute averages. [Details](../Sources/BetterStats/MetricCollector.swift): average CPU temperature, aggregate MHz from [IOReport residency](../Sources/CPUFeature/CPUFrequencyReader.swift) on supported Apple silicon, scheduler/speed limits on Intel when available. [Top processes](../Sources/BetterStats/ProcessLists.swift) refresh while open. | [Per-cluster frequency display](../../stats/Modules/CPU/popup.swift), [split/core widget controls](../../stats/Modules/CPU/settings.swift). |
| RAM | [VM reader](../Sources/RAMFeature/RAMReader.swift) feeds the [popup](../Sources/BetterStats/UsagePopupSections.swift): usage history, app/wired/compressed/free, total, active/inactive/cache, pressure level and optional percentage, swap totals and page counts. [Top processes](../Sources/RAMFeature/RAMProcesses.swift) use footprints, optionally grouped by responsible PID. | [Split chart and text templates](../../stats/Modules/RAM/settings.swift); [process row locking and kill](../../stats/Kit/process.swift) are absent from both CPU and RAM lists. |
| Network | [Rates and independent upload/download charts](../Sources/BetterStats/NetworkSensorPopupSections.swift); [totals survive relaunch, not rate baselines](../Sources/NetworkFeature/NetworkTotalsStore.swift). [Settings](../Sources/BetterStats/AppSettings.swift) save automatic/manual interface selection and allow manual reset. [Popup details](../Sources/BetterStats/AppNetworkDetails.swift) load interface name, local IPv4/IPv6 and DNS on demand. | [Process traffic, Wi-Fi and public IP, connectivity/latency history](../../stats/Modules/Net/popup.swift); [VPN accounting mode, scheduled reset and units picker](../../stats/Modules/Net/settings.swift). |
| Sensors | [Read-only SMC](../Sources/SensorsFeature/SensorsReader.swift), computed temperatures/fans and system power/energy. On Apple silicon, [IOReport](../Sources/SensorsFeature/EnergyReport.swift) converts available CPU/GPU/ANE/RAM/PCI energy deltas to watts. [Popup](../Sources/BetterStats/NetworkSensorPopupSections.swift) charts the selected sensor only, with grouped rows for fans, temperature, voltage, current, power and energy. | [HID readings](../../stats/Modules/Sensors/readers.swift), [charts for individual rows and fan speed control](../../stats/Modules/Sensors/popup.swift), [unknown-sensor and fan display controls](../../stats/Modules/Sensors/settings.swift). |

## Menu bar and settings

Better Stats shows [one widget per enabled module](../Sources/BetterStats/StatusItems.swift). Choices below come from its [renderer](../Sources/StatsUI/MenuBarWidget.swift) and the linked Stats configs; bold is the Better Stats default.

| Stats config | Fresh state | Better Stats choices | Stats-only styles |
|---|---|---|---|
| [CPU](../../stats/Modules/CPU/config.plist) | On | **Mini**, line, label, icon | Bar, pie, tachometer |
| [RAM](../../stats/Modules/RAM/config.plist) | On | **Mini**, line, label, icon | Bar, pie, tachometer, memory, text, state dot |
| [Network](../../stats/Modules/Net/config.plist) | On | **Speed**, label, icon | Network chart, text, state dot |
| [Sensors](../../stats/Modules/Sensors/config.plist) | Off | **Mini**, stack, label, icon | Fan bar |

Stats flags both Mini and stack as defaults for Sensors; its [loader](../../stats/Kit/module/module.swift#L47-L66) retains one. Better Stats chooses Mini deterministically and [feeds only the selected reading to stack](../Sources/BetterStats/MetricWidget.swift), not an ordered list of selected sensors.

- [Settings](../Sources/BetterStats/AppSettings.swift) save module enablement, interval, style, pause, selected sensor, CPU/RAM process count and separate process interval. [Lifecycle](../Sources/BetterStats/AppDelegate.swift) stops sampling during pause/sleep; [popup history](../Sources/BetterStats/PopupHistory.swift) is bounded and in memory. Persisted network totals are not persisted charts.
- [Popups](../Sources/PopupUI/PopupController.swift) support pin, settings and Activity Monitor. [Multiple/merged widgets](../../stats/Kit/module/window.swift), [combined menu](../../stats/Stats/Views/CombinedView.swift), [popup shortcuts and chart customization](../../stats/Modules/CPU/popup.swift), [dashboard](../../stats/Stats/Views/Dashboard.swift) and [desktop widgets](../../stats/Widgets/widgets.swift) are not implemented.

**Notifications:** Only [CPU total load and RAM used percentage](../Sources/BetterStats/AppAlerts.swift) are wired to settings and live samples. The [monitor](../Sources/AlertFeature/AlertMonitor.swift) fires on two consecutive qualifying readings, suppresses repeats and rearms on recovery; [delivery](../Sources/AlertFeature/UserAlertDelivery.swift) requires permission. Missing from the app: Stats’ [system/user/core-class](../../stats/Modules/CPU/notifications.swift), [free/pressure/swap](../../stats/Modules/RAM/notifications.swift), [network changes](../../stats/Modules/Net/notifications.swift) and [sensor thresholds](../../stats/Modules/Sensors/notifications.swift). Passing [RAM-free, sensor and interface monitor tests](../Tests/AlertFeatureTests/AlertMonitorTests.swift) does not make those alerts available to users.
