import AppKit
import MonitoringCore
import StatsUI

@MainActor
final class StatusItems: NSObject {
    private struct Entry {
        let item: NSStatusItem
        let widget: MetricWidget
    }

    private let open: (Metric, NSStatusBarButton) -> Void
    private let settings: (Metric?) -> Void
    private var entries: [Metric: Entry] = [:]
    private var settingsItem: NSStatusItem?

    init(open: @escaping (Metric, NSStatusBarButton) -> Void, settings: @escaping (Metric?) -> Void) {
        self.open = open
        self.settings = settings
    }

    func configure(enabled: [Metric], paused: Bool, styles: [Metric: MenuBarStyle], colors: [Metric: WidgetColor]) {
        let visible = paused ? [] : enabled
        for key in entries.keys.filter({ !visible.contains($0) }) {
            if let entry = entries.removeValue(forKey: key) {
                NSStatusBar.system.removeStatusItem(entry.item)
            }
        }
        for metric in visible.reversed() {
            if let entry = entries[metric] {
                entry.widget.view.setColor(colors[metric] ?? .automatic)
                if let style = styles[metric], entry.widget.view.setStyle(style) {
                    entry.item.length = entry.widget.width
                    entry.widget.view.setFrameSize(entry.widget.view.intrinsicContentSize)
                }
                entry.item.button?.setAccessibilityValue(entry.widget.view.spokenValue)
                continue
            }
            let widget = MetricWidget(metric, style: styles[metric])
            widget.view.setColor(colors[metric] ?? .automatic)
            let item = NSStatusBar.system.statusItem(withLength: widget.width)
            item.autosaveName = metric.rawValue
            if let button = item.button {
                widget.view.setFrameOrigin(NSPoint(x: 0, y: ((button.bounds.height - widget.view.frame.height) / 2).rounded()))
                widget.view.autoresizingMask = [.minYMargin, .maxYMargin]
                button.addSubview(widget.view)
                button.setAccessibilityChildren([])
                button.toolTip = metric.rawValue
                button.setAccessibilityLabel(metric.rawValue)
                button.setAccessibilityValue(widget.view.spokenValue)
                button.target = self
                button.action = #selector(clicked)
                button.sendAction(on: [.leftMouseDown, .rightMouseDown])
            }
            entries[metric] = Entry(item: item, widget: widget)
        }
        if visible.isEmpty, settingsItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = NSImage(systemSymbolName: "gauge", accessibilityDescription: "Better Stats settings")
            item.button?.target = self
            item.button?.action = #selector(openSettings)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            settingsItem = item
        } else if !visible.isEmpty, let settingsItem {
            NSStatusBar.system.removeStatusItem(settingsItem)
            self.settingsItem = nil
        }
    }

    func setColor(_ color: WidgetColor, for metric: Metric) {
        guard let entry = entries[metric], entry.widget.view.setColor(color) else { return }
        entry.item.button?.setAccessibilityValue(entry.widget.view.spokenValue)
    }

    func update(_ reading: MetricReading) {
        guard let entry = entries[reading.metric] else { return }
        guard entry.widget.update(reading) else { return }
        entry.item.button?.setAccessibilityValue(entry.widget.view.spokenValue)
        let width = entry.widget.view.frame.width
        if entry.item.length != width { entry.item.length = width }
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        guard let metric = entries.first(where: { $0.value.item.button === sender })?.key else { return }
        open(metric, sender)
    }

    @objc private func openSettings() { settings(nil) }
}
