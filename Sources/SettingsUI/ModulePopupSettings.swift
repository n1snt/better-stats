import MonitoringCore
import SwiftUI

struct ModulePopupSettings: View {
    let module: Metric
    @State private var prefs: PopupPreferences

    init(module: Metric) {
        self.module = module
        _prefs = State(initialValue: PopupPreferences(module))
    }

    var body: some View {
        Group {
            SettingsSection(title: "Popup") {
                PopupShortcutRow(module: module)
                Divider()
                toggle("Open pinned", "popup_openPinned", prefs.openPinned)
            }
            PopupSectionVisibilitySettings(module: module)
            if module.hasPopupChart {
                SettingsSection(title: "History chart") {
                    SettingsRow(title: "Chart history") {
                        Picker("Chart history", selection: binding(module.popupHistoryKey, prefs.capacity)) {
                            ForEach(Array(Set(PopupPreferences.historySizes + [prefs.capacity])).sorted(), id: \.self) {
                                Text("\($0) samples").tag($0)
                            }
                        }.labelsHidden().fixedSize()
                    }
                    Divider()
                    colorRow(module.hasTwoPopupCharts ? (module == .network ? "Download color" : "Read color") : "Chart color",
                             module.popupColorKey, prefs.color)
                    if module.hasTwoPopupCharts {
                        Divider()
                        colorRow(module == .network ? "Upload color" : "Write color", module.popupSecondaryColorKey, prefs.secondaryColor)
                        Divider()
                        toggle("Reverse chart order", "reverseOrder", prefs.reverseOrder)
                    }
                    if module != .sensors {
                        Divider()
                        SettingsRow(title: "Chart scale") {
                            Picker("Chart scale", selection: binding(module.popupScaleKey, prefs.scale.rawValue)) {
                                ForEach(PopupPreferences.Scale.allCases.filter { !module.hasTwoPopupCharts || $0 != .none }, id: \.self) {
                                    Text($0 == .none ? "Default" : $0.rawValue.capitalized).tag($0.rawValue)
                                }
                            }.labelsHidden().fixedSize()
                        }
                        if prefs.scale == .fixed {
                            Divider()
                            SettingsRow(title: "Scale maximum") {
                                if module.hasTwoPopupCharts {
                                    TextField("Scale maximum", value: binding("chartFixedScale", prefs.fixedRate, valid: { $0 > 0 }), format: .number)
                                        .frame(width: 64)
                                    Picker("Rate unit", selection: binding("chartFixedScaleSize", prefs.rateUnit.rawValue)) {
                                        ForEach(PopupPreferences.RateUnit.allCases, id: \.self) { Text($0.label).tag($0.rawValue) }
                                    }.labelsHidden().fixedSize()
                                } else {
                                    Stepper("\(prefs.fixedPercent)%", value: binding("lineChartFixedScale", prefs.fixedPercent), in: 1...100)
                                        .fixedSize()
                                }
                            }
                        }
                    }
                }
            }
            if !module.popupSegments.isEmpty {
                SettingsSection(title: "Usage breakdown") {
                    ForEach(Array(module.popupSegments.enumerated()), id: \.element.key) { i, item in
                        colorRow("\(item.title) color", item.key, prefs.breakdownColors[i])
                        Divider()
                    }
                    colorRow(module == .cpu ? "Idle color" : "Free color", module == .cpu ? "idleColor" : "freeColor", prefs.remainingColor)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            prefs = PopupPreferences(module)
        }
    }

    private func binding<T>(_ key: String, _ value: T, valid: @escaping (T) -> Bool = { _ in true }) -> Binding<T> {
        Binding(get: { value }, set: { newValue in
            guard valid(newValue) else { return }
            UserDefaults.standard.set(newValue, forKey: "\(module.rawValue)_\(key)")
            prefs = PopupPreferences(module)
            NotificationCenter.default.post(name: .modulePreferencesChanged, object: module)
        })
    }

    private func toggle(_ title: String, _ key: String, _ value: Bool) -> some View {
        SettingsRow(title: title) {
            Toggle(title, isOn: binding(key, value)).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }

    private func colorRow(_ title: String, _ key: String, _ value: PopupPreferences.Color) -> some View {
        SettingsRow(title: title) {
            Picker(title, selection: binding(key, value.rawValue)) {
                ForEach(PopupPreferences.Color.allCases, id: \.self) {
                    Text($0.title).tag($0.rawValue)
                }
            }.labelsHidden().fixedSize()
        }
    }
}
