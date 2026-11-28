import Foundation
import IOKit.ps
import notify

/// Shared boundary for powerd's internal and accessory battery dictionaries.
enum BatteryPlatform {
    static func descriptions(_ info: CFTypeRef?) -> [[String: Any]]? {
        guard let info, let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        return list.compactMap {
            IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any]
        }
    }

    static func int(_ raw: Any?, in range: ClosedRange<Int>) -> Int? {
        guard let number = raw as? NSNumber, CFGetTypeID(number) == CFNumberGetTypeID(),
              !CFNumberIsFloatType(number), let value = number as? Int, range.contains(value) else { return nil }
        return value
    }

    static func bool(_ raw: Any?) -> Bool? {
        guard let number = raw as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }

    static func fraction(_ dict: [String: Any]) -> Double? {
        guard let maximum = int(dict[kIOPSMaxCapacityKey], in: 1...Int.max),
              let current = int(dict[kIOPSCurrentCapacityKey], in: 0...maximum) else { return nil }
        return Double(current) / Double(maximum)
    }
}

/// Sampling already has a clock. Check notifyd's shared-memory dirty bit instead of
/// scheduling another timer or copying a power-source snapshot on every tick.
final class BatteryChangeToken {
    private var token: Int32 = -1
    init(_ key: String) { if notify_register_check(key, &token) != 0 { token = -1 } }
    var changed: Bool {
        var dirty: Int32 = 0
        return token == -1 || notify_check(token, &dirty) != 0 || dirty != 0
    }
    deinit { if token != -1 { notify_cancel(token) } }
}
