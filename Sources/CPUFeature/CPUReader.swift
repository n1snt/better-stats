import Darwin
import Foundation

public final class CPUReader: @unchecked Sendable {
    private let lock = NSLock()
    private let clusters = CPUHardware.clusters()
    private let physicalCount = CPUHardware.physicalCount()
    private var previous: [CoreTicks]
    private var averages: CPULoadAverages?
    private var nextAverageRead: TimeInterval = 0

    public init() throws {
        previous = try Self.counters()
    }

    public func read() throws -> CPUSample {
        lock.lock()
        defer { lock.unlock() }
        let current = try Self.counters()
        defer { previous = current }
        let now = ProcessInfo.processInfo.systemUptime
        if now >= nextAverageRead {
            averages = Self.loadAverages()
            nextAverageRead = now + 15
        }
        return try CPUSample.measure(previous: previous, current: current, clusters: clusters,
                                     physicalCount: physicalCount, averages: averages)
    }

    private static func counters() throws -> [CoreTicks] {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        var cores: natural_t = 0, words: mach_msg_type_number_t = 0
        var buffer: processor_info_array_t?
        let status = host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &cores, &buffer, &words)
        guard status == KERN_SUCCESS else { throw CPUReadError.machFailure(status) }
        guard let buffer else { throw CPUReadError.invalidCounters }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: buffer),
                          vm_size_t(words) * vm_size_t(MemoryLayout<integer_t>.stride))
        }
        guard cores > 0, Int(words) == Int(cores) * Int(CPU_STATE_MAX) else { throw CPUReadError.invalidCounters }
        return (0..<Int(cores)).map { i in
            let row = buffer.advanced(by: i * Int(CPU_STATE_MAX))
            return CoreTicks(user: UInt32(bitPattern: row[Int(CPU_STATE_USER)]),
                             system: UInt32(bitPattern: row[Int(CPU_STATE_SYSTEM)]),
                             idle: UInt32(bitPattern: row[Int(CPU_STATE_IDLE)]),
                             nice: UInt32(bitPattern: row[Int(CPU_STATE_NICE)]))
        }
    }

    private static func loadAverages() -> CPULoadAverages? {
        var loads = [Double](repeating: 0, count: 3)
        guard getloadavg(&loads, 3) == 3, loads.allSatisfy({ $0.isFinite && $0 >= 0 }) else { return nil }
        return CPULoadAverages(oneMinute: loads[0], fiveMinutes: loads[1], fifteenMinutes: loads[2])
    }
}
