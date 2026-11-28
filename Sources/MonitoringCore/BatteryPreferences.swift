import Foundation

public enum BatteryPreferences {
    public static let processCounts = [0, 3, 5, 8, 10, 15]
    public static func validates(key: String, value: Any) -> Bool? {
        switch key {
        case BluetoothLE.enabledKey: return (value as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } == true
        case "Battery_processes":
            guard let n = value as? NSNumber, CFGetTypeID(n) == CFNumberGetTypeID(), !CFNumberIsFloatType(n),
                  let count = n as? Int else { return false }
            return processCounts.contains(count)
        case "Battery_timeFormat": return (value as? String).map { ["short", "long"].contains($0) } == true
        case "Battery_textWidgetValue":
            return (value as? String).map { $0.utf8.count <= 256 && $0.rangeOfCharacter(from: .controlCharacters) == nil } == true
        default:
            guard key.hasPrefix("ble_"), !key.hasSuffix("_notification"),
                  (1...128).contains(key.dropFirst(4).utf8.count), key.rangeOfCharacter(from: .controlCharacters) == nil
            else { return nil }
            return (value as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } == true
        }
    }
}
