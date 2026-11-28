# Menu bar charts

Line and activity widgets keep 30, 60, 90 or 120 **reads**, independent of popup history. Changing the count keeps the newest reads; extra slots stay empty. Missing reads break both the stroke and its fill. A measured zero remains on the baseline.

The widths, stacked three-letter label, optional percentage and five scales follow Stats’ `Kit/widgets/LineChart.swift`, `NetworkChart.swift` and `Kit/plugins/Charts.swift` at `d57b39d`. Frame and box are mutually exclusive choices. A disabled gradient produces a solid fill. Each activity direction scales independently; reversing the plot moves its color with it. Automatic direction colors retain existing widget color overrides, or use red for writes/uploads and blue for reads/downloads.

These are display preferences, not reader settings. Only an active chart consumes the module’s existing measurements. Resizing or recoloring one never requests another sample.
