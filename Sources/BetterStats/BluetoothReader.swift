import CoreBluetooth
import Foundation
import IOBluetooth
import IOKit
import MonitoringCore
import PopupUI

final class BluetoothReader {
    private let defaults: UserDefaults
    private var accessories: BluetoothAccessoryLevels?
    private var connections: BluetoothConnectionEvents?
    private var le: BluetoothLESession?
    private var connected: [BluetoothDeviceSample] = []
    private var hid: [BluetoothDeviceSample] = []
    private var hidUpdated: TimeInterval?
    private var identities: [BluetoothIdentity] = []
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func read(details: Bool) throws -> ModuleSample {
        // Preflight access before initializing either Bluetooth framework's reader.
        guard CBManager.authorization == .allowedAlways else {
            let message = CBManager.authorization == .notDetermined
                ? "Allow access in Bluetooth module settings." : "Check Bluetooth access in System Settings."
            return unavailable(message)
        }
        let events = connections ?? BluetoothConnectionEvents()
        connections = events
        let now = ProcessInfo.processInfo.systemUptime
        // HID battery changes do not always produce a connection event.
        let refresh = events.changed || hidUpdated == nil || now - (hidUpdated ?? now) >= 10
        if refresh {
            let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []).filter { $0.isConnected() }
            events.watch(paired)
            connected = paired.compactMap { device in
                guard let address = device.addressString, !address.isEmpty else { return nil }
                return .init(id: address, name: device.name ?? address)
            }
            hid = Self.hidDevices()
            hidUpdated = now
        }
        var devices = connected
        for input in hid {
            if let index = devices.firstIndex(where: { $0.id == input.id }) {
                devices[index].levels = input.levels
                devices[index].vendor = input.vendor
                devices[index].product = input.product
            } else {
                devices.append(input)
            }
        }
        if !devices.isEmpty {
            let reader = accessories ?? BluetoothAccessoryLevels()
            accessories = reader
            var matched = Set<String>()
            for accessory in reader.read() {
                guard let index = accessory.match(devices, hid: hid, excluding: matched) else { continue }
                devices[index].levels.merge(accessory.levels) { _, updated in updated }
                matched.insert(devices[index].id)
            }
        }
        if defaults.bool(forKey: BluetoothLE.enabledKey), BluetoothLE.activation.active {
            let session = le ?? BluetoothLESession(defaults: defaults)
            le = session
            BluetoothDeviceSample.mergeLE(session.samples(refresh: refresh), into: &devices)
        } else { le = nil }
        devices.sort { ($0.name, $0.id) < ($1.name, $1.id) }
        publish(devices.map(\.identity))
        return BluetoothDeviceSample.sample(devices, details: details, defaults: defaults)
    }

    private func unavailable(_ message: String) -> ModuleSample {
        publish([])
        hidUpdated = nil
        accessories = nil
        le = nil
        connections = nil
        connected.removeAll()
        hid.removeAll()
        return ModuleSample(metric: .bluetooth, sections: [PopupSection(title: "Devices", rows: [PopupRow(message, nil)])])
    }

    private func publish(_ list: [BluetoothIdentity]) {
        guard identities != list else { return }
        identities = list
        DispatchQueue.main.async { BluetoothInventory.shared.replace(list) }
    }
    deinit { if !identities.isEmpty { DispatchQueue.main.async { BluetoothInventory.shared.replace([]) } } }

    private static func hidDevices() -> [BluetoothDeviceSample] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleDeviceManagementHIDEventService"), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var devices: [BluetoothDeviceSample] = []
        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer { IOObjectRelease(service); service = IOIteratorNext(iterator) }
            func property(_ key: String) -> Any? {
                IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            guard BatteryPlatform.bool(property("BluetoothDevice")) == true,
                  let name = property("Product") as? String,
                  let id = (property("DeviceAddress") as? String) ?? (property("SerialNumber") as? String),
                  !id.isEmpty else { continue }
            let percent = BatteryPlatform.int(property("BatteryPercent"), in: 0...100)
            devices.append(.init(id: id, name: name,
                                 vendor: BatteryPlatform.int(property("VendorID"), in: 0...65535),
                                 product: BatteryPlatform.int(property("ProductID"), in: 0...65535),
                                 levels: percent.map { ["Battery": Double($0) / 100] } ?? [:]))
        }
        return devices
    }
}
