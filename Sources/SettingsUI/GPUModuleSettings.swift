import MonitoringCore
import SwiftUI
#if arch(x86_64)
import Metal
#endif

public struct GPUModuleSettings: View {
    @AppStorage(GPUSetting.device.rawValue) private var selected = "automatic"
    @AppStorage(GPUSetting.showType.rawValue) private var showType = false
    @AppStorage(GPUSetting.processes.rawValue) private var processes = 8
    @AppStorage(GPUSetting.processInterval.rawValue) private var interval = SampleInterval.standard
    @State private var devices: [GPUDevice] = []
    @State private var discovery = 0
    #if arch(x86_64)
    @State private var deviceObserver: NSObjectProtocol?
    #endif

    public init() {}
    public var body: some View {
        SettingsSection(title: "Graphics processor") {
            SettingsRow(title: "GPU to show") {
                Picker("GPU to show", selection: $selected) {
                    Text("Automatic").tag(selected.isEmpty ? "" : "automatic")
                    if !selected.isEmpty, selected != "automatic", !devices.contains(where: { $0.id == selected || $0.name == selected }) {
                        Text("Unavailable GPU").tag(selected)
                    }
                    ForEach(Array(devices.enumerated()), id: \.element.id) { i, device in
                        let matches = devices.filter { $0.name == device.name }
                        let legacy = selected == device.name && matches.first?.id == device.id
                        Text(matches.count > 1 ? "\(device.name) #\(i + 1)" : device.name)
                            .tag(legacy ? device.name : device.id)
                    }
                }.labelsHidden().frame(maxWidth: 280)
            }
            #if arch(x86_64)
            Divider()
            SettingsRow(title: "Show GPU type") {
                Toggle("Show GPU type", isOn: $showType).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            #endif
        }
        .task(id: discovery) {
            let found = await Task.detached(priority: .utility) { GPUDevice.discover() }.value
            if !Task.isCancelled { devices = found }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in discovery += 1 }
        #if arch(x86_64)
        .onAppear {
            guard deviceObserver == nil else { return }
            let list = MTLCopyAllDevicesWithObserver { @Sendable _, _ in
                Task { @MainActor in discovery += 1 }
            }
            deviceObserver = list.observer
        }
        .onDisappear {
            if let deviceObserver { MTLRemoveDeviceObserver(deviceObserver) }
            deviceObserver = nil
        }
        #endif
        .onChange(of: selected) { _ in changed() }
        .onChange(of: showType) { _ in changed() }
        #if arch(arm64)
        SettingsSection(title: "Top processes") {
            SettingsRow(title: "Number of top processes") {
                Picker("Number of top processes", selection: $processes) {
                    ForEach([0, 3, 5, 8, 10, 15], id: \.self) { Text("\($0)").tag($0) }
                }.labelsHidden().fixedSize()
            }
            Divider()
            SettingsRow(title: "Update interval for top processes") {
                Picker("Update interval for top processes", selection: $interval) {
                    ForEach(SampleInterval.allCases, id: \.self) { Text("\($0.rawValue) sec").tag($0) }
                }.labelsHidden().fixedSize().disabled(processes == 0)
                    .help("Read processes on a GPU sampling tick, at most this often.")
            }
        }
        .onChange(of: processes) { _ in changed() }
        .onChange(of: interval) { _ in changed() }
        #endif
    }
    private func changed() { NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.gpu) }
}
