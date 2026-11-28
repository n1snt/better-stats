import Foundation
import MonitoringCore
import PopupUI

/// diskutil's device-specific fields vary by driver. Keep every field independently optional.
struct DiskHealth: Sendable {
    let status: String?
    let celsius: Int?
    let life: UInt64?
    let totalRead, totalWritten: Int64?
    let powerCycles, powerHours, unsafeShutdowns, mediaErrors: UInt64?

    init(_ info: [String: Any]) {
        status = info["SMARTStatus"] as? String
        let data = info["SMARTDeviceSpecificKeysMayVaryNotGuaranteed"] as? [String: Any] ?? [:]
        func counter(_ key: String) -> UInt64? {
            guard hardwareCounter(data[key + "_1"]) == 0 else { return nil }
            return hardwareCounter(data[key + "_0"])
        }
        func bytes(_ key: String) -> Int64? {
            guard let units = counter(key) else { return nil }
            let (bytes, overflow) = units.multipliedReportingOverflow(by: 512_000)
            return overflow ? nil : Int64(exactly: bytes)
        }
        celsius = hardwareCounter(data["TEMPERATURE"]).flatMap { (1..<65535).contains($0) ? Int($0) - 273 : nil }
        life = hardwareCounter(data["PERCENTAGE_USED"]).flatMap { $0 <= 100 ? 100 - $0 : nil }
        totalRead = bytes("DATA_UNITS_READ")
        totalWritten = bytes("DATA_UNITS_WRITTEN")
        powerCycles = counter("POWER_CYCLES")
        powerHours = counter("POWER_ON_HOURS")
        unsafeShutdowns = counter("UNSAFE_SHUTDOWNS")
        mediaErrors = counter("MEDIA_ERRORS")
    }

    func rows(temperature unit: UnitTemperature) -> [PopupRow] {
        var result: [PopupRow] = []
        if let status { result.append(.init("Status", status)) }
        if let celsius {
            let value = Measurement(value: Double(celsius), unit: UnitTemperature.celsius).converted(to: unit).value
            result.append(.init("Temperature", "\(Int(value.rounded())) \(unit.symbol)"))
        }
        if let life { result.append(.init("Life remaining", "\(life)%")) }
        if let totalRead { result.append(.init("Lifetime read", DiskReader.size(totalRead))) }
        if let totalWritten { result.append(.init("Lifetime written", DiskReader.size(totalWritten))) }
        for (name, value) in [("Power cycles", powerCycles), ("Power-on hours", powerHours),
                              ("Unsafe shutdowns", unsafeShutdowns), ("Media errors", mediaErrors)] {
            if let value { result.append(.init(name, "\(value)")) }
        }
        return result.isEmpty ? [.init("Drive health unavailable", nil)] : result
    }
}
