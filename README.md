# Better Stats

A native macOS menu bar monitor. It shows CPU use, memory use, network traffic and hardware sensor readings. It is a rewrite of the four modules from [Stats](https://github.com/exelban/stats/tree/d57b39db7720ddf5cb1a9f25638d008e742faffb).

The goal is to keep the same readings and controls while using less CPU and memory. The rewrite is in progress. See [feature parity](docs/feature-parity.md) for the differences and [performance](docs/performance.md) for measurements.

## Build and run

Use a Mac with Xcode and a Swift 6 toolchain. The app targets macOS 12 and later.

```sh
make test
make app
open ".build/Better Stats.app"
```

`make app` builds and signs a local Release bundle. It doesn't install anything. Better Stats has its own app identifier and settings. It can run alongside Stats, although running both changes the workload when measuring CPU use.

## Use it

Click a menu bar reading to open its details. Use the settings button in the popup to choose a widget, change its update interval, or enable Sensors. CPU, RAM and Network are on by default. If every module is off or monitoring is paused, the settings icon stays in the menu bar.

The app watches for network interface changes. It samples byte counters to calculate transfer rates. Sensors normally reads only the keys needed for the selected value. Opening sensor details requests the full list. A missing reading is shown as a dash.

## Development

- `Sources/` — feature readers, native views and the app that connects them.
- `Tests/` — reader, settings, display and compatibility tests.
- `Benchmarks/` — tools for measuring Release builds.
- [`docs/`](docs/) — [how sampling works](docs/architecture.md), [test coverage](docs/testing.md), [design decisions](docs/decisions/0001-native-app.md), parity and measurements.
- `opencode.jsonc` — development, QA, performance and parity agents.

## License

Better Stats is [MIT licensed](LICENSE). Copyright © 2026 Nishant Bhandari. Portions adapted from Stats retain [Serhiy Mytrovtsiy’s original MIT notice](Resources/Stats-LICENSE). Both licenses ship with the app.
