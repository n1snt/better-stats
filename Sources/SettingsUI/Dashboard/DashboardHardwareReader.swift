import Darwin
import Foundation
import IOKit
import Metal

enum DashboardHardwareReader {
    // This nonisolated async entry runs on the generic executor, not the calling view's actor.
    static func read() async throws -> DashboardHardware {
        try Task.checkCancellation()
        var result = DashboardHardware()
        let product = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        if product != 0 {
            result.productName = text(property(product, "product-name"))
            IOObjectRelease(product)
        }
        result.model = sysctlText("hw.model")
        result.osVersion = ProcessInfo.processInfo.operatingSystemVersion
        result.processor = sysctlText("machdep.cpu.brand_string")
        result.physicalCores = count("hw.physicalcpu")
        result.threads = count("hw.logicalcpu")
        for level in 0..<(count("hw.nperflevels") ?? 0) {
            let key = "hw.perflevel\(level)"
            switch sysctlText("\(key).name") {
            case "Efficiency": result.efficiencyCores = count("\(key).physicalcpu")
            case "Performance": result.performanceCores = count("\(key).physicalcpu")
            default: break
            }
        }
        result.memoryBytes = Int64(exactly: ProcessInfo.processInfo.physicalMemory)
        result.uptime = uptime()
        try Task.checkCancellation()
        result.graphics = MTLCopyAllDevices().compactMap { device in
            guard let name = text(device.name) else { return nil }
            let service = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(device.registryID))
            guard service != 0 else { return .init(name: name, cores: nil) }
            defer { IOObjectRelease(service) }
            let cores = property(service, "gpu-core-count") as? Int
            return .init(name: name, cores: cores.flatMap { $0 > 0 ? $0 : nil })
        }
        try Task.checkCancellation()
        result.disks = DashboardDisks.read()
        return result
    }

    static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    static func text(_ value: Any?) -> String? {
        let string: String?
        if let data = value as? Data {
            string = String(bytes: data.prefix { $0 != 0 }, encoding: .utf8)
        } else {
            string = value as? String
        }
        let trimmed = string?.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed?.isEmpty == false ? trimmed : nil
    }

    private static func sysctlText(_ key: String) -> String? {
        var length = 0
        guard sysctlbyname(key, nil, &length, nil, 0) == 0, length > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: length)
        guard sysctlbyname(key, &bytes, &length, nil, 0) == 0 else { return nil }
        return text(Data(bytes.prefix(length)))
    }

    private static func count(_ key: String) -> Int? {
        var value: Int32 = 0
        var length = MemoryLayout.size(ofValue: value)
        guard sysctlbyname(key, &value, &length, nil, 0) == 0,
              length == MemoryLayout<Int32>.size, value > 0 else { return nil }
        return Int(value)
    }

    private static func uptime() -> TimeInterval? {
        var boot = timeval()
        var length = MemoryLayout.size(ofValue: boot)
        guard sysctlbyname("kern.boottime", &boot, &length, nil, 0) == 0,
              length == MemoryLayout<timeval>.size, boot.tv_sec > 0, (0..<1_000_000).contains(boot.tv_usec)
        else { return nil }
        let seconds = Date().timeIntervalSince1970 - Double(boot.tv_sec) - Double(boot.tv_usec) / 1_000_000
        return seconds >= 0 ? seconds : nil
    }
}
