import MonitoringCore
import SwiftUI

public struct DiskModuleSettings: View {
    @AppStorage(DiskSetting.volume.rawValue) private var selected = ""
    @AppStorage(DiskSetting.removable.rawValue) private var removable = false
    @AppStorage(DiskSetting.smart.rawValue) private var smart = true
    @AppStorage(DiskSetting.ataSMART.rawValue) private var ata = false
    @AppStorage(DiskSetting.smartInterval.rawValue) private var interval = 30
    @AppStorage(DiskSetting.processes.rawValue) private var processes = 5
    @AppStorage(DiskSetting.text.rawValue) private var template = "$capacity.free/$capacity.total"
    @AppStorage(DiskSetting.base.rawValue) private var base = NetworkSpeedBase.byte
    @AppStorage(DiskSetting.unit.rawValue) private var unit = NetworkSpeedUnit.auto
    @State private var volumes: [DiskVolume] = []
    @State private var generation = 0
    private var visible: [DiskVolume] { volumes.filter { !$0.removable || removable } }

    public init() {}
    public var body: some View {
        SettingsSection(title: "Volumes") {
            SettingsRow(title: "Disk to show") {
                Picker("Disk to show", selection: $selected) {
                    Text("Startup volume").tag("")
                    if !selected.isEmpty, !visible.contains(where: { $0.id == selected || $0.name == selected }) {
                        Text("Unavailable volume").tag(selected)
                    }
                    ForEach(visible) { volume in
                        let matches = visible.filter { $0.name == volume.name }
                        let legacy = selected == volume.name && matches.first?.id == volume.id
                        Text(matches.count > 1 ? "\(volume.name) (\(volume.bsd))" : volume.name)
                            .tag(legacy ? volume.name : volume.id)
                    }
                }.labelsHidden().frame(maxWidth: 280)
            }
            Divider()
            toggle("Show removable disks", $removable)
        }
        .task(id: generation) {
            let found = await Task.detached(priority: .utility) { DiskVolume.discover() ?? [] }.value
            if !Task.isCancelled { volumes = found }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification),
                   NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didRenameVolumeNotification))) { _ in generation += 1 }
        .onChange(of: selected) { _ in changed() }
        .onChange(of: removable) { _ in changed() }
        SettingsSection(title: "Top processes") {
            SettingsRow(title: "Number of top processes") {
                Picker("Number of top processes", selection: $processes) {
                    ForEach([0, 3, 5, 8, 10, 15], id: \.self) { Text("\($0)").tag($0) }
                }.labelsHidden().fixedSize()
            }
        }
        SettingsSection(title: "Disk activity") {
            SettingsRow(title: "Base") {
                Picker("Disk speed base", selection: $base) {
                    Text("Byte").tag(NetworkSpeedBase.byte)
                    Text("Bit").tag(NetworkSpeedBase.bit)
                }.labelsHidden().fixedSize()
            }
            Divider()
            SettingsRow(title: "Units") {
                Picker("Disk speed units", selection: $unit) {
                    ForEach(NetworkSpeedUnit.allCases, id: \.self) {
                        Text($0 == .auto ? "Automatic" : String($0.rawValue.prefix(1)) + (base == .bit ? "b/s" : "B/s")).tag($0)
                    }
                }.labelsHidden().fixedSize()
            }
        }
        .onChange(of: base) { _ in changed() }
        .onChange(of: unit) { _ in changed() }
        .onChange(of: processes) { _ in changed() }
        SettingsSection(title: "SMART") {
            toggle("Show drive health", $smart)
            if smart {
                Divider()
                SettingsRow(title: "Update interval") {
                    Picker("SMART update interval", selection: $interval) {
                        ForEach(DiskSetting.smartIntervals, id: \.self) { Text("\($0) sec").tag($0) }
                    }.labelsHidden().fixedSize()
                }
                Divider()
                toggle("Read ATA SMART", $ata)
            }
        }
        SettingsSection(title: "Text widget") {
            SettingsRow(title: "Text") {
                TextField("Capacity text", text: Binding(get: { template }, set: {
                    if $0.count <= 256, $0.utf8.count <= 4096, $0.rangeOfCharacter(from: .controlCharacters) == nil { template = $0 }
                }))
                    .frame(maxWidth: 250)
                    .help("Use $capacity.free, $capacity.used, $capacity.total, $percentage.free or $percentage.used.")
                    .onSubmit { changed() }
            }
        }
        .onChange(of: smart) { _ in changed() }
        .onChange(of: ata) { _ in changed() }
        .onChange(of: interval) { _ in changed() }
    }
    private func changed() { NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.disk) }
    private func toggle(_ title: String, _ binding: Binding<Bool>) -> some View {
        SettingsRow(title: title) { Toggle(title, isOn: binding).labelsHidden().toggleStyle(.switch).controlSize(.small) }
    }
}
