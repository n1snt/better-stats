import AlertFeature
import MonitoringCore
import SwiftUI

public struct NotificationChoice: Equatable, Identifiable, Sendable {
    public let id: AlertMetric
    public let title: String
    public let setting: AlertSetting
    public let unavailableReason: String?

    public init(_ id: AlertMetric, title: String? = nil, setting: AlertSetting, unavailableReason: String? = nil) {
        self.id = id
        self.title = title ?? id.label
        self.setting = setting
        self.unavailableReason = unavailableReason
    }
}

struct ModuleNotificationSettings: View {
    let module: Metric
    let model: SettingsModel
    let send: (SettingsAction) -> Void

    var body: some View {
        if module != .clock {
            SettingsSection(title: "Notifications") {
                let choices = model.notifications[module] ?? []
                if choices.isEmpty {
                    Text(module == .bluetooth ? "No devices reporting a battery level." : "No eligible sensors available.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 8)
                }
                ForEach(choices) { row in
                    SettingsRow(title: row.title) {
                        let levels = row.id.allowedLevels
                        if levels.count > 1, row.setting.enabled || row.id == .ramSwap {
                            if levels.count == 100 || row.id == .ramSwap {
                                let binding = Binding(
                                    get: { row.setting.level }, set: { update(row, level: $0) }
                                )
                                TextField("\(row.title) threshold", value: binding, format: .number.grouping(.never))
                                    .multilineTextAlignment(.trailing).frame(width: 38)
                                    .disabled(!row.setting.enabled)
                                if let unit = row.setting.swapUnit, row.id == .ramSwap {
                                    Picker("Swap size unit", selection: Binding(get: { unit }, set: { update(row, unit: $0) })) {
                                        ForEach(SwapSizeUnit.allCases, id: \.self) { Text($0.title).tag($0) }
                                    }.labelsHidden().fixedSize().disabled(!row.setting.enabled)
                                } else { Text("%") }
                                Stepper("\(row.title) threshold", value: binding, in: row.id == .ramSwap ? SwapSizeUnit.levels : 1...100)
                                    .labelsHidden().accessibilityValue(row.id.displayLevel(row.setting.level))
                                    .disabled(!row.setting.enabled)
                            } else {
                                Picker("\(row.title) threshold", selection: Binding(
                                    get: { row.setting.level }, set: { update(row, level: $0) }
                                )) {
                                    ForEach(levels, id: \.self) { Text(row.id.displayLevel($0)).tag($0) }
                                }
                                .labelsHidden().fixedSize()
                            }
                        }
                        Toggle("\(row.title) notification", isOn: Binding(
                            get: { row.setting.enabled }, set: { update(row, enabled: $0) }
                        )).labelsHidden().toggleStyle(.switch).controlSize(.small)
                            .disabled(row.unavailableReason != nil && !row.setting.enabled)
                    }
                    if let reason = row.unavailableReason {
                        Text(reason).font(.caption).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private func update(_ row: NotificationChoice, enabled: Bool? = nil, level: Int? = nil, unit: SwapSizeUnit? = nil) {
        let setting = AlertSetting(enabled: enabled ?? row.setting.enabled, level: level ?? row.setting.level,
                                   swapUnit: unit ?? row.setting.swapUnit)
        guard row.id.allowedLevels.contains(setting.level), row.setting != setting else { return }
        switch row.id {
        case .cpuTotal, .ramUsed:
            send(.setAlertThreshold(module, percent: setting.enabled ? setting.level : nil))
        default:
            send(.setNotification(row.id, setting))
        }
    }
}
