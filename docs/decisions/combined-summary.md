# Combined menu bar item

By default, enabled modules share one menu-bar item. Click it for the combined summary, or Option-click a module for its details. General Settings can turn grouping off or change what a normal click opens. Saved choices take precedence, including separate items, module details and alternate modifiers. Each summary row also opens its module.

Spacing and separators apply **between modules**, not between a module’s widgets. The default gap is four points; a saved choice of None still means zero. As in `Stats/Views/CombinedView.swift`, a separator adds three points plus the selected spacing on both sides. The module order applies only to the combined item and its summary.

The combined button uses the system status-bar height so its widgets remain clickable. A transparent button image underneath the widgets lets macOS mirror them to inactive menu bars. Each display shows the same measurements. A summary click anywhere on the button works, including in its padding.

Like the module portals in Stats, the summary shows different information for each module: CPU core loads and clusters, memory usage and pressure, storage capacity and I/O, directional network traffic, and the selected sensors, clocks and battery readings. Each row opens its full detail popup. The gear opens General Settings directly.

Each row is a native button in a scrollable popover. It draws from the latest sample, independent of the chosen menu-bar widget. Trend lines use the newest 32 points of the existing detail history and break at missing samples. Opening the summary does not start timers, run hardware queries or fetch network addresses. Closing it releases the rows; while closed it formats no summary readings.

The website uses this same image. To keep small labels sharp, the 388 × 268 point AppKit popover was drawn directly into a 1164 × 804 pixel bitmap with sample readings, not enlarged from a screen capture. The website encodes it as lossless WebP.

<img src="../screenshots/combined-summary.png" width="388" alt="Combined summary with per-core CPU load, memory pressure, network activity and a settings gear">

**Open-summary measurement.** On an M1 Pro with two displays, isolated Release copies ran separately with CPU, RAM and Network at the default two-second interval. Each 20-second measurement started after the popup was visible and had settled for six seconds. The driver discarded runs if the popup closed or became occluded. `Benchmarks/measure.py` recorded the main process, including readers and menu-bar drawing:

| | CPU seconds per 20 seconds | Ending physical footprint |
|---|---|---|
| Better Stats | 0.40, 0.55, 0.69 | 30.4, 30.0, 30.5 MiB |
| Stats (`d57b39db`) | 0.64, 0.64 | 44.7, 45.2 MiB |

Two further Stats attempts failed the visibility check. Memory was lower in every valid Better Stats trial. CPU ranges overlapped, and shorter one-second-refresh development trials sometimes favored Stats, so these results do not establish a general CPU saving.
