import Combine
import Foundation

public struct BluetoothIdentity: Identifiable, Equatable, Sendable {
    public let id, name: String
    public init(id: String, name: String) { self.id = id; self.name = name }
    public var selectionKey: String { "ble_\(id)" }
}

public enum BluetoothLE {
    public static let enabledKey = "Bluetooth_LEBatteryService"
    public static let discover = Notification.Name("BetterStats.DiscoverBatteryService")
    /// A backup may enable the preference, but cannot authorize GATT access for this run.
    public final class Activation: @unchecked Sendable {
        private let lock = NSLock()
        private var enabled = false
        public init() {}
        public var active: Bool {
            get { lock.withLock { enabled } }
            set { lock.withLock { enabled = newValue } }
        }
    }
    public static let activation = Activation()
    public enum Status: Equatable, Sendable {
        case inactive, unavailable(String), ready(String), searching
    }
}

/// Settings observes the reader's inventory. It never queries the radio itself.
@MainActor
public final class BluetoothInventory: ObservableObject {
    public static let shared = BluetoothInventory()
    @Published public private(set) var devices: [BluetoothIdentity] = []
    public func replace(_ list: [BluetoothIdentity]) {
        if devices != list { devices = list }
    }
    @Published public private(set) var leStatus: BluetoothLE.Status = .inactive
    public func setLEStatus(_ status: BluetoothLE.Status) {
        if leStatus != status { leStatus = status }
    }
}
