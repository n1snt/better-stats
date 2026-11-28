# Module settings navigation

The module heading, enable switch, widget selector and tabs stay in place while the selected settings scroll. The controls use the detail pane’s width even when the window is resized. The tab selector is an `NSSegmentedControl`: unlike SwiftUI’s macOS segmented picker, it can spread equal segments across that width.

As in Stats’ `Kit/module/window.swift`, the first tab is Module. Widgets configures the chosen menu bar widgets; Popup controls the popup; Notifications controls alerts. Clock has no Notifications tab. Bluetooth intentionally has a Popup tab so its visible sections can be changed, just like every other module’s.

Moving between modules keeps the current tab if it exists and returns to Module otherwise. Tab selection is window state: navigation does not write preferences, enable monitoring or reset a widget.

CPU, GPU, RAM, Disk and Network also offer a live preview behind the eye button. It opens on the latest shared sample and draws from the same history as the popup. Selecting a preview does not start a timer, take a reading or request popup-only details. Only the expanded, enabled module in an unobscured window receives preview updates.
