import MonitoringCore
import StatsUI
import SwiftUI

struct ChartWidgetSettings: View {
    let module: Metric
    let style: MenuBarStyle
    @AppStorage private var box: Bool
    @AppStorage private var frame: Bool
    @AppStorage private var count: Int
    @AppStorage private var scale: ChartWidgetOptions.Scale

    init(module: Metric, widget: WidgetModule, style: MenuBarStyle) {
        self.module = module
        self.style = style
        _box = AppStorage(wrappedValue: style == .lineChart, WidgetOption.box.key(for: widget, style: style))
        _frame = AppStorage(wrappedValue: false, WidgetOption.frame.key(for: widget, style: style))
        _count = AppStorage(wrappedValue: 60, ChartWidgetOptions.Key.historyCount.key(widget, style))
        _scale = AppStorage(wrappedValue: style == .lineChart ? .none : .linear, ChartWidgetOptions.Key.scale.key(widget, style))
    }

    private enum Background: String, CaseIterable { case none, frame, box }

    var body: some View {
        Divider()
        SettingsRow(title: "Background") {
            Picker("Chart background", selection: Binding<Background>(get: {
                frame ? .frame : box ? .box : .none
            }, set: {
                box = $0 == .box
                frame = $0 == .frame
                notify()
            })) {
                ForEach(Background.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }.labelsHidden().fixedSize()
        }
        Divider()
        SettingsRow(title: "Chart history") {
            Picker("Chart history", selection: Binding(get: { count }, set: { count = $0; notify() })) {
                ForEach(ChartWidgetOptions.counts, id: \.self) { Text("\($0) samples").tag($0) }
            }.labelsHidden().fixedSize()
        }
        Divider()
        SettingsRow(title: "Scaling") {
            Picker("Scaling", selection: Binding(get: { scale }, set: { scale = $0; notify() })) {
                ForEach(ChartWidgetOptions.Scale.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }.labelsHidden().fixedSize()
        }
        if style == .networkChart, let widget = WidgetModule(rawValue: module.rawValue) {
            Divider()
            DirectionColorRow(title: module == .disk ? "Write color" : "Upload color",
                              key: ChartWidgetOptions.Key.uploadColor.key(widget, style), notify: notify)
            Divider()
            DirectionColorRow(title: module == .disk ? "Read color" : "Download color",
                              key: ChartWidgetOptions.Key.downloadColor.key(widget, style), notify: notify)
        }
    }

    private func notify() { NotificationCenter.default.post(name: .modulePreferencesChanged, object: module) }
}

private struct DirectionColorRow: View {
    let title: String
    let notify: () -> Void
    @AppStorage private var ink: WidgetColor

    init(title: String, key: String, notify: @escaping () -> Void) {
        self.title = title
        self.notify = notify
        _ink = AppStorage(wrappedValue: .automatic, key)
    }

    var body: some View {
        SettingsRow(title: title) {
            Picker(title, selection: Binding(get: { ink }, set: { ink = $0; notify() })) {
                ForEach(ChartWidgetOptions.directionColors, id: \.self) { Text($0.title).tag($0) }
            }.labelsHidden().fixedSize()
        }
    }
}
