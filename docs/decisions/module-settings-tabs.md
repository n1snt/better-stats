# Module settings navigation

Settings uses the top of the window for page content instead of repeating the app name in a toolbar. The sidebar keeps the native window controls, and the window can be dragged by its background. The Module order disclosure uses the same row height as adjacent settings, with a separate row for each module when expanded.

The module heading has an 18-point top inset so the icon clears the window edge. The heading, enable switch, widget selector and tabs stay in place while the selected settings scroll. The controls use the detail pane’s width even when the window is resized. The tab selector is an `NSSegmentedControl`: unlike SwiftUI’s macOS segmented picker, it can spread equal segments across that width.

As in Stats’ `Kit/module/window.swift`, the first tab is Module. Widgets configures the chosen menu bar widgets; Popup controls the popup; Notifications controls alerts. Clock has no Notifications tab. Bluetooth intentionally has a Popup tab so its visible sections can be changed, just like every other module’s.

Moving between modules keeps the current tab if it exists and returns to Module otherwise. Tab selection is window state: navigation does not write preferences, enable monitoring or reset a widget.

CPU, GPU, RAM, Disk and Network also offer a live preview behind the eye button. It opens on the latest shared sample and draws from the same history as the popup. Selecting a preview does not start a timer, take a reading or request popup-only details. Only the expanded, enabled module in an unobscured window receives preview updates.
