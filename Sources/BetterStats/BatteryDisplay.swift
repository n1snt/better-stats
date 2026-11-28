import Foundation
import IOKit.ps
import PopupUI

struct BatteryDisplay {
    let charge: BatteryCharge
    let ups: (name: String?, charge: BatteryCharge)?
    let defaults: UserDefaults
    let hardware = BatteryHardware()
    var remaining: String? { charge.time(short: defaults.string(forKey: "Battery_timeFormat") != "long") }

    func value(_ token: String) -> String? {
        func number(_ v: Double?, _ unit: String) -> String? {
            v.map { $0.formatted(.number.precision(.fractionLength(0...2))) + " " + unit }
        }
        let ac = charge.onBattery == false
        switch token {
        case "$battery.level": return charge.percent
        case "$battery.status": return charge.status
        case "$battery.source": return charge.source
        case "$battery.state": return charge.condition
        case "$battery.power": return number(hardware.watts, "W")
        case "$battery.current": return hardware.milliamps.map { "\($0) mA" }
        case "$battery.voltage": return number(hardware.volts, "V")
        case "$battery.cycles": return hardware.cycles.map(String.init)
        case "$battery.health": return hardware.health?.formatted(.percent.precision(.fractionLength(0)))
        case "$battery.temperature":
            return hardware.celsius.map {
                let units = PopupUnits(defaults)
                return units.degrees($0).formatted(.number.precision(.fractionLength(1))) + units.temperature.symbol
            }
        case "$capacity.current": return hardware.currentMAh.map { "\($0) mAh" }
        case "$capacity.max": return hardware.maxMAh.map { "\($0) mAh" }
        case "$capacity.designed": return hardware.designMAh.map { "\($0) mAh" }
        case "$adapter.rating": return ac ? hardware.adapterRating.map { "\($0) W" } : nil
        case "$adapter.power": return ac ? number(hardware.adapterWatts, "W") : nil
        case "$adapter.voltage": return ac ? number(hardware.adapterVolts, "V") : nil
        case "$adapter.current": return ac ? number(hardware.adapterMA, "mA") : nil
        case "$charging.current": return ac ? hardware.chargingMA.map { "\($0) mA" } : nil
        case "$charging.voltage": return ac ? number(hardware.chargingVolts, "V") : nil
        case "$time.remaining": return charge.charged == true || charge.held == true ? charge.status : remaining
        case "$time.empty": return charge.onBattery == true ? remaining : nil
        case "$time.charge": return charge.charging == true ? remaining : nil
        case "$ups.name": return ups?.name
        case "$ups.level": return ups?.charge.percent
        case "$ups.source": return ups?.charge.source
        case "$ups.status": return ups?.charge.source == kIOPMUPSPowerKey ? "On battery" : ups?.charge.status
        default: return token
        }
    }

    private static let token = try! NSRegularExpression(pattern: #"\$[a-zA-Z]+\.[a-zA-Z]+"#)
    func text(_ template: String) -> String {
        let result = NSMutableString(string: template)
        for m in Self.token.matches(in: template, range: NSRange(template.startIndex..., in: template)).reversed() {
            let key = result.substring(with: m.range)
            result.replaceCharacters(in: m.range, with: value(key) ?? "—")
        }
        return result as String
    }

    func sections(hidden: Set<String>) -> [PopupSection] {
        var sections = [PopupSection(title: "Battery", rows: [
            PopupRow("Charge", charge.percent), PopupRow("Status", charge.status), PopupRow("Source", charge.source),
            PopupRow(charge.onBattery == false ? "Time to charge" : "Time to discharge", remaining)
        ])]
        if !hidden.contains("Battery health") {
            sections.append(PopupSection(title: "Battery health", rows: [
                PopupRow("Max capacity", value("$capacity.max")), PopupRow("Designed capacity", value("$capacity.designed")),
                PopupRow("Health", value("$battery.health")), PopupRow("Condition", charge.condition),
                PopupRow("Cycles", value("$battery.cycles")), PopupRow("Temperature", value("$battery.temperature")),
                PopupRow("Power", value("$battery.power")), PopupRow("Current", value("$battery.current")),
                PopupRow("Voltage", value("$battery.voltage"))
            ]))
        }
        if charge.onBattery == false, !hidden.contains("Power adapter") {
            sections.append(PopupSection(title: "Power adapter", rows: [
                PopupRow("Is charging", charge.charging.map { $0 ? "Yes" : "No" }),
                PopupRow("Rated power", value("$adapter.rating")), PopupRow("Input power", value("$adapter.power")),
                PopupRow("Current", value("$adapter.current")), PopupRow("Voltage", value("$adapter.voltage"))
            ]))
        }
        return sections
    }
}
