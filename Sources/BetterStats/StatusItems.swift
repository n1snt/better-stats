import AppKit
import MonitoringCore
import SettingsUI
import StatsUI

@MainActor
final class StatusItems: NSObject {
    private let open: (Metric, NSStatusBarButton) -> Void
    private let settings: (SettingsPage) -> Void
    private let defaults: UserDefaults
    private let overview: (Metric, MetricReading?, MetricWidget?) -> CombinedSummaryReading
    private struct Slot: Hashable {
        let metric: Metric
        // AppKit inserts new status items on the left. Number from the right so adding a style keeps their order.
        let fromRight: Int
    }
    private var widgets: [Metric: [MetricWidget]] = [:]
    private var lastReading: [Metric: MetricReading] = [:]
    private var separate: [Slot: NSStatusItem] = [:]
    private(set) var combinedItem: CombinedStatusItem?
    private(set) var settingsItem: NSStatusItem?

    init(defaults: UserDefaults = .standard,
         overview: @escaping (Metric, MetricReading?, MetricWidget?) -> CombinedSummaryReading = { _, reading, widget in
             CombinedSummaryReading(reading, widget: widget, history: nil)
         },
         open: @escaping (Metric, NSStatusBarButton) -> Void, settings: @escaping (SettingsPage) -> Void) {
        self.defaults = defaults
        self.overview = overview
        self.open = open
        self.settings = settings
    }

    func anchor(for metric: Metric) -> NSStatusBarButton? {
        guard let active = widgets[metric], !active.isEmpty else { return nil }
        return combinedItem?.item.button ?? separate[Slot(metric: metric, fromRight: active.count - 1)]?.button
    }

    func configure(enabled: [Metric], paused: Bool, styles: [Metric: MenuBarStyle], colors: [Metric: WidgetColor],
                   combined: Bool = false, activeStyles: [Metric: [MenuBarStyle]] = [:]) {
        let visible = paused ? [] : enabled
        var displayed: [(slot: Slot, widget: MetricWidget, label: String)] = []
        widgets = widgets.filter { visible.contains($0.key) }
        lastReading = lastReading.filter { visible.contains($0.key) }
        for metric in visible {
            let module = metric.widgetModule
            let fallback = styles[metric].flatMap { module.styles.contains($0) ? $0 : nil } ?? module.defaultStyle
            var seen = Set<MenuBarStyle>()
            let chosen = (activeStyles[metric] ?? [fallback]).filter { module.styles.contains($0) && seen.insert($0).inserted }
            let temperature = metric == .sensors ? PopupUnits().temperature : nil
            let previous = widgets[metric] ?? []
            widgets[metric] = chosen.enumerated().map { index, style in
                let existing = previous.first { $0.view.style == style }
                let widget = existing ?? MetricWidget(metric, style: style)
                if existing != nil { widget.view.reloadAppearance() }
                if metric == .sensors { widget.fanPercentage = UserDefaults.standard.string(forKey: "Sensors_fanValue") != "rpm" }
                if metric == .network { widget.networkOptions = NetworkPreferences() }
                if metric == .disk { widget.diskRateFormat = DiskRateFormat() }
                if let temperature { widget.temperature = temperature }
                widget.view.setColor(colors[metric] ?? .automatic)
                if existing == nil, let reading = lastReading[metric] { widget.update(reading) }
                let size = widget.view.intrinsicContentSize
                if widget.view.frame.size != size { widget.view.setFrameSize(size) }
                let label = chosen.count > 1 ? "\(metric.rawValue): \(style.title)" : metric.rawValue
                displayed.append((Slot(metric: metric, fromRight: chosen.count - 1 - index), widget, label))
                return widget
            }
        }
        let grouped = combined && !displayed.isEmpty
        for slot in separate.keys.filter({ grouped || $0.fromRight >= (widgets[$0.metric]?.count ?? 0) }) {
            if let item = separate.removeValue(forKey: slot) { NSStatusBar.system.removeStatusItem(item) }
        }
        if !grouped, let combinedItem {
            combinedItem.closeSummary()
            NSStatusBar.system.removeStatusItem(combinedItem.item)
            self.combinedItem = nil
        }
        if grouped {
            if combinedItem == nil {
                combinedItem = CombinedStatusItem(defaults: defaults, open: open, settings: { [settings] in settings(.general) }) { [weak self, overview] metric in
                    overview(metric, self?.lastReading[metric], self?.widgets[metric]?.first)
                }
            }
            combinedItem?.configure(displayed.map { ($0.slot.metric, $0.widget, $0.label) }, enabled: visible)
        } else {
            for (slot, widget, label) in displayed.reversed() { configureSeparate(slot, widget, label: label) }
        }
        if displayed.isEmpty, settingsItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = NSImage(systemSymbolName: "gauge", accessibilityDescription: "Better Stats settings")
            item.button?.target = self
            item.button?.action = #selector(openSettings)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            settingsItem = item
        } else if !displayed.isEmpty, let settingsItem {
            NSStatusBar.system.removeStatusItem(settingsItem)
            self.settingsItem = nil
        }
    }

    private func configureSeparate(_ slot: Slot, _ widget: MetricWidget, label: String) {
        let item = separate[slot] ?? NSStatusBar.system.statusItem(withLength: widget.width)
        if separate[slot] == nil {
            item.autosaveName = slot.fromRight == 0 ? slot.metric.rawValue : "\(slot.metric.rawValue)_\(slot.fromRight)"
            separate[slot] = item
            item.button?.setAccessibilityChildren([])
            item.button?.target = self
            item.button?.action = #selector(clicked)
            item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        }
        guard let button = item.button else { return }
        if widget.view.superview !== button {
            button.subviews.compactMap { $0 as? MenuBarWidget }.forEach { $0.removeFromSuperview() }
            button.addSubview(widget.view)
            widget.view.setFrameOrigin(NSPoint(x: 0, y: ((button.bounds.height - widget.view.frame.height) / 2).rounded()))
            widget.view.autoresizingMask = [.minYMargin, .maxYMargin]
        }
        button.toolTip = label
        button.setAccessibilityLabel(label)
        refresh(item, widget)
    }

    func setColor(_ color: WidgetColor, for metric: Metric) {
        refreshChanged(metric) { $0.view.setColor(color) }
        combinedItem?.updateSummary(metric)
    }

    func refreshAppearance(for metric: Metric) {
        refreshChanged(metric) { widget in
            guard widget.view.reloadAppearance() else { return false }
            widget.view.setFrameSize(widget.view.intrinsicContentSize)
            return true
        }
        combinedItem?.updateSummary(metric)
    }

    func update(_ reading: MetricReading, networkConnected: Bool? = nil) {
        guard widgets[reading.metric] != nil else { return }
        lastReading[reading.metric] = reading
        refreshChanged(reading.metric) { widget in
            if reading.metric == .network { widget.networkConnected = networkConnected }
            return widget.update(reading)
        }
        combinedItem?.updateSummary(reading.metric)
    }

    private func refreshChanged(_ metric: Metric, update: (MetricWidget) -> Bool) {
        guard let active = widgets[metric] else { return }
        var changed = false
        for (index, widget) in active.enumerated() where update(widget) {
            changed = true
            if let item = separate[Slot(metric: metric, fromRight: active.count - 1 - index)] { refresh(item, widget) }
        }
        if changed { combinedItem?.refresh(metric) }
    }

    private func refresh(_ item: NSStatusItem, _ widget: MetricWidget) {
        item.button?.setAccessibilityValue(widget.view.spokenValue)
        if item.length != widget.width { item.length = widget.width }
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        guard let slot = separate.first(where: { $0.value.button === sender })?.key else { return }
        open(slot.metric, sender)
    }

    @objc private func openSettings() { settings(.dashboard) }
}
