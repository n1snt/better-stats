import CoreBluetooth
import Foundation

extension BluetoothLEWorker: CBPeripheralDelegate {
    // Bluetooth SIG Battery Service: 0x2A19 is exactly one unsigned byte, in percent.
    static func batteryFraction(_ payload: Data?) -> Double? {
        guard let payload, payload.count == 1, let byte = payload.first, byte <= 100 else { return nil }
        return Double(byte) / 100
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let link = link(for: p), permitted else { return }
        guard error == nil, let service = p.services?.first(where: { $0.uuid == batteryService }) else {
            unavailable(link); return
        }
        p.discoverCharacteristics([batteryLevel], for: service)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard service.uuid == batteryService, let link = link(for: p), permitted else { return }
        guard error == nil, let c = service.characteristics?.first(where: { $0.uuid == batteryLevel }),
              c.properties.isDisjoint(with: [.notifyEncryptionRequired, .indicateEncryptionRequired]) else {
            unavailable(link); return
        }
        link.level = c
        let canNotify = !c.properties.isDisjoint(with: [.notify, .indicate])
        if canNotify { p.setNotifyValue(true, for: c) }
        if c.properties.contains(.read) { read(c, from: link) }
        else if !canNotify { unavailable(link) }
    }

    func peripheral(_ p: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        guard invalidatedServices.contains(where: { $0.uuid == batteryService }), let link = link(for: p) else { return }
        link.fraction = nil; link.level = nil
        if permitted { p.discoverServices([batteryService]) }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard let link = link(for: p), c === link.level else { return }
        guard error == nil else { unavailable(link); return }
        link.fraction = Self.batteryFraction(c.value)
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        guard let link = link(for: p), c === link.level else { return }
        if !c.isNotifying && !c.properties.contains(.read) { unavailable(link) }
    }

    func read(_ c: CBCharacteristic, from link: Link) {
        // Non-notifying devices have no update event. Don't reread them every menu tick.
        link.nextRead = ProcessInfo.processInfo.systemUptime + 60
        link.peripheral.readValue(for: c)
    }

    private func unavailable(_ link: Link) {
        link.fraction = nil
        link.level = nil
        setStatus(.ready("A battery level is unavailable. Check the accessory’s connection and permissions in Bluetooth settings."))
    }
}
