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
    private var sensors: SensorsReader?
    private var frequency: CPUFrequencyReader?
    private var interfaceName: String?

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
    }

    func read(_ metric: Metric, selectedSensor: String, sensorDetails: Bool, needsTemperature: Bool) -> MetricReading {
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
                return .network(try reader.read())
            case .sensors:
                let reader = try sensors ?? SensorsReader()
                sensors = reader
                return .sensors(try reader.read(selectedKey: selectedSensor, additionalKeys: needsTemperature ? ["Average CPU"] : [],
                                                includeDetails: sensorDetails))
            }
        } catch {
            return .unavailable(metric, String(describing: error))
        }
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

    func flush() throws { try network?.flushTotals() }

    func endCPUDetails(sensorsEnabled: Bool) {
        frequency = nil
        if !sensorsEnabled { sensors = nil }
    }

    func cpuDetails(sharedTemperature: SensorReading?) -> [PopupRow] {
        let temperature: Double?
        if let sharedTemperature {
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
        var rows = [PopupRow("Temperature", temperature.map { "\(Int($0.rounded()))°C" })]
        #if arch(arm64)
        let mhz: Double?
        do {
            let reader = try frequency ?? CPUFrequencyReader()
            frequency = reader
            mhz = try reader.read().valueMHz
        } catch {
            mhz = nil
        }
        rows.append(PopupRow("Frequency", mhz.map { "\(Int($0.rounded())) MHz" }))
        #else
        if let limits = CPUPowerLimits.read() {
            rows.append(PopupRow("Scheduler limit", limits.schedulerPercent.map { "\($0)%" }))
            rows.append(PopupRow("Speed limit", limits.speedPercent.map { "\($0)%" }))
        }
        #endif
        return rows
    }

    func sensorInventory(selected: String) throws -> [SensorReading] {
        let reader = try sensors ?? SensorsReader()
        return try reader.read(selectedKey: selected, includeDetails: true).readings
    }
}
