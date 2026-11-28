import Foundation
import MonitoringCore
import Network
import NetworkFeature
import PopupUI

@MainActor
final class AppNetworkDetails {
    var active = false
    var selection: String?
    var popupTask: Task<Void, Never>?
    var settingsTask: Task<Void, Never>?
    var connectionRows: [PopupRow]?
    var snapshot: NetworkConfiguration?
    var loaded = false
    var wifi: WiFiDetails?
    var wantsWiFi = false
    private var path: NWPathMonitor?
    private(set) var reachable: Bool?
    let probes = AppNetworkProbes()

    func trackRoute(_ enabled: Bool) {
        guard enabled != (path != nil) else { return }
        path?.cancel()
        path = nil
        reachable = nil
        guard enabled else { return }
        let monitor = NWPathMonitor()
        path = monitor
        monitor.pathUpdateHandler = { [weak self, weak monitor] state in
            let up: Bool? = switch state.status {
            case .satisfied: true
            case .unsatisfied: false
            default: nil
            }
            Task { @MainActor in
                guard let self, let monitor, self.path === monitor else { return }
                self.reachable = up
            }
        }
        monitor.start(queue: DispatchQueue(label: "BetterStats.NetworkWidgetRoute", qos: .utility))
    }
}

extension AppDelegate {
    func configureNetworkMonitoring(active: Bool) {
        networkDetails.active = active
        let needsRoute = (networkOptions.textWidgetEnabled && networkOptions.textTemplate.contains("$status")) ||
            (networkOptions.probeHost.isEmpty && activeWidgetStyles[.network]?.contains(.state) == true)
        networkDetails.trackRoute(active && needsRoute)
        networkDetails.probes.configure(active ? networkOptions : nil, onAddress: { [weak self] address in
            self?.alerts.observePublicIP(address)
            self?.presentNetworkDetails()
        }, onProbe: { [weak self] result in
            self?.alerts.observeProbe(result)
            self?.presentNetworkDetails()
        })
        updateConfigurationObserver()
    }

    func endNetworkConfiguration() {
        networkDetails.connectionRows = nil
        updateConfigurationObserver()
    }

    func loadNetworkConfiguration(forPopup: Bool) {
        let selection = preferences.selectedInterface
        if !forPopup {
            if networkDetails.popupTask != nil, networkDetails.selection == selection { return }
            networkDetails.settingsTask?.cancel()
            networkDetails.settingsTask = Task { [weak self] in
                let snapshot = await Task.detached(priority: .utility) { try? NetworkConfiguration.read(selectedInterface: selection) }.value
                guard !Task.isCancelled, let self, preferences.selectedInterface == selection,
                      settings?.window?.isVisible == true else { return }
                updateNetworkChoices(snapshot)
            }
            return
        }
        updateConfigurationObserver()
    }

    private func updateConfigurationObserver() {
        let visible = popups.isVisible(.network) && popups.shows("Connection details", in: .network)
        let selection = preferences.selectedInterface
        let wanted = networkDetails.active && (visible || alerts.needsNetworkConfiguration || needsNetworkTextConfiguration)
        let wantsWiFi = visible || alerts.needsNetworkConfiguration || needsNetworkTextWiFi
        if wanted, networkDetails.popupTask != nil, networkDetails.selection == selection, networkDetails.wantsWiFi == wantsWiFi {
            presentNetworkDetails()
            return
        }
        networkDetails.popupTask?.cancel()
        networkDetails.popupTask = nil
        networkDetails.connectionRows = nil
        networkDetails.snapshot = nil
        networkDetails.wifi = nil
        networkDetails.loaded = false
        guard wanted else { return }
        networkDetails.settingsTask?.cancel()
        networkDetails.wantsWiFi = wantsWiFi
        networkDetails.selection = selection
        networkDetails.popupTask = Task { [weak self] in
            let events = await Task.detached(priority: .utility) { NetworkConfiguration.changes() }.value
            for await _ in events {
                guard !Task.isCancelled else { return }
                let (snapshot, wifi) = await Task.detached(priority: .utility) {
                    let config = try? NetworkConfiguration.read(selectedInterface: selection)
                    return (config, wantsWiFi ? WiFiDetails.read(on: config?.selectedInterface) : nil)
                }.value
                guard !Task.isCancelled, let self, networkDetails.active, preferences.selectedInterface == selection else { return }
                updateNetworkChoices(snapshot)
                networkDetails.snapshot = snapshot
                networkDetails.wifi = wifi
                networkDetails.loaded = true
                networkDetails.connectionRows = nil
                alerts.observeNetworkConfiguration(snapshot, wifi: wifi)
                presentNetworkDetails()
            }
        }
    }

    private func updateNetworkChoices(_ snapshot: NetworkConfiguration?) {
        let ids = snapshot?.interfaces.map(\.id) ?? []
        if ids != interfaces {
            interfaces = ids
            settings?.update(settingsModel)
        }
    }

    private func presentNetworkDetails() {
        guard networkDetails.active, networkDetails.loaded, popups.isVisible(.network),
              popups.shows("Connection details", in: .network) else { return }
        let rows = networkDetails.connectionRows ?? Self.rows(networkDetails.snapshot, networkDetails.wifi)
        networkDetails.connectionRows = rows
        popups.setExtraRows(rows + networkDetails.probes.rows, for: .network)
    }

    private static func rows(_ config: NetworkConfiguration?, _ wifi: WiFiDetails?) -> [PopupRow] {
        func list(_ values: [String]?) -> String? {
            guard let values, !values.isEmpty else { return nil }
            return values.joined(separator: ", ")
        }
        var rows = [
            PopupRow("Interface name", config?.interfaces.first { $0.id == config?.selectedInterface }?.name),
            PopupRow("Local IPv4", list(config?.localIPv4.map(\.debugDescription))),
            PopupRow("Local IPv6", list(config?.localIPv6.map(\.debugDescription))),
            PopupRow("DNS Server", list(config?.dnsServers.map(\.description)))
        ]
        if let wifi {
            rows += [PopupRow("Wi-Fi network", wifi.ssid), PopupRow("BSSID", wifi.bssid),
                     PopupRow("Channel", wifi.channel.map { number in
                         ([String(number)] + [wifi.bandGHz.map { "\($0.formatted()) GHz" }, wifi.widthMHz.map { "\($0) MHz" }].compactMap { $0 })
                             .joined(separator: " · ")
                     }), PopupRow("Standard", wifi.standard),
                     PopupRow("Signal", wifi.rssiDBm.map { "\($0) dBm" }), PopupRow("Noise", wifi.noiseDBm.map { "\($0) dBm" }),
                     PopupRow("Transmit rate", wifi.transmitMbps.map { "\($0.formatted()) Mb/s" })]
        }
        return rows
    }
}
