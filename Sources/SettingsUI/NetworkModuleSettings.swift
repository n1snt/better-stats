import MonitoringCore
import SwiftUI

struct NetworkModuleSettings: View {
    private typealias Key = NetworkPreferences.Key
    @AppStorage(Key.accounting) private var accounting = NetworkAccounting.interface
    @AppStorage(Key.base) private var base = NetworkSpeedBase.byte
    @AppStorage(Key.unit) private var unit = NetworkSpeedUnit.auto
    @AppStorage(Key.reset) private var reset = NetworkResetPeriod.never
    @AppStorage(Key.publicIP) private var publicIP = false
    @AppStorage(Key.refresh) private var refresh = PublicIPRefresh.never
    @AppStorage(Key.thresholdOn) private var thresholdOn = false
    @AppStorage(Key.threshold) private var threshold = 1
    @AppStorage(Key.thresholdUnit) private var thresholdUnit = NetworkThresholdUnit.MB
    @AppStorage(Key.mode) private var mode = NetworkProbeMode.icmp
    @AppStorage(Key.icmp) private var icmp = ""
    @AppStorage(Key.http) private var http = ""
    @AppStorage(Key.interval) private var interval = SampleInterval.one
    @AppStorage(Key.vpn) private var vpn = false
    @AppStorage(Key.text) private var template = "$addr.public - $status"
    @State private var host = ""
    @State private var textDraft = ""

    var body: some View {
        SettingsSection(title: "Bandwidth") {
            choices("Reader type", $accounting) { $0 == .interface ? "Interface based" : "Process based" }
            Divider()
            choices("Base", $base) { $0 == .byte ? "Byte" : "Bit" }
            Divider()
            choices("Units", $unit) { $0 == .auto ? "Automatic" : String($0.rawValue.prefix(1)) + (base == .bit ? "b/s" : "B/s") }
            Divider()
            choices("Reset data usage", $reset) { $0.rawValue }
            Divider()
            Toggle("Adjust bandwidth on VPN connections", isOn: notifying($vpn))
                .toggleStyle(.switch).frame(minHeight: 36)
        }
        SettingsSection(title: "Menu bar activity") {
            Toggle("Widget activation threshold", isOn: notifying($thresholdOn))
                .toggleStyle(.switch).frame(minHeight: 36)
            if thresholdOn {
                Divider()
                SettingsRow(title: "Minimum activity") {
                    Stepper("\(threshold)", value: notifying($threshold), in: 1...1024)
                        .fixedSize()
                    Picker("Threshold units", selection: notifying($thresholdUnit)) {
                        ForEach(NetworkThresholdUnit.allCases, id: \.self) { Text(($0 == .byte ? "B" : $0.rawValue) + "/s").tag($0) }
                    }.labelsHidden().fixedSize()
                }
            }
        }
        SettingsSection(title: "Public IP") {
            Toggle("Look up public IP with ip.mac-stats.com", isOn: notifying($publicIP))
                .toggleStyle(.switch).frame(minHeight: 36)
            if publicIP {
                Divider()
                choices("Auto-refresh public IP address", $refresh) {
                    $0.hours.map { $0 == 1 ? "Every hour" : "Every \($0) hours" } ?? "Never"
                }
            }
        }
        SettingsSection(title: "Connectivity") {
            choices("Reader type", $mode) { $0.rawValue.uppercased() }
            Divider()
            SettingsRow(title: "Connectivity host") {
                TextField("Leave empty to disable", text: $host, onCommit: commitHost)
                    .frame(maxWidth: 240)
                    .accessibilityLabel("Connectivity host")
                    .help("Press Return to apply the host. Leave empty to stop checking.")
            }
            Divider()
            choices("Update interval", $interval) { "\($0.rawValue) sec" }
        }
        .onAppear { host = savedHost }
        .onChange(of: mode) { _ in host = savedHost }
        .onChange(of: savedHost) { host = $0 }
        if NetworkPreferences().textWidgetEnabled {
            SettingsSection(title: "Text widget") {
                TextField("Text widget value", text: $textDraft, onCommit: {
                    if NetworkPreferences.validates(key: Key.text, value: textDraft) == true { notifying($template).wrappedValue = textDraft }
                })
                    .frame(minHeight: 36)
                    .help("Use $addr.public, $addr.private, $status, $upload, $download, $wifi.ssid or $interface.BSDName.")
            }
            .onAppear { textDraft = template }
            .onChange(of: template) { textDraft = $0 }
        }
    }

    private var savedHost: String { mode == .icmp ? icmp : http }
    private func commitHost() {
        let value = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard NetworkPreferences.validates(key: mode == .icmp ? Key.icmp : Key.http, value: value) == true else { return }
        if mode == .icmp { notifying($icmp).wrappedValue = value } else { notifying($http).wrappedValue = value }
        host = value
    }
    private func notifying<T>(_ binding: Binding<T>) -> Binding<T> {
        Binding(get: { binding.wrappedValue }, set: {
            binding.wrappedValue = $0
            NotificationCenter.default.post(name: NetworkPreferences.changed, object: Metric.network)
        })
    }
    private func choices<T: Hashable & CaseIterable>(_ title: String, _ binding: Binding<T>,
                                                      label: @escaping (T) -> String) -> some View {
        SettingsRow(title: title) {
            Picker(title, selection: notifying(binding)) {
                ForEach(Array(T.allCases), id: \.self) { Text(label($0)).tag($0) }
            }.labelsHidden().fixedSize()
        }
    }
}
