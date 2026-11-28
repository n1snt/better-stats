import CoreBluetooth
import MonitoringCore
import SwiftUI

public struct BluetoothModuleSettings: View {
    @ObservedObject private var inventory = BluetoothInventory.shared
    @StateObject private var access = BluetoothAccess()
    @AppStorage("Bluetooth_state") private var enabled = false
    @AppStorage("pause") private var paused = false
    @AppStorage(BluetoothLE.enabledKey) private var useLE = false
    public init() {}

    public var body: some View {
        SettingsSection(title: "Connected devices") {
            if !enabled {
                message("Enable Bluetooth monitoring to show connected devices.")
            } else if access.status == .notDetermined {
                SettingsRow(title: "Bluetooth access") {
                    Button("Allow access…") { access.request() }
                }
                message("Allow Better Stats to read battery levels from connected devices.")
            } else if access.status != .allowedAlways {
                message("Bluetooth access is unavailable. Check Privacy & Security in System Settings.")
            } else if inventory.devices.isEmpty {
                message("No connected Bluetooth devices.")
            } else {
                ForEach(inventory.devices) { device in
                    BluetoothSelectionRow(device)
                }
            }
        }
        .onAppear { access.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in access.refresh() }
        SettingsSection(title: "Bluetooth LE Battery Service") {
            SettingsRow(title: "Read connected LE batteries") {
                Toggle("Read connected LE batteries", isOn: Binding(get: { useLE }, set: { enabled in
                    BluetoothLE.activation.active = enabled
                    useLE = enabled
                }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
                    .disabled(!enabled || access.status != .allowedAlways)
            }
            if useLE && enabled && access.status == .allowedAlways {
                Divider()
                if paused {
                    message("Resume monitoring to read LE batteries.")
                } else {
                    switch inventory.leStatus {
                    case .inactive:
                        SettingsRow(title: "Connected batteries") {
                            Button("Start reading") {
                                BluetoothLE.activation.active = true
                                NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.bluetooth)
                            }.help("Start reading for this app session without scanning nearby devices.")
                        }
                        message("After relaunch, LE access waits for you to start reading.")
                    case .searching: message("Searching for battery devices for up to eight seconds…")
                    case .unavailable(let text): message(text)
                    case .ready(let text):
                        message(text)
                        SettingsRow(title: "Nearby search · 8 seconds") {
                            Button("Find devices") { NotificationCenter.default.post(name: BluetoothLE.discover, object: nil) }
                            .help("Checks connected devices first. If none advertise the Battery Service to macOS, searches nearby for eight seconds. Does not pair devices.")
                        }
                    }
                }
            }
        }
        .onChange(of: useLE) { _ in NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.bluetooth) }
    }

    private func message(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 7)
    }
}

private struct BluetoothSelectionRow: View {
    let device: BluetoothIdentity
    @AppStorage private var selected: Bool
    init(_ device: BluetoothIdentity) {
        self.device = device
        _selected = AppStorage(wrappedValue: false, device.selectionKey)
    }
    var body: some View {
        SettingsRow(title: device.name) {
            Toggle("Show \(device.name) in menu bar", isOn: $selected)
                .labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
        .onChange(of: selected) { _ in NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.bluetooth) }
    }
}

@MainActor private final class BluetoothAccess: NSObject, ObservableObject, CBCentralManagerDelegate {
    @Published private(set) var status = CBManager.authorization
    private var manager: CBCentralManager?

    func refresh() { status = CBManager.authorization }
    func request() {
        guard status == .notDetermined, Bundle.main.bundleURL.pathExtension == "app" else { return }
        manager = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor in
            refresh()
            if status != .notDetermined { manager = nil }
        }
    }
}
