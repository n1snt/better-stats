# Better Stats

Better Stats is a native Mac menu bar monitor built to be a **lighter, faster alternative to [Stats](https://github.com/exelban/stats)**. Monitor CPU, GPU, RAM, disks, sensors, network traffic, battery and Bluetooth devices, or add a world clock. Choose which readings belong in your menu bar and click one for details.

[Latest release](https://github.com/n1snt/better-stats/releases/latest) · macOS 12 and later · Apple silicon and Intel

[![Better Stats’ combined summary alongside native CPU, GPU, RAM, disk, network, battery, sensor, Bluetooth and clock popups with sample readings.](docs/screenshots/popup-showcase.webp)](docs/screenshots/popup-showcase.webp?raw=true)

## How much lighter?

On an M1 Pro, Better Stats 1.0.1 used **about 45% less RAM and 16–24% less CPU** than Stats 3.1.1 with the same menu bar widgets updating once per second and all popups closed.

| Widgets | CPU: Stats → Better Stats¹ | RAM: Stats → Better Stats |
|---|---:|---:|
| CPU, RAM, Network | 5.69% → **4.79%** | 46.2 → **25.3 MiB** |
| Same widgets + one temperature sensor | 7.57% → **5.76%** | 52.5 → **29.0 MiB** |

¹ Percentage of one CPU core. Each value is the median of three 30-second trials.

During the first 10 seconds after launch, Better Stats also used **42–44% less CPU time**. That measures startup work; launch speed and click-to-popup latency weren’t timed. [See the benchmark for individual trials, wakeups, and test conditions.](docs/benchmark.md)

## Widgets

In a module’s settings, click widget previews to add or remove them. **Widgets** lets you change their appearance and order. Under **Popup → Visible sections**, turn individual sections on or off: for example, keep CPU usage history but hide per-core usage, average load, or top processes. Each module remembers its own choices.

| Widget appearance and order | Popup section visibility |
| :---: | :---: |
| [<img src="docs/screenshots/widget-settings.png" width="360" alt="RAM Widgets settings with multiple active styles">](docs/screenshots/widget-settings.png) | [<img src="docs/screenshots/module-settings.png" width="360" alt="CPU Popup settings with independent section switches">](docs/screenshots/module-settings.png) |

| CPU | RAM |
| :---: | :---: |
| [<img src="docs/screenshots/cpu.png" width="300" alt="CPU widget with usage history, temperature, and per-core load">](docs/screenshots/cpu.png) | [<img src="docs/screenshots/ram.png" width="300" alt="RAM widget with memory usage, pressure, and swap">](docs/screenshots/ram.png) |

| Network | Sensors |
| :---: | :---: |
| [<img src="docs/screenshots/network.png" width="300" alt="Network widget with upload and download rates and traffic history">](docs/screenshots/network.png) | [<img src="docs/screenshots/sensors.png" width="300" alt="Sensors widget with a selected sensor’s history and hardware readings">](docs/screenshots/sensors.png) |

## Dashboard and settings

| Dashboard | General Settings |
| :---: | :---: |
| [<img src="docs/screenshots/dashboard.png" width="360" alt="Hardware overview for a sample M1 Pro MacBook Pro">](docs/screenshots/dashboard.png) | [<img src="docs/screenshots/settings.png" width="360" alt="Better Stats preferences and settings backup">](docs/screenshots/settings.png) |

Adapted from [Stats](https://github.com/exelban/stats) by Serhiy Mytrovtsiy. [Documentation](docs/)

## Licensing

The Better Stats application is source-available under [MITNAI-1.0](LICENSE), which excludes certain closed-model AI providers. It is not the standard MIT license. The [website](https://n1snt.github.io/better-stats/), documentation and other non-app files remain [MIT-licensed](LICENSE-MIT). Original Stats material retains its [MIT notice](Resources/Stats-LICENSE). For an existing download, see the license bundled with that release.
