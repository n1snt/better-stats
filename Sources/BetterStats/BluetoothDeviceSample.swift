import Foundation
import MonitoringCore
import PopupUI

struct BluetoothDeviceSample {
    let id, name: String
    var vendor: Int?, product: Int?
    var levels: [String: Double] = [:]

    init(id: String, name: String, vendor: Int? = nil, product: Int? = nil, levels: [String: Double] = [:]) {
        self.id = Self.normalized(id)
        self.name = name
        self.vendor = vendor
        self.product = product
        self.levels = levels
    }
    var identity: BluetoothIdentity { .init(id: id, name: name) }

    static func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: ":", with: "-")
    }

    /// Address wins. Accept a fallback name, HID alias or product ID only when unambiguous.
    func match(_ devices: [Self], hid: [Self], excluding used: Set<String>) -> Int? {
        let candidates = devices.indices.filter { !used.contains(devices[$0].id) }
        if let exact = candidates.first(where: { devices[$0].id == id && !id.isEmpty }) { return exact }
        let name = Self.normalized(name)
        if !name.isEmpty {
            let aliases = Set(hid.filter { Self.normalized($0.name) == name }.map(\.id))
            if aliases.count > 1 { return nil }
            if let index = candidates.first(where: { aliases.contains(devices[$0].id) }) { return index }
            let names = candidates.filter { Self.normalized(devices[$0].name) == name }
            if names.count == 1 { return names[0] }
        }
        if let vendor, let product {
            let models = candidates.filter { devices[$0].vendor == vendor && devices[$0].product == product }
            if models.count == 1 { return models[0] }
        }
        return nil
    }

    var sortedLevels: [(key: String, value: Double)] {
        levels.filter { (0...1).contains($0.value) }.sorted { $0.key < $1.key }
    }

    static func mergeLE(_ gatt: [Self], into devices: inout [Self]) {
        for sample in gatt {
            if let index = devices.firstIndex(where: { $0.id == sample.id }) {
                devices[index].levels.merge(sample.levels) { _, updated in updated }
            } else {
                // CBPeripheral has a UUID, not a public BD_ADDR. Equal names alone cannot prove identity.
                let duplicateName = devices.contains { normalized($0.name) == normalized(sample.name) }
                devices.append(duplicateName ? Self(id: sample.id, name: "\(sample.name) (LE)", levels: sample.levels) : sample)
            }
        }
    }

    static func sample(_ devices: [Self], details: Bool, defaults: UserDefaults) -> ModuleSample {
        var sample = ModuleSample(metric: .bluetooth)
        let selected = devices.filter { defaults.bool(forKey: $0.identity.selectionKey) }
        let fractions = selected.flatMap { $0.sortedLevels.map(\.value) }
        sample.fraction = fractions.min()
        sample.lines = fractions.map { $0.formatted(.percent.precision(.fractionLength(0))) }
        sample.text = sample.lines.first
        sample.bluetoothDevices = devices.map {
            BluetoothBatterySample(id: $0.id, name: $0.name, fraction: $0.sortedLevels.map(\.value).min())
        }
        if details {
            sample.sections = devices.map { device in
                let rows = device.sortedLevels.map { PopupRow($0.key, $0.value.formatted(.percent.precision(.fractionLength(0)))) }
                return PopupSection(title: device.name, rows: rows.isEmpty ? [PopupRow("Battery level", nil)] : rows,
                                    visibilityTitle: "Devices")
            }
            if devices.isEmpty {
                sample.sections = [PopupSection(title: "Devices", rows: [PopupRow("No connected Bluetooth devices", nil)])]
            }
        }
        return sample
    }
}
