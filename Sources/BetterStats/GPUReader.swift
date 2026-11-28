import Foundation
import IOKit
import MonitoringCore
import PopupUI

final class GPUReader {
    private var processes = GPUProcesses()
    private var previousGPU: String?
    private var devices: [UInt64: GPUDevice] = [:]
    private var memoryHistory = GPUMemoryHistory()
    #if arch(arm64)
    private var report: GPUActivityReport?
    private var attemptedReport = false
    private var wiredLimit: Int64?
    #endif
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    static func fraction(_ raw: Any?) -> Double? {
        guard let n = raw as? NSNumber, CFGetTypeID(n) == CFNumberGetTypeID(),
              (0...100).contains(n.doubleValue) else { return nil }
        return n.doubleValue / 100
    }

    func read(details: Bool) throws -> ModuleSample {
        let selected = defaults.string(forKey: GPUSetting.device.rawValue) ?? ""
        let automatic = selected.isEmpty || selected == "automatic"
        var best: (device: GPUDevice, service: io_service_t, stats: [String: Any], usage: Double?)?
        defer { if let best { IOObjectRelease(best.service) } }
        let valid = GPUDevice.visit(cache: &devices) { service, device in
            guard automatic || selected == device.id || selected == device.name else { return }
            let power = IORegistryEntryCreateCFProperty(service, "AGCInfo" as CFString, nil, 0)?.takeRetainedValue() as? [String: Any]
            if let flag = power?["poweredOffByAGC"] {
                guard let number = flag as? NSNumber,
                      CFGetTypeID(number) == CFBooleanGetTypeID() ? !number.boolValue : hardwareCounter(flag) == 0 else { return }
            }
            let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, nil, 0)?.takeRetainedValue() as? [String: Any] ?? [:]
            let usage = Self.fraction(stats["Device Utilization %"] ?? stats["GPU Activity(%)"])
            if let best, (best.usage ?? -1) >= (usage ?? -1) { return }
            if let best { IOObjectRelease(best.service) }
            IOObjectRetain(service)
            best = (device, service, stats, usage)
        }
        guard valid, let best else {
            processes = GPUProcesses()
            memoryHistory = GPUMemoryHistory()
            endReport()
            return ModuleSample(metric: .gpu, sections: details ? [.init(title: "Graphics processor", rows: [.init("Device unavailable", nil)])] : [])
        }
        let text = best.usage.map { "\(Int(($0 * 100).rounded()))%" }
        var sample = ModuleSample(metric: .gpu, text: text, sourceName: best.device.name, fraction: best.usage)
        #if arch(x86_64)
        if defaults.bool(forKey: GPUSetting.showType.rawValue), let text {
            let prefix = ["Integrated": "iGPU", "Discrete": "dGPU", "External": "eGPU"][best.device.kind] ?? "GPU"
            sample.text = "\(prefix) \(text)"
        }
        #endif
        let hidden = Metric.gpu.hiddenPopupSections(in: defaults)
        let memory = GPUMemory(best.stats)
        if !hidden.contains("Memory usage history") {
            memoryHistory.record(memory, device: best.device.registryID, capacity: PopupHistory.capacity(for: .gpu, defaults: defaults))
        } else { memoryHistory = GPUMemoryHistory() }
        guard details else { processes = GPUProcesses(); endReport(); return sample }
        if !hidden.contains("Graphics processor") {
            var rows = [PopupRow("Model", best.device.name), PopupRow("Type", best.device.kind), PopupRow("Utilization", text)]
            for (key, title) in [("Renderer Utilization %", "Renderer"), ("Tiler Utilization %", "Tiler")] {
                if let fraction = Self.fraction(best.stats[key]) { rows.append(PopupRow(title, "\(Int((fraction * 100).rounded()))%")) }
            }
            rows += memory.rows
            #if arch(arm64)
            if !attemptedReport {
                report = GPUActivityReport()
                wiredLimit = GPUMemory.wiredLimit()
                attemptedReport = true
            }
            if let wiredLimit, memory.shared != nil {
                rows.append(.init("Wired memory limit", ByteCountFormatter.string(fromByteCount: wiredLimit, countStyle: .memory)))
            }
            if let activity = report?.read() {
                if let fps = activity.fps { rows.append(.init("Display FPS", String(format: "%.1f", fps))) }
                if let power = activity.aneWatts { rows.append(.init("ANE power", String(format: "%.3f W", power))) }
            }
            #endif
            sample.sections.append(.init(title: "Graphics processor", rows: rows))
        } else { endReport() }
        if let section = memoryHistory.section { sample.sections.append(section) }
        #if arch(arm64)
        let limit = defaults.object(forKey: GPUSetting.processes.rawValue) as? Int ?? 8
        if previousGPU != best.device.id { processes = GPUProcesses() }
        previousGPU = best.device.id
        if [3, 5, 8, 10, 15].contains(limit), !hidden.contains("Top processes") {
            let interval = SampleInterval(rawValue: defaults.integer(forKey: GPUSetting.processInterval.rawValue)) ?? .standard
            sample.sections.append(processes.sample(service: best.service, now: DispatchTime.now().uptimeNanoseconds, interval: interval.rawValue, limit: limit))
        } else { processes = GPUProcesses() }
        #endif
        return sample
    }

    private func endReport() {
        #if arch(arm64)
        report = nil
        attemptedReport = false
        #endif
    }
}
