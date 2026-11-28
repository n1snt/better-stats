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

    func configure(enabled: [Metric], paused: Bool, styles: [Metric: MenuBarStyle]) {
        let visible = paused ? [] : enabled
        for key in entries.keys.filter({ !visible.contains($0) }) {
            if let entry = entries.removeValue(forKey: key) {
                NSStatusBar.system.removeStatusItem(entry.item)
            }
        }
        for metric in visible.reversed() {
            if let entry = entries[metric] {
                if let style = styles[metric], entry.widget.view.setStyle(style) {
                    entry.item.length = entry.widget.width
                    entry.widget.view.setFrameSize(entry.widget.view.intrinsicContentSize)
                }
                continue
            }
            let widget = MetricWidget(metric, style: styles[metric])
            let item = NSStatusBar.system.statusItem(withLength: widget.width)
            item.autosaveName = metric.rawValue
            if let button = item.button {
                button.addSubview(widget.view)
                button.toolTip = metric.rawValue
                button.setAccessibilityLabel(metric.rawValue)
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

    func update(_ reading: MetricReading) {
        guard let entry = entries[reading.metric] else { return }
        guard entry.widget.update(reading) else { return }
        entry.item.button?.setAccessibilityValue(entry.widget.view.displayText)
        let width = entry.widget.view.frame.width
        if entry.item.length != width { entry.item.length = width }
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        guard let metric = entries.first(where: { $0.value.item.button === sender })?.key else { return }
        open(metric, sender)
    }

    @objc private func openSettings() {
        guard NSApp.currentEvent?.type == .rightMouseUp, let button = settingsItem?.button else {
            settings(nil)
            return
        }
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(showSettingsFromMenu), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Quit Better Stats", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
        menu.popUp(positioning: nil, at: .zero, in: button)
    }

    @objc private func showSettingsFromMenu() { settings(nil) }
}
