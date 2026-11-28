import Foundation
import IOKit.ps
import MonitoringCore
import PopupUI

final class BatteryReader {
    private let changes = BatteryChangeToken(kIOPSNotifyAnyPowerSource)
    private var charge: BatteryCharge?
    private var ups: (name: String?, charge: BatteryCharge)?
    private var didReadSourceList = false
    private var processes = BatteryEnergyProcesses()
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func read(details: Bool) throws -> ModuleSample {
        if changes.changed || !didReadSourceList {
            let list = BatteryPlatform.descriptions(IOPSCopyPowerSourcesInfo()?.takeRetainedValue())
            didReadSourceList = list != nil
            charge = list?.first { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }.map(BatteryCharge.init)
            ups = list?.first { $0[kIOPSTypeKey] as? String == kIOPSUPSType }.map { ($0[kIOPSNameKey] as? String, BatteryCharge($0)) }
        }
        guard let charge else {
            processes = .init()
            throw BatteryReadError.noSource
        }
        let display = BatteryDisplay(charge: charge, ups: ups, defaults: defaults)
        let styles = defaults.stringArray(forKey: "Battery_activeStyles")
        let usesText = styles?.isEmpty == false ? styles?.contains("text") == true : defaults.string(forKey: "Battery_widget") == "text"
        let text = usesText ? display.text(defaults.string(forKey: "Battery_textWidgetValue") ?? "$battery.power") : charge.percent
        var result = ModuleSample(metric: .battery, text: text, lines: [charge.percent, display.remaining].compactMap { $0 },
                                  fraction: charge.fraction, isBatteryPowered: charge.onBattery, isCharging: charge.charging,
                                  batteryMinutes: charge.minutes, batteryStatus: charge.status, batteryCondition: charge.condition,
                                  isChargeHeld: charge.held)
        guard details else { processes = .init(); return result }
        let hidden = Metric.battery.hiddenPopupSections(in: defaults)
        result.sections = display.sections(hidden: hidden)
        let limit = defaults.object(forKey: "Battery_processes") as? Int ?? 8
        if limit > 0, BatteryPreferences.processCounts.contains(limit), !hidden.contains("Top processes") {
            result.sections.append(processes.section(limit: limit))
        } else { processes = .init() }
        return result
    }

    private enum BatteryReadError: Error, CustomStringConvertible {
        case noSource
        var description: String { "No internal battery information is available." }
    }
}
