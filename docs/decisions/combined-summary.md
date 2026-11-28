# Combined menu bar item

Existing installations still open the clicked module. In General → Combined menu bar item, choose whether a normal click opens module details or a shared summary. Option, Shift, or both can open the other view. Choosing the summary enables Option-click for details unless a modifier was explicitly selected. Each summary row also opens its module.

Spacing and separators apply **between modules**, not between a module’s widgets. The default gap is four points; a saved choice of None still means zero. As in `Stats/Views/CombinedView.swift`, a separator adds three points plus the selected spacing on both sides. The module order applies only to the combined item and its summary.

The combined button uses the system status-bar height so its widgets remain clickable. A transparent button image underneath the widgets lets macOS mirror them to inactive menu bars. Each display shows the same measurements. A summary click anywhere on the button works, including in its padding.

The popover uses values already delivered to the status item. Labels and icons don’t display measurements, so their summary rows use the last tagged sample instead. Closing the popover releases its rows; there’s no summary sampler, timer, or request for extra detail.
