import Foundation
import IOKit.ps

/// One lazily populated snapshot per sample, shared by the popup and text widget.
final class BatteryHardware {
    private var service: io_service_t?
    private func property(_ key: String) -> Any? {
        if service == nil { service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery")) }
        guard let service, service != 0 else { return nil }
        return IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
    deinit { if let service, service != 0 { IOObjectRelease(service) } }

    private lazy var battery = property("BatteryData") as? [String: Any]
    private lazy var adapter = property("AdapterDetails") as? [String: Any]
    private lazy var charger = property("ChargerData") as? [String: Any]
    private lazy var telemetry = property("PowerTelemetryData") as? [String: Any]
    private func capacity(_ raw: Any?) -> Int? { BatteryPlatform.int(raw, in: 1...100_000) }
    lazy var designMAh = capacity(property("DesignCapacity")) ?? capacity(battery?["DesignCapacity"])
    lazy var maxMAh: Int? = {
        if let max = capacity(property("AppleRawMaxCapacity")) ?? capacity(battery?["FullChargeCapacity"]) { return max }
        #if arch(x86_64)
        return capacity(property("MaxCapacity"))
        #else
        return nil
        #endif
    }()
    lazy var currentMAh = BatteryPlatform.int(property("AppleRawCurrentCapacity") ?? battery?["RemainingCapacity"], in: 0...100_000)
    lazy var health = designMAh.flatMap { design in maxMAh.map { Double($0) / Double(design) } }
    lazy var cycles = BatteryPlatform.int(property("CycleCount"), in: 0...100_000)
    lazy var milliamps: Int? = {
        guard let n = property("Amperage") as? NSNumber, CFGetTypeID(n) == CFNumberGetTypeID(), !CFNumberIsFloatType(n) else { return nil }
        // Negative discharge values can be stored as 64-bit two's complement.
        return Int(exactly: n.int64Value).flatMap { (-100_000...100_000).contains($0) ? $0 : nil }
    }()
    lazy var volts = BatteryPlatform.int(property("Voltage"), in: 1...100_000).map { Double($0) / 1000 }
    lazy var watts = volts.flatMap { v in milliamps.map { v * abs(Double($0)) / 1000 } }
    lazy var celsius = BatteryPlatform.int(property("Temperature") ?? battery?["Temperature"], in: 1...12_000).map { Double($0) / 100 }
    lazy var adapterRating: Int? = {
        let description = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any]
        return BatteryPlatform.int(description?[kIOPSPowerAdapterWattsKey], in: 1...1000)
    }()
    lazy var adapterVolts = BatteryPlatform.int(adapter?["AdapterVoltage"], in: 1...100_000).map { Double($0) / 1000 }
    lazy var chargingMA = BatteryPlatform.int(charger?["ChargingCurrent"], in: 0...100_000)
    lazy var chargingVolts = BatteryPlatform.int(charger?["ChargingVoltage"], in: 1...100_000).map { Double($0) / 1000 }
    // SystemPowerIn is reported in mW by AppleSmartBattery's PowerTelemetryData.
    lazy var adapterWatts = BatteryPlatform.int(telemetry?["SystemPowerIn"], in: 0...1_000_000).map { Double($0) / 1000 }
    lazy var adapterMA = adapterVolts.flatMap { volts in adapterWatts.map { $0 / volts * 1000 } }
}
