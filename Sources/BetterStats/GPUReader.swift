import Foundation
import IOKit
import MonitoringCore
import PopupUI

final class GPUReader {
    private var processes = GPUProcesses()
    private var previousGPU: String?
    private var devices: [UInt64: GPUDevice] = [:]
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
            return ModuleSample(metric: .gpu, sections: details ? [.init(title: "Graphics processor", rows: [.init("Device unavailable", nil)])] : [])
        }
        let text = best.usage.map { "\(Int(($0 * 100).rounded()))%" }
        var sample = ModuleSample(metric: .gpu, text: text, fraction: best.usage)
        #if arch(x86_64)
        if defaults.bool(forKey: GPUSetting.showType.rawValue), let text {
            let prefix = ["Integrated": "iGPU", "Discrete": "dGPU", "External": "eGPU"][best.device.kind] ?? "GPU"
            sample.text = "\(prefix) \(text)"
        }
        #endif
        guard details else { processes = GPUProcesses(); return sample }
        var rows = [PopupRow("Model", best.device.name), PopupRow("Type", best.device.kind), PopupRow("Utilization", text)]
        for (key, title) in [("Renderer Utilization %", "Renderer"), ("Tiler Utilization %", "Tiler")] {
            if let fraction = Self.fraction(best.stats[key]) { rows.append(PopupRow(title, "\(Int((fraction * 100).rounded()))%")) }
        }
        if let bytes = hardwareCounter(best.stats["In use system memory"]).flatMap(Int64.init(exactly:)) {
            rows.append(PopupRow("Memory in use", ByteCountFormatter.string(fromByteCount: bytes, countStyle: .memory)))
        }
        sample.sections = [.init(title: "Graphics processor", rows: rows)]
        #if arch(arm64)
        let limit = defaults.object(forKey: GPUSetting.processes.rawValue) as? Int ?? 8
        if previousGPU != best.device.id { processes = GPUProcesses() }
        previousGPU = best.device.id
        if [3, 5, 8, 10, 15].contains(limit), !Metric.gpu.hiddenPopupSections(in: defaults).contains("Top processes") {
            let interval = SampleInterval(rawValue: defaults.integer(forKey: GPUSetting.processInterval.rawValue)) ?? .one
            sample.sections.append(processes.sample(service: best.service, now: DispatchTime.now().uptimeNanoseconds, interval: interval.rawValue, limit: limit))
        } else { processes = GPUProcesses() }
        #endif
        return sample
    }
}
