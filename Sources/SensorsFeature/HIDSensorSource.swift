import Foundation
import IOKit.hidsystem

protocol HIDSensorSource {
    var units: [String: SensorUnit] { get }
    func value(_ key: String) -> Double?
}

/// Read-only HID event fields from Stats/Modules/Sensors/bridge.h (MIT).
/// Keep service references so selecting one sensor never reads the others.
final class HIDEventSensors: HIDSensorSource {
    private typealias Create = @convention(c) (CFAllocator?) -> Unmanaged<IOHIDEventSystemClient>?
    private typealias CopyEvent = @convention(c) (IOHIDServiceClient, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    private typealias FloatField = @convention(c) (CFTypeRef, Int32) -> Double
    private let client: IOHIDEventSystemClient
    private let copyEvent: CopyEvent
    private let floatField: FloatField
    private var services: [String: IOHIDServiceClient] = [:]
    private(set) var units: [String: SensorUnit] = [:]

    init?() {
        #if arch(arm64)
        let symbols = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT; IOKit is already linked.
        // A simple client can enumerate these services, but cannot copy their sensor events.
        guard let newClient = dlsym(symbols, "IOHIDEventSystemClientCreate"),
              let copy = dlsym(symbols, "IOHIDServiceClientCopyEvent"),
              let field = dlsym(symbols, "IOHIDEventGetFloatValue"),
              let client = unsafeBitCast(newClient, to: Create.self)(nil)?.takeRetainedValue() else { return nil }
        copyEvent = unsafeBitCast(copy, to: CopyEvent.self)
        floatField = unsafeBitCast(field, to: FloatField.self)
        self.client = client
        guard let all = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] else { return nil }
        var ambiguous: Set<String> = []
        for service in all {
            let unit: SensorUnit
            if IOHIDServiceClientConformsTo(service, 0xff00, 5) != 0 { unit = .celsius }
            else if IOHIDServiceClientConformsTo(service, 0xff08, 3) != 0 { unit = .volts }
            else { continue }
            guard let key = IOHIDServiceClientCopyProperty(service, "Product" as CFString) as? String,
                  Self.validKey(key), !ambiguous.contains(key) else { continue }
            // Stats stores the product name as the ID. Never silently switch between two devices.
            if services.removeValue(forKey: key) != nil {
                units.removeValue(forKey: key)
                ambiguous.insert(key)
            } else {
                services[key] = service
                units[key] = unit
            }
        }
        #else
        return nil
        #endif
    }

    static func validKey(_ key: String) -> Bool {
        (1...128).contains(key.utf8.count) && key.utf8.allSatisfy { (32...126).contains($0) }
            && !["_popup", "_chart", "_notification"].contains(where: key.hasSuffix)
    }

    func value(_ key: String) -> Double? {
        guard let service = services[key], let unit = units[key] else { return nil }
        let type: Int32 = unit == .celsius ? 15 : 25
        guard let event = copyEvent(service, Int64(type), 0, 0)?.takeRetainedValue() else { return nil }
        return floatField(event, type << 16)
    }
}
