import AppKit
import MonitoringCore
import StatsUI

@MainActor
final class StatusItems: NSObject {
    private let open: (Metric, NSStatusBarButton) -> Void
    private let settings: (Metric?) -> Void
    private var widgets: [Metric: MetricWidget] = [:]
    private var separate: [Metric: NSStatusItem] = [:]
    private(set) var combinedItem: CombinedStatusItem?
    private(set) var settingsItem: NSStatusItem?

    init(open: @escaping (Metric, NSStatusBarButton) -> Void, settings: @escaping (Metric?) -> Void) {
        self.open = open
        self.settings = settings
    }

    func configure(enabled: [Metric], paused: Bool, styles: [Metric: MenuBarStyle], colors: [Metric: WidgetColor],
                   combined: Bool = false) {
        let visible = paused ? [] : enabled
        let grouped = combined && !visible.isEmpty
        for metric in separate.keys.filter({ grouped || !visible.contains($0) }) {
            if let item = separate.removeValue(forKey: metric) { NSStatusBar.system.removeStatusItem(item) }
        }
        if !grouped, let combinedItem {
            NSStatusBar.system.removeStatusItem(combinedItem.item)
            self.combinedItem = nil
        }
        widgets = widgets.filter { visible.contains($0.key) }
        let displayed = visible.map { metric in
            let widget = widgets[metric] ?? MetricWidget(metric, style: styles[metric])
            widgets[metric] = widget
            if metric == .sensors { widget.temperature = PopupUnits().temperature }
            widget.view.setColor(colors[metric] ?? .automatic)
            if let style = styles[metric], widget.view.setStyle(style) {
                widget.view.setFrameSize(widget.view.intrinsicContentSize)
            }
            return (metric, widget)
        }
        if grouped {
            if combinedItem == nil { combinedItem = CombinedStatusItem(open: open) }
            combinedItem?.configure(displayed)
        } else {
            for (metric, widget) in displayed.reversed() { configureSeparate(metric, widget) }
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

    private func configureSeparate(_ metric: Metric, _ widget: MetricWidget) {
        if separate[metric] == nil {
            let item = NSStatusBar.system.statusItem(withLength: widget.width)
            item.autosaveName = metric.rawValue
            separate[metric] = item
            if let button = item.button {
                button.addSubview(widget.view)
                widget.view.setFrameOrigin(NSPoint(x: 0, y: ((button.bounds.height - widget.view.frame.height) / 2).rounded()))
                widget.view.autoresizingMask = [.minYMargin, .maxYMargin]
                button.setAccessibilityChildren([])
                button.toolTip = metric.rawValue
                button.setAccessibilityLabel(metric.rawValue)
                button.target = self
                button.action = #selector(clicked)
                button.sendAction(on: [.leftMouseDown, .rightMouseDown])
            }
        }
        refresh(metric, widget)
    }

    func setColor(_ color: WidgetColor, for metric: Metric) {
        guard let widget = widgets[metric], widget.view.setColor(color) else { return }
        refresh(metric, widget)
    }

    func update(_ reading: MetricReading) {
        guard let widget = widgets[reading.metric], widget.update(reading) else { return }
        refresh(reading.metric, widget)
    }

    private func refresh(_ metric: Metric, _ widget: MetricWidget) {
        if let combinedItem {
            combinedItem.refresh(metric)
        } else if let item = separate[metric] {
            item.button?.setAccessibilityValue(widget.view.spokenValue)
            if item.length != widget.width { item.length = widget.width }
        }
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        guard let metric = separate.first(where: { $0.value.button === sender })?.key else { return }
        open(metric, sender)
    }

    @objc private func openSettings() { settings(nil) }
}
