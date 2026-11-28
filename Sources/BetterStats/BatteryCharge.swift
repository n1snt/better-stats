import Foundation
import IOKit.ps

struct BatteryCharge {
    let fraction: Double?
    let source: String?
    let charging, charged, held: Bool?
    let minutes: Int?
    let condition: String?

    init(_ description: [String: Any]) {
        fraction = BatteryPlatform.fraction(description)
        source = description[kIOPSPowerSourceStateKey] as? String
        charging = BatteryPlatform.bool(description[kIOPSIsChargingKey])
        charged = BatteryPlatform.bool(description[kIOPSIsChargedKey])
        let hold = description["Optimized Battery Charging Engaged"]
        held = BatteryPlatform.bool(hold) ?? BatteryPlatform.int(hold, in: 0...1).map { $0 == 1 }
        condition = description[kIOPSBatteryHealthKey] as? String
        let timeKey = source == kIOPMBatteryPowerKey ? kIOPSTimeToEmptyKey : kIOPSTimeToFullChargeKey
        minutes = (source == kIOPMBatteryPowerKey || charging == true)
            ? BatteryPlatform.int(description[timeKey], in: 1...Int(Int32.max)) : nil
    }

    var status: String? {
        switch source {
        case kIOPMBatteryPowerKey: "On battery"
        case kIOPMACPowerKey:
            if charged == true { "Fully charged" }
            else if held == true { "On hold" }
            else if charging == true { "Charging" }
            else { "Plugged in" }
        default: nil
        }
    }

    var percent: String? { fraction?.formatted(.percent.precision(.fractionLength(0))) }

    func time(short: Bool) -> String? {
        minutes.map {
            let hours = $0 / 60, minute = $0 % 60
            let padded = minute < 10 ? "0\(minute)" : String(minute)
            if short { return "\(hours):\(padded)" }
            if hours == 0 { return "\(padded)min" }
            return minute == 0 ? "\(hours)h" : "\(hours)h \(padded)min"
        }
    }

    var onBattery: Bool? {
        switch source { case kIOPMBatteryPowerKey: true; case kIOPMACPowerKey: false; default: nil }
    }
}
