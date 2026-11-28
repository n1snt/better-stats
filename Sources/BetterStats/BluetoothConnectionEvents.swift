import Foundation
import IOBluetooth

/// Observe existing connections only. No inquiry, connection request, SDP or GATT discovery.
final class BluetoothConnectionEvents {
    private final class Observer: NSObject {
        let lock = NSLock()
        var dirty = true
        @objc func changed(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
            lock.lock(); dirty = true; lock.unlock()
        }
        func take() -> Bool {
            lock.lock(); defer { dirty = false; lock.unlock() }
            return dirty
        }
    }
    private let observer = Observer()
    private var connected: IOBluetoothUserNotification?
    private var disconnects: [IOBluetoothUserNotification] = []
    init() {
        connected = IOBluetoothDevice.register(forConnectNotifications: observer, selector: #selector(Observer.changed(_:device:)))
    }
    var changed: Bool { observer.take() }
    func watch(_ devices: [IOBluetoothDevice]) {
        disconnects.forEach { $0.unregister() }
        disconnects = devices.compactMap {
            $0.register(forDisconnectNotification: observer, selector: #selector(Observer.changed(_:device:)))
        }
    }
    deinit { connected?.unregister(); disconnects.forEach { $0.unregister() } }
}
