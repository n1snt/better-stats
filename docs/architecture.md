# How a reading gets to the menu bar

1. `MonitorPreferences` holds the enabled modules and their update intervals. Settings belong to Better Stats.
2. `SamplingSchedule` groups readers that are due at the same time. Its clock uses elapsed time, so changing the system clock doesn't change a rate. Missed ticks are skipped.
3. `MetricCollector` owns the system handles and previous counter values. It runs on a Swift actor away from the main thread. Readers return typed samples or an error. The UI gets no Mach pointers or IOKit dictionaries.
4. The app sends the same sample to the widget, rolling chart and configured alerts. Widgets compare what they would draw before asking AppKit to redraw. Closed popups keep bounded chart data without laying out views.
5. Opening a popup changes what is read. CPU frequency and top processes are detail reads. The process list can have a different interval from the menu. Closing the popup stops that work.

Sampling, top-process lists and configured connectivity checks default to two seconds to reduce polling. Disk still defaults to ten seconds, and Battery and Bluetooth to fifteen. Saved intervals take precedence, including one second.

The network reader watches the system configuration store. A link or interface change invalidates the previous byte counters. Network totals are saved separately from rate calculations; restoring totals never creates a traffic spike.

The sensor reader starts with the selected key and asks for any inputs it depends on. For example, average system power uses `PSTR`; it doesn't need every temperature on the chip. When CPU and Sensors are due together and need the same CPU temperature, both use one reading.

On sleep or pause the app cancels scheduled reads. On resume readers establish new counter baselines. An unavailable reading is distinct from an idle CPU, an empty process list or a network rate of zero.
