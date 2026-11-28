import Darwin

public enum RAMPressure: Int32, Sendable {
    case normal = 1, warning = 2, critical = 4
}

public struct RAMSwap: Sendable {
    public let total, used, free: Int64

    init?(_ swap: xsw_usage) {
        guard let total = Int64(exactly: swap.xsu_total),
              let used = Int64(exactly: swap.xsu_used),
              let free = Int64(exactly: swap.xsu_avail),
              used <= total, free == total - used else { return nil }
        self.total = total
        self.used = used
        self.free = free
    }
}

/// Memory sizes in bytes; swapins and swapouts are cumulative page counts.
public struct RAMSample: Sendable {
    public let total, used, free: Int64
    public let active, inactive, wired, compressed: Int64
    public let app, cache: Int64
    public let swapins, swapouts: UInt64
    public let swap: RAMSwap?
    public let pressure: RAMPressure?
    public let pressurePercentage: Int?
    public var usage: Double { Double(used) / Double(total) }

    init(total: Int64, pageSize: Int32, vm: vm_statistics64,
         swap: RAMSwap?, pressure: Int32?, memoryLevel: Int32?) throws {
        guard pageSize > 0, total > 0 else { throw RAMReadError.invalidSample }
        func bytes(_ pages: Int64) throws -> Int64 {
            let (value, overflow) = pages.multipliedReportingOverflow(by: Int64(pageSize))
            guard !overflow, value >= 0, value <= total else { throw RAMReadError.invalidSample }
            return value
        }
        let cached = Int64(vm.purgeable_count) + Int64(vm.external_page_count)
        let application = Int64(vm.active_count) + Int64(vm.inactive_count) + Int64(vm.speculative_count) - cached
        self.active = try bytes(Int64(vm.active_count))
        self.inactive = try bytes(Int64(vm.inactive_count))
        self.wired = try bytes(Int64(vm.wire_count))
        self.compressed = try bytes(Int64(vm.compressor_page_count))
        self.app = try bytes(application)
        self.cache = try bytes(cached)
        self.used = try bytes(application + Int64(vm.wire_count) + Int64(vm.compressor_page_count))
        self.total = total
        self.free = total - used
        self.swapins = vm.swapins
        self.swapouts = vm.swapouts
        self.swap = swap
        self.pressure = pressure.flatMap(RAMPressure.init(rawValue:))
        self.pressurePercentage = memoryLevel.flatMap { (0...100).contains($0) ? 100 - Int($0) : nil }
    }
}
