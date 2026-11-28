import MonitoringCore
import StatsUI
import SwiftUI

private extension SettingsModel {
    func active(_ metric: Metric, _ widget: WidgetModule) -> [MenuBarStyle] {
        if let active = activeStyles[metric]?.filter(widget.styles.contains), !active.isEmpty { return active }
        if let legacy = styles[metric], widget.styles.contains(legacy) { return [legacy] }
        return [widget.defaultStyle]
    }
}

struct ModuleWidgetStrip: View {
    let module: Metric
    let model: SettingsModel
    let send: (SettingsAction) -> Void
    @State private var revision = 0

    var body: some View {
        if let widget = WidgetModule(rawValue: module.rawValue) {
            let active = model.active(module, widget)
            ScrollView(.horizontal) {
                HStack(spacing: 5) {
                    ForEach(widget.styles, id: \.self) { style in
                        let selected = active.contains(style)
                        Button {
                            if selected {
                                if active.count > 1 { send(.setActiveStyles(module, active.filter { $0 != style })) }
                            } else {
                                send(.setActiveStyles(module, active + [style]))
                            }
                        } label: {
                            WidgetPreview(module: widget, style: style, color: model.colors[module] ?? .automatic)
                                .id("\(module.rawValue).\(style.rawValue).\(revision)")
                                .fixedSize()
                                .accessibilityHidden(true)
                                .frame(minWidth: 24, minHeight: 28)
                                .padding(.horizontal, 3)
                                .background(RoundedRectangle(cornerRadius: 5)
                                    .fill(selected ? Color.accentColor.opacity(0.14) : Color.clear))
                                .overlay(RoundedRectangle(cornerRadius: 5)
                                    .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.28),
                                                  lineWidth: selected ? 1.5 : 1))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(selected && active.count == 1 ? "\(style.title) — enable another widget before removing this one." : style.title)
                        .accessibilityLabel(style.title)
                        .accessibilityValue(selected ? "Shown in menu bar" : "Not shown")
                        .accessibilityHint(selected && active.count == 1 ? "Enable another widget before removing this one." : "")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(3)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("Menu bar widgets")
            .onReceive(NotificationCenter.default.publisher(for: .modulePreferencesChanged)) { note in
                if note.object == nil || note.object as? Metric == module { revision &+= 1 }
            }
        }
    }
}

struct ModuleDisplaySettings: View {
    let module: Metric
    let model: SettingsModel
    let send: (SettingsAction) -> Void

    var body: some View {
        if let widget = WidgetModule(rawValue: module.rawValue) {
            let active = model.active(module, widget)
            let colors = WidgetColor.options(for: widget)
            SettingsSection(title: "Menu bar") {
                SettingsRow(title: "Default color") {
                    Picker("Default color", selection: Binding(
                        get: { model.colors[module] ?? .automatic }, set: { send(.setColor(module, $0)) })) {
                        ForEach(colors, id: \.self) { Text($0.title).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                }
            }
            ForEach(active, id: \.self) { style in
                SettingsSection(title: style.title) {
                    if active.count > 1, let index = active.firstIndex(of: style) {
                        SettingsRow(title: "Menu bar position") {
                            HStack(spacing: 8) {
                                Text("\(index + 1) of \(active.count)").foregroundStyle(.secondary)
                                Button { move(active, index, index - 1) } label: { Image(systemName: "chevron.left") }
                                    .disabled(index == 0).accessibilityLabel("Move \(style.title) earlier")
                                Button { move(active, index, index + 1) } label: { Image(systemName: "chevron.right") }
                                    .disabled(index + 1 == active.count).accessibilityLabel("Move \(style.title) later")
                            }
                        }
                        Divider()
                    }
                    if style != .state { WidgetInkRow(module: module, widget: widget, style: style) }
                    let cpuBars = widget == .cpu && style == .barChart
                    let trace = style == .lineChart || style == .networkChart
                    let modes: [WidgetOption] = [.perCore, .hyperthreads, .clusters, .splitValue]
                    ForEach(WidgetOption.options(for: widget, style: style).filter {
                        (!cpuBars || !modes.contains($0)) && (!trace || ($0 != .box && $0 != .frame))
                            && (style != .speed || $0 != .reverseOrder)
                            && style != .battery && style != .batteryDetails
                    }, id: \.self) { option in
                        Divider()
                        WidgetOptionRow(module: module, widget: widget, style: style, option: option)
                    }
                    if cpuBars { Divider(); CPUBarRows() }
                    if trace { ChartWidgetSettings(module: module, widget: widget, style: style) }
                    if style == .speed { SpeedWidgetSettings(module: module, widget: widget) }
                    if style == .battery || style == .batteryDetails { BatteryAppearanceSettings(style: style) }
                    if module == .ram && style == .text { Divider(); RAMTextFormatRow() }
                    if style == .state {
                        Text(module == .ram ? "The dot follows memory pressure." : "The dot follows connection status.")
                            .foregroundStyle(.secondary).padding(.vertical, 8)
                    }
                }
                .id("\(module.rawValue).\(style.rawValue)")
            }
            if !module.popupSegments.isEmpty, !Set(active).isDisjoint(with: [.barChart, .pieChart, .tachometer]) {
                SettingsSection(title: "Usage breakdown colors") {
                    ForEach(module.popupSegments, id: \.key) { segment in
                        BreakdownInkRow(module: module, title: segment.title, key: "\(module.rawValue)_\(segment.key)",
                                        initial: segment.color)
                    }
                }
            }
        }
    }

    private func move(_ active: [MenuBarStyle], _ from: Int, _ to: Int) {
        guard active.indices.contains(to) else { return }
        var order = active
        order.swapAt(from, to)
        send(.setActiveStyles(module, order))
    }
}

private struct WidgetOptionRow: View {
    let module: Metric
    let option: WidgetOption
    @AppStorage private var value: Bool

    init(module: Metric, widget: WidgetModule, style: MenuBarStyle, option: WidgetOption) {
        self.module = module
        self.option = option
        _value = AppStorage(wrappedValue: option.initialValue(for: widget, style: style), option.key(for: widget, style: style))
    }

    var body: some View {
        SettingsRow(title: option.title) {
            Toggle(option.title, isOn: Binding(get: { value }, set: {
                value = $0
                NotificationCenter.default.post(name: .modulePreferencesChanged, object: module)
            }))
            .labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}

private struct WidgetInkRow: View {
    let module: Metric
    let widget: WidgetModule
    @AppStorage private var ink: String

    init(module: Metric, widget: WidgetModule, style: MenuBarStyle) {
        self.module = module
        self.widget = widget
        _ink = AppStorage(wrappedValue: "", WidgetColor.overrideKey(module: widget, style: style))
    }

    var body: some View {
        SettingsRow(title: "Color") {
            Picker("Widget color", selection: Binding(get: { ink }, set: {
                ink = $0
                NotificationCenter.default.post(name: .modulePreferencesChanged, object: module)
            })) {
                Text("Use default").tag("")
                ForEach(WidgetColor.options(for: widget), id: \.self) { Text($0.title).tag($0.rawValue) }
            }.labelsHidden().fixedSize()
        }
    }
}

private struct CPUBarRows: View {
    private enum Mode: String { case total = "Total", cores = "Individual cores", clusters = "Core clusters", split = "System and user" }
    @AppStorage(WidgetOption.perCore.key(for: .cpu, style: .barChart)) private var perCore = false
    @AppStorage(WidgetOption.hyperthreads.key(for: .cpu, style: .barChart)) private var threads = false
    @AppStorage(WidgetOption.clusters.key(for: .cpu, style: .barChart)) private var clusters = false
    @AppStorage(WidgetOption.splitValue.key(for: .cpu, style: .barChart)) private var split = false
    private var mode: Mode { perCore ? .cores : clusters ? .clusters : split ? .split : .total }

    var body: some View {
        SettingsRow(title: "Show usage by") {
            Picker("Show usage by", selection: Binding(get: { mode }, set: { selection in
                perCore = selection == .cores
                if !perCore { threads = false }
                clusters = selection == .clusters
                split = selection == .split
                NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.cpu)
            })) {
                Text(Mode.total.rawValue).tag(Mode.total)
                Text(Mode.cores.rawValue).tag(Mode.cores)
                #if arch(arm64)
                Text(Mode.clusters.rawValue).tag(Mode.clusters)
                #else
                if clusters { Text("Core clusters (unavailable)").tag(Mode.clusters) }
                #endif
                Text(Mode.split.rawValue).tag(Mode.split)
            }.labelsHidden().fixedSize()
        }
        if perCore && Self.hasThreads {
            Divider()
            WidgetOptionRow(module: .cpu, widget: .cpu, style: .barChart, option: .hyperthreads)
        }
        if mode == .clusters {
            ForEach(WidgetCPUCluster.allCases, id: \.self) { cluster in
                Divider()
                BreakdownInkRow(module: .cpu, title: cluster.rawValue.capitalized, key: cluster.colorKey,
                                initial: cluster == .efficiency ? .teal : cluster == .performance ? .indigo : .orange)
            }
        }
    }

    private static let hasThreads: Bool = {
        func count(_ name: String) -> Int32? {
            var count: Int32 = 0, size = MemoryLayout<Int32>.size
            return sysctlbyname(name, &count, &size, nil, 0) == 0 && count > 0 ? count : nil
        }
        guard let logical = count("hw.logicalcpu"), let physical = count("hw.physicalcpu") else { return false }
        return logical > physical
    }()
}

private struct BreakdownInkRow: View {
    let module: Metric
    let title: String
    @AppStorage private var color: PopupPreferences.Color

    init(module: Metric, title: String, key: String, initial: PopupPreferences.Color) {
        self.module = module
        self.title = title
        _color = AppStorage(wrappedValue: initial, key)
    }

    var body: some View {
        SettingsRow(title: title) {
            Picker(title, selection: Binding(get: { color }, set: {
                color = $0
                NotificationCenter.default.post(name: .modulePreferencesChanged, object: module)
            })) {
                ForEach(PopupPreferences.Color.allCases, id: \.self) { Text($0.title).tag($0) }
            }.labelsHidden().fixedSize()
        }
    }
}

private struct RAMTextFormatRow: View {
    @AppStorage(RAMWidgetText.key) private var stored = RAMWidgetText.defaultFormat
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            SettingsRow(title: "Text format") {
                TextField("Text format", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 280)
                    .onSubmit(commit)
            }
            Text("Use fields such as $mem.used, $mem.total, $swap.used and $pressure.value.")
                .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            if !RAMWidgetText.isValid(draft) {
                Text("Use one line of up to 256 bytes.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .onAppear { draft = stored }
        .onChange(of: stored) { draft = $0 }
        .onDisappear(perform: commit)
    }

    private func commit() {
        guard draft != stored, RAMWidgetText.isValid(draft) else { return }
        stored = draft
        NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.ram)
    }
}
