import MonitoringCore
import StatsUI
import SwiftUI

struct BatteryAppearanceSettings: View {
    typealias Options = BatteryWidgetOptions
    let icon: Bool
    @AppStorage private var info: Options.Info
    @AppStorage(Options.Key.hideWhenFull.rawValue) private var hideWhenFull = true
    @AppStorage(Options.Key.color.rawValue) private var colorize = false
    @AppStorage(Options.Key.xl.rawValue) private var xl = false
    @AppStorage(Options.Key.chargerInside.rawValue) private var chargerInside = true

    init(style: MenuBarStyle) {
        icon = style == .battery
        _info = AppStorage(wrappedValue: Options.legacyInfo(style, in: .standard),
                           (style == .battery ? Options.Key.additional : .mode).rawValue)
    }

    var body: some View {
        Divider()
        let title = icon ? "Additional information" : "Details"
        SettingsRow(title: title) {
            Picker(title, selection: notifying($info)) {
                ForEach(icon ? Options.Info.allCases : Options.Info.details, id: \.self) { Text($0.title).tag($0) }
            }.labelsHidden().fixedSize()
        }
        if icon {
            toggle("Hide additional information when full", $hideWhenFull).disabled(info == .none || info == .innerPercentage)
            toggle("Colorize charge level", $colorize)
            toggle("XL size", $xl)
            toggle("Charger state inside the battery", $chargerInside)
        }
    }

    private func toggle(_ title: String, _ value: Binding<Bool>) -> some View {
        Group {
            Divider()
            SettingsRow(title: title) {
                Toggle(title, isOn: notifying(value)).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
        }
    }

    private func notifying<T>(_ binding: Binding<T>) -> Binding<T> {
        Binding(get: { binding.wrappedValue }, set: {
            binding.wrappedValue = $0
            NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.battery)
        })
    }
}
