import CPUFeature
import Foundation
import MonitoringCore
import NetworkFeature
import OSLog
import PopupUI
import RAMFeature
import SensorsFeature

/// The actor owns mutable counter baselines and hardware handles.
actor MetricCollector {
    private var cpu: CPUReader?
    private var ram: RAMReader?
    private var network: NetworkReader?
    private var networkPolicy = NetworkCollectionPolicy()
    private var sensors: SensorsReader?
    private var frequency: CPUFrequencyReader?
    private var interfaceName: String?
    private var gpu: GPUReader?
    private var disk: DiskReader?
    private var battery: BatteryReader?
    private var bluetooth: BluetoothReader?
    private var clock: ClockReader?

    func configure(active: Set<Metric>, interface: String?) {
        if interfaceName != interface { selectInterface(interface) }
        release(except: active)
    }

    func release(except active: Set<Metric>) {
        if !active.contains(.cpu) { cpu = nil }
        if !active.contains(.ram) { ram = nil }
        if !active.contains(.network) {
            do {
                try network?.flushTotals()
                network = nil
            } catch {
                network?.invalidateBaseline()
                Logger().error("Could not save network totals: \(error)")
            }
        }
        if !active.contains(.sensors) { sensors = nil }
        if !active.contains(.gpu) { gpu = nil }
        if !active.contains(.disk) { disk = nil }
        if !active.contains(.battery) { battery = nil }
        if !active.contains(.bluetooth) { bluetooth = nil }
        if !active.contains(.clock) { clock = nil }
    }

    func read(_ metric: Metric, selectedSensor: String, popupVisible: Bool, needsTemperature: Bool,
              sensorOptions: SensorModulePreferences, alertKeys: Set<String>,
              networkOptions: NetworkPreferences, networkProcessLimit: Int) -> MetricReading {
        do {
            switch metric {
            case .cpu:
                let reader = try cpu ?? CPUReader()
                cpu = reader
                return .cpu(try reader.read())
            case .ram:
                let reader = ram ?? RAMReader()
                ram = reader
                return .ram(try reader.read())
            case .network:
                let reader = try networkReader()
                networkPolicy.configure(networkOptions)
                return .network(try networkPolicy.read(reader, processLimit: popupVisible ? networkProcessLimit : 0))
            case .sensors:
                let reader = try sensors ?? SensorsReader()
                sensors = reader
                let additional = needsTemperature ? alertKeys.union(["Average CPU"]) : alertKeys
                return .sensors(try reader.read(selectedKey: selectedSensor, additionalKeys: additional, includeDetails: popupVisible,
                                                includeUnknown: sensorOptions.includeUnknown, includeHID: sensorOptions.includeHID,
                                                stackKeys: sensorOptions.stack, hiddenKeys: sensorOptions.hidden))
            case .gpu:
                let reader = gpu ?? GPUReader()
                gpu = reader
                return try moduleReading(details: popupVisible, read: reader.read)
            case .disk:
                let reader = disk ?? DiskReader()
                disk = reader
                return try moduleReading(details: popupVisible, read: reader.read)
            case .battery:
                let reader = battery ?? BatteryReader()
                battery = reader
                return try moduleReading(details: popupVisible, read: reader.read)
            case .bluetooth:
                let reader = bluetooth ?? BluetoothReader()
                bluetooth = reader
                return try moduleReading(details: popupVisible, read: reader.read)
            case .clock:
                let reader = clock ?? ClockReader()
                clock = reader
                return try moduleReading(details: popupVisible, read: reader.read)
            }
        } catch {
            return .unavailable(metric, String(describing: error))
        }
    }

    private func moduleReading(details: Bool, read: (Bool) throws -> ModuleSample) throws -> MetricReading {
        var sample = try read(details)
        sample.detailsLoaded = details
        return .module(sample)
    }

    private func networkReader() throws -> NetworkReader {
        if let network { return network }
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: false)
        let reader = try NetworkReader(totalsCacheURL: support.appendingPathComponent("Better Stats/NetworkTotals.json"))
        if let interfaceName { reader.selectInterface(interfaceName) }
        network = reader
        return reader
    }

    func selectInterface(_ name: String?) {
        guard name != interfaceName else { return }
        interfaceName = name
        network?.selectInterface(name)
    }

    func resetTotals() throws { try networkReader().resetTotals() }
    func endNetworkProcessList() { network?.endProcessList() }

    func flush() throws { try network?.flushTotals() }

    func endCPUDetails(sensorsEnabled: Bool) {
        frequency = nil
        if !sensorsEnabled { sensors = nil }
    }

    func cpuDetails(sharedTemperature: SensorReading?, temperatureNeeded: Bool, frequencyNeeded: Bool, limitsNeeded: Bool) -> CPUDetails {
        let temperature: Double?
        if !temperatureNeeded {
            temperature = nil
        } else if let sharedTemperature {
            temperature = sharedTemperature.value
        } else {
            do {
                let reader = try sensors ?? SensorsReader()
                sensors = reader
                temperature = try reader.read(selectedKey: "Average CPU").selected?.value
            } catch {
                temperature = nil
            }
        }
        #if arch(arm64)
        guard frequencyNeeded else {
            frequency = nil
            return CPUDetails(temperatureCelsius: temperature, frequency: .measured(nil), limits: nil)
        }
        let reading: CPUDetails.Frequency
        do {
            let reader = try frequency ?? CPUFrequencyReader()
            frequency = reader
            reading = .measured(try reader.read())
        } catch CPUReadError.noInterval {
            reading = .collecting
        } catch {
            reading = .measured(nil)
        }
        return CPUDetails(temperatureCelsius: temperature, frequency: reading, limits: nil)
        #else
        return CPUDetails(temperatureCelsius: temperature, frequency: .measured(nil), limits: limitsNeeded ? CPUPowerLimits.read() : nil)
        #endif
    }

    func sensorInventory() throws -> [SensorReading] {
        let reader = try sensors ?? SensorsReader()
        let options = SensorModulePreferences()
        return try reader.inventory(includeUnknown: options.includeUnknown, includeHID: options.includeHID)
    }
}
