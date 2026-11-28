import Darwin
import Foundation

public enum RAMReadError: Error {
    case vmStatistics(kern_return_t)
    case invalidSample
    case processListUnavailable
}

public final class RAMReader: Sendable {
    private let host = mach_host_self()
    private let total = Int64(exactly: ProcessInfo.processInfo.physicalMemory)
    private let pageSize = getpagesize()

    public init() {}
    deinit { mach_port_deallocate(mach_task_self_, host) }

    public func read() throws -> RAMSample {
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / MemoryLayout<integer_t>.stride)
        let status = withUnsafeMutablePointer(to: &vm) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { throw RAMReadError.vmStatistics(status) }
        // The SDK may describe a newer VM revision than the running kernel.
        guard let total, let offset = MemoryLayout<vm_statistics64>.offset(of: \.external_page_count),
              Int(count) * MemoryLayout<integer_t>.stride >= offset + MemoryLayout<natural_t>.size
        else { throw RAMReadError.invalidSample }
        return try RAMSample(total: total, pageSize: pageSize, vm: vm,
                             swap: sysctlValue("vm.swapusage", xsw_usage()).flatMap(RAMSwap.init),
                             pressure: sysctlValue("kern.memorystatus_vm_pressure_level", Int32(0)),
                             memoryLevel: sysctlValue("kern.memorystatus_level", Int32(0)))
    }
}

private func sysctlValue<T: BitwiseCopyable>(_ name: String, _ initial: T) -> T? {
    var value = initial
    var size = MemoryLayout<T>.size
    guard sysctlbyname(name, &value, &size, nil, 0) == 0, size == MemoryLayout<T>.size else { return nil }
    return value
}
