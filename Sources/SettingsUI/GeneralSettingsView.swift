import AppKit
import SwiftUI

public struct GeneralSettingsView: View {
    private let model: GeneralSettingsModel
    private let send: (GeneralSettingsAction) -> Void

    public init(model: SettingsModel, send: @escaping (SettingsAction) -> Void) {
        self.model = model.general
        self.send = { send(.general($0)) }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 4) {
                    if let icon = NSApplication.shared.applicationIconImage {
                        Image(nsImage: icon)
                            .resizable().frame(width: 76, height: 76).accessibilityHidden(true)
                    }
                    Text("Better Stats")
                        .font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                    Text(version.map { "Version \($0)" } ?? "Version unavailable")
                        .foregroundStyle(.secondary).textSelection(.enabled)
                    Button("Check for Update") { send(.checkForUpdate) }
                        .disabled(model.release == .checking).padding(.top, 4)
                    Text(model.release.message)
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    if case .available = model.release {
                        Button("Open Release") { send(.openRelease) }
                    }
                }
                .frame(maxWidth: .infinity)
                SettingsSection(title: "Application") {
                    SettingsRow(title: "Check for updates") {
                        Picker("Check for updates", selection: binding(model.interval, GeneralSettingsAction.interval)) {
                            ForEach(UpdateInterval.allCases, id: \.self) { Text($0.title).tag($0) }
                        }.labelsHidden().fixedSize()
                    }
                    Divider()
                    SettingsRow(title: "Temperature") {
                        Picker("Temperature", selection: binding(model.temperature, GeneralSettingsAction.temperature)) {
                            ForEach(TemperatureChoice.allCases, id: \.self) { choice in
                                Text(choice.title).tag(choice)
                                    .accessibilityLabel(choice == .system ? "System" : choice.rawValue.capitalized)
                            }
                        }.pickerStyle(.segmented).labelsHidden().fixedSize()
                    }
                    Divider()
                    toggle("Show icon in Dock", model.dockIcon, GeneralSettingsAction.dockIcon)
                    Divider()
                    loginRow
                    Divider()
                    toggle("Combined modules", model.combinedModules, GeneralSettingsAction.combinedModules)
                }
                if model.combinedModules { CombinedModuleSettings() }
                SettingsSection(title: "Settings backup") {
                    SettingsRow(title: "Export settings") { Button("Export…") { send(.export) } }
                    Divider()
                    SettingsRow(title: "Import settings") { Button("Import…") { send(.importSettings) } }
                    Divider()
                    SettingsRow(title: "Reset settings") { Button("Reset…") { send(.reset) } }
                }
                StressTestSection()
            }
            .frame(maxWidth: 640)
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 20)
            .frame(maxWidth: .infinity)
        }
        .onAppear { send(.refreshLogin) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            send(.refreshLogin)
        }
    }

    @ViewBuilder private var loginRow: some View {
        switch model.login {
        case .on, .off, .needsApproval:
            toggle("Start at login", model.login != .off, GeneralSettingsAction.login)
            if model.login == .needsApproval {
                SettingsRow(title: "Approval required") {
                    Button("Open Login Items…") { send(.openLoginSettings) }
                }
            }
        case .unavailable, .unsupported:
            SettingsRow(title: "Start at login") {
                Text(model.login == .unsupported ? "Requires macOS 13 or later" : "Login item unavailable")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func binding<Value>(_ value: Value, _ action: @escaping (Value) -> GeneralSettingsAction) -> Binding<Value> {
        Binding(get: { value }, set: { send(action($0)) })
    }

    private func toggle(_ title: String, _ value: Bool, _ action: @escaping (Bool) -> GeneralSettingsAction) -> some View {
        SettingsRow(title: title) {
            Toggle(title, isOn: binding(value, action)).toggleStyle(.switch).labelsHidden()
        }
    }
}
