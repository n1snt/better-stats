import CoreBluetooth
import Foundation
import MonitoringCore

/// The collector owns the session. Core Bluetooth objects never leave its delegate queue.
final class BluetoothLESession {
    private let worker: BluetoothLEWorker
    private var observers: [NSObjectProtocol] = []

    init(defaults: UserDefaults) {
        let worker = BluetoothLEWorker(defaults: defaults)
        self.worker = worker
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: BluetoothLE.discover, object: nil, queue: nil) { [weak worker] _ in
            guard let worker else { return }
            worker.queue.async { worker.findDevices() }
        })
        observers.append(center.addObserver(forName: .modulePreferencesChanged, object: nil, queue: nil) { [weak worker] _ in
            guard let worker else { return }
            worker.queue.async { if !worker.permitted { worker.stop() } }
        })
    }

    func samples(refresh: Bool) -> [BluetoothDeviceSample] {
        worker.queue.sync { worker.samples(refresh: refresh) }
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
        worker.queue.sync { worker.stop() }
    }
}

final class BluetoothLEWorker: NSObject, CBCentralManagerDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "BetterStats.bluetooth.battery-service", qos: .utility)
    let batteryService = CBUUID(string: "180F"), batteryLevel = CBUUID(string: "2A19")
    let defaults: UserDefaults
    private(set) var manager: CBCentralManager?
    // A link is a local client of an existing system connection, never a previously unseen advertising peripheral.
    final class Link {
        let peripheral: CBPeripheral
        var level: CBCharacteristic?
        var fraction: Double?
        var nextRead: TimeInterval = 0
        var waiting = true
        var timeout: DispatchWorkItem?
        init(_ peripheral: CBPeripheral) { self.peripheral = peripheral }
    }
    var links: [UUID: Link] = [:]
    private var searchEnd: DispatchWorkItem?
    private var nearby = Set<String>()
    private var status: BluetoothLE.Status = .inactive

    init(defaults: UserDefaults) { self.defaults = defaults }
    var permitted: Bool {
        BluetoothLE.activation.active && defaults.bool(forKey: BluetoothLE.enabledKey) && defaults.bool(forKey: "Bluetooth_state")
            && !defaults.bool(forKey: "pause") && Bundle.main.bundleURL.pathExtension == "app"
            && CBManager.authorization == .allowedAlways
    }

    func samples(refresh: Bool) -> [BluetoothDeviceSample] {
        guard permitted else { stop(); return [] }
        if manager == nil {
            manager = CBCentralManager(delegate: self, queue: queue, options: [CBCentralManagerOptionShowPowerAlertKey: false])
        } else if refresh, manager?.state == .poweredOn {
            attachConnected()
        }
        let now = ProcessInfo.processInfo.systemUptime
        return links.values.map { link in
            if let c = link.level, c.properties.contains(.read), !c.isNotifying,
               link.peripheral.state == .connected, now >= link.nextRead {
                read(c, from: link)
            }
            return BluetoothDeviceSample(id: link.peripheral.identifier.uuidString, name: link.peripheral.name ?? "LE battery device",
                                         levels: link.fraction.map { ["Battery": $0] } ?? [:])
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard manager === central else { return }
        if central.state == .poweredOn, permitted {
            setStatus(.ready("Reads batteries already connected to this Mac."))
            attachConnected()
        } else {
            reset()
            setStatus(.unavailable(central.state == .poweredOff ? "Bluetooth is turned off." : "Bluetooth LE access is unavailable."))
        }
    }

    private func attachConnected() {
        guard permitted, let manager, manager.state == .poweredOn else { return }
        let current = manager.retrieveConnectedPeripherals(withServices: [batteryService])
        let ids = Set(current.map(\.identifier))
        for id in links.keys where !ids.contains(id) { remove(id) }
        for p in current where links[p.identifier] == nil {
            let link = Link(p)
            links[p.identifier] = link
            p.delegate = self
            manager.connect(p, options: nil)
            // CB connection requests otherwise have no deadline.
            let id = p.identifier
            let deadline = DispatchWorkItem { [weak self] in
                guard let self, let link = links[id], link.waiting else { return }
                link.waiting = false
                self.manager?.cancelPeripheralConnection(link.peripheral)
                setStatus(.ready("Couldn’t access a connected battery. Check its connection in Bluetooth settings."))
            }
            link.timeout = deadline
            queue.asyncAfter(deadline: .now() + 8, execute: deadline)
        }
    }

    func findDevices() {
        guard permitted, let manager, manager.state == .poweredOn, searchEnd == nil else { return }
        // A refused service is not retried on a timer. Give it another chance on user request.
        for (id, link) in links where !link.waiting && link.level == nil {
            if link.peripheral.state == .connected { link.peripheral.discoverServices([batteryService]) }
            else { remove(id) }
        }
        attachConnected()
        guard links.isEmpty else {
            setStatus(.ready("Checking connected battery devices. No nearby scan was needed."))
            return
        }
        nearby.removeAll()
        setStatus(.searching)
        manager.scanForPeripherals(withServices: [batteryService], options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        let end = DispatchWorkItem { [weak self] in self?.finishSearch() }
        searchEnd = end
        queue.asyncAfter(deadline: .now() + 8, execute: end)
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard central === manager, searchEnd != nil, nearby.count < 8 else { return }
        nearby.insert(peripheral.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? "Unnamed battery device")
        // A BAS advertisement is not evidence of pairing. Never connect based on this callback.
    }

    private func finishSearch() {
        searchEnd = nil
        if manager?.isScanning == true { manager?.stopScan() }
        guard permitted else { stop(); return }
        attachConnected()
        let text: String
        if !links.isEmpty { text = "Reading connected battery devices." }
        else if nearby.isEmpty { text = "No nearby devices advertised the Battery Service." }
        else { text = "Nearby: \(nearby.sorted().joined(separator: ", ")). Connect in Bluetooth settings to read a battery." }
        setStatus(.ready(text))
        nearby.removeAll()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard central === manager, permitted, let link = link(for: peripheral), link.waiting else {
            central.cancelPeripheralConnection(peripheral); return
        }
        link.timeout?.cancel(); link.timeout = nil
        link.waiting = false
        peripheral.discoverServices([batteryService])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard central === manager, let link = link(for: peripheral) else { return }
        link.timeout?.cancel(); link.timeout = nil
        link.waiting = false
        setStatus(.ready("Couldn’t access a connected battery. Check its connection in Bluetooth settings."))
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if central === manager, link(for: peripheral) != nil { remove(peripheral.identifier) }
    }

    func link(for peripheral: CBPeripheral) -> Link? {
        guard let link = links[peripheral.identifier], link.peripheral === peripheral else { return nil }
        return link
    }
    func setStatus(_ next: BluetoothLE.Status) {
        guard status != next else { return }
        status = next
        DispatchQueue.main.async { BluetoothInventory.shared.setLEStatus(next) }
    }
    private func remove(_ id: UUID) {
        guard let link = links.removeValue(forKey: id) else { return }
        link.timeout?.cancel()
        let p = link.peripheral
        p.delegate = nil
        if manager?.state == .poweredOn, link.waiting || p.state == .connected || p.state == .connecting {
            if let level = link.level, level.isNotifying, p.state == .connected { p.setNotifyValue(false, for: level) }
            manager?.cancelPeripheralConnection(p)
        }
    }
    private func reset() {
        searchEnd?.cancel(); searchEnd = nil
        if manager?.isScanning == true { manager?.stopScan() }
        nearby.removeAll()
        for id in links.keys { remove(id) }
    }
    func stop() {
        reset()
        manager?.delegate = nil
        manager = nil
        setStatus(.inactive)
    }
}
