import NetworkFeature
import PopupUI

extension AppDelegate {
    func loadNetworkConfiguration(forPopup: Bool) {
        let selection = preferences.selectedInterface
        let panel = forPopup ? popups.visibleController(for: .network) : nil
        Task { [weak self] in
            let snapshot = await Task.detached(priority: .utility) {
                try? NetworkConfiguration.read(selectedInterface: selection)
            }.value
            // Changing the picker starts a fresh request. Never publish the old selection's addresses.
            guard let self, preferences.selectedInterface == selection else { return }
            let ids = snapshot?.interfaces.map(\.id) ?? []
            if ids != interfaces {
                interfaces = ids
                settings?.update(settingsModel)
            }
            guard let panel, panel === popups.visibleController(for: .network) else { return }
            func list(_ values: [String]?) -> String? {
                guard let values, !values.isEmpty else { return nil }
                return values.joined(separator: ", ")
            }
            let device = snapshot?.interfaces.first { $0.id == snapshot?.selectedInterface }
            popups.setExtraRows([
                PopupRow("Interface name", device?.name),
                PopupRow("Local IPv4", list(snapshot?.localIPv4.map(\.debugDescription))),
                PopupRow("Local IPv6", list(snapshot?.localIPv6.map(\.debugDescription))),
                PopupRow("DNS Server", list(snapshot?.dnsServers.map(\.description)))
            ], for: .network)
        }
    }
}
