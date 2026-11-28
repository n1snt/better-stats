import Foundation
import IOKit

enum CPUHardware {
    static func physicalCount() -> Int? {
        var count: Int32 = 0
        var size = MemoryLayout.size(ofValue: count)
        guard sysctlbyname("hw.physicalcpu", &count, &size, nil, 0) == 0,
              size == MemoryLayout<Int32>.size, count > 0 else { return nil }
        return Int(count)
    }

    static func clusters(generation: Int? = nil) -> [Int: CPUCluster] {
        #if arch(arm64)
        let cpus = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/cpus")
        guard cpus != 0 else { return [:] }
        defer { IOObjectRelease(cpus) }
        var iterator: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(cpus, kIODeviceTreePlane, &iterator) == KERN_SUCCESS else { return [:] }
        defer { IOObjectRelease(iterator) }
        var labels: [Int: UInt8] = [:]
        while true {
            let child = IOIteratorNext(iterator)
            guard child != 0 else { break }
            defer { IOObjectRelease(child) }
            guard let id = IORegistryEntryCreateCFProperty(child, "logical-cpu-id" as CFString, nil, 0)?
                .takeRetainedValue() as? Int, id >= 0,
                let bytes = IORegistryEntryCreateCFProperty(child, "cluster-type" as CFString, nil, 0)?
                .takeRetainedValue() as? Data,
                let label = bytes.first, bytes.dropFirst().allSatisfy({ $0 == 0 }),
                labels.updateValue(label, forKey: id) == nil else { return [:] }
        }
        // Newer chips use M for performance and P for super. Some have no M cluster.
        var name = [UInt8](repeating: 0, count: 64)
        var size = name.count
        let superCluster = (generation ?? 0) >= 5 || labels.values.contains(UInt8(ascii: "M")) ||
            (sysctlbyname("hw.perflevel0.name", &name, &size, nil, 0) == 0 &&
             String(decoding: name.prefix(size).prefix(while: { $0 != 0 }), as: UTF8.self).lowercased() == "super")
        return labels.compactMapValues {
            switch UnicodeScalar($0) {
            case "E": .efficiency
            case "M": .performance
            case "P": superCluster ? .super : .performance
            default: nil
            }
        }
        #else
        return [:]
        #endif
    }
}
