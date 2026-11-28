# Popup presentation

Opening a popup reads its preferences once, using its `Metric`, not its window title.
In the Popup tab, **Open pinned** changes the opening behavior. The header pin still
applies only to the current window. Section visibility changes the popup, not the
menu bar widget.

History lengths are **samples**, not minutes: a 60-point chart covers about a
minute at a one-second interval and five minutes at a five-second interval. Fixed
scales clip the drawing, not the reading. A gap is missing data; it never joins
the two valid points on either side. The upload/write series keeps its own color
when the other series is hidden or the charts change order.

`ModulePopups` filters the sections. `PopupController.refreshPreferences()` reapplies
the presentation settings to the last snapshot; it does not sample or move the
header. `PopupHistory` gets its limit from `PopupPreferences.capacity(for:defaults:)`
and resizes its ring, retaining the newest points.

The history choices, color keys and scale modes are based on `Kit/types.swift`,
`Kit/plugins/Charts.swift` and the module `popup.swift` files in Stats at
`d57b39db7720ddf5cb1a9f25638d008e742faffb`. The renderer tests use synthetic
samples so that changing units, retaining a gap and clipping to a fixed limit
can be checked independently of the machine.
