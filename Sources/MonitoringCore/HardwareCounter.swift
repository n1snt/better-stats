import Foundation

/// Reject CFBoolean, negative and floating-point values before converting driver byte counters.
public func hardwareCounter(_ raw: Any?) -> UInt64? {
    guard let n = raw as? NSNumber, CFGetTypeID(n) == CFNumberGetTypeID(),
          !CFNumberIsFloatType(n) else { return nil }
    return UInt64(n.stringValue)
}
