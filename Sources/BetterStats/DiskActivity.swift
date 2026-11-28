import Foundation
import IOKit.storage
import MonitoringCore

struct DiskCounters {
    let read, written: UInt64?
    let time: UInt64

    static func rate(_ bytes: UInt64?, since previous: UInt64?, elapsed: Double) -> Double? {
        guard let bytes, let previous, bytes >= previous, elapsed.isFinite, elapsed > 0 else { return nil }
        let rate = Double(bytes - previous) / elapsed
        return rate.isFinite && rate < Double(Int64.max) ? rate : nil
    }

    func rates(since old: Self?) -> (read: Double?, write: Double?) {
        guard let old, time > old.time else { return (nil, nil) }
        let seconds = Double(time - old.time) / 1e9
        return (Self.rate(read, since: old.read, elapsed: seconds), Self.rate(written, since: old.written, elapsed: seconds))
    }
}

/// APFS volumes can share a driver. A multi-device volume does not have an unambiguous counter.
final class DiskDriver {
    let id: UInt64
    let nvmeSMART, ataSMART: Bool
    private let service: io_service_t
    init?(bsd: String) {
        let media = IOServiceGetMatchingService(kIOMainPortDefault, IOBSDNameMatching(kIOMainPortDefault, 0, bsd))
        guard media != 0 else { return nil }
        var entries = [media], visited: Set<UInt64> = []
        defer { for entry in entries { IOObjectRelease(entry) } }
        var found: (io_service_t, UInt64)?
        var index = 0
        while index < entries.count {
            let entry = entries[index]
            index += 1
            var id: UInt64 = 0
            guard IORegistryEntryGetRegistryEntryID(entry, &id) == KERN_SUCCESS else { return nil }
            guard visited.insert(id).inserted else { continue }
            guard visited.count <= 256 else { return nil }
            if IOObjectConformsTo(entry, kIOBlockStorageDriverClass) != 0 {
                guard found == nil else { return nil }
                found = (entry, id)
                continue
            }
            var parents: io_iterator_t = 0
            guard IORegistryEntryGetParentIterator(entry, kIOServicePlane, &parents) == KERN_SUCCESS else { return nil }
            defer { IOObjectRelease(parents) }
            while case let parent = IOIteratorNext(parents), parent != 0 { entries.append(parent) }
            guard IOIteratorIsValid(parents) != 0 else { return nil }
        }
        guard let found, IOObjectRetain(found.0) == KERN_SUCCESS else { return nil }
        (service, id) = found
        func capable(_ key: String) -> Bool {
            IORegistryEntrySearchCFProperty(found.0, kIOServicePlane, key as CFString, nil,
                IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)) as? Bool == true
        }
        nvmeSMART = capable("NVMe SMART Capable")
        ataSMART = capable("SMART Capable")
    }
    deinit { IOObjectRelease(service) }

    func counters() -> DiskCounters {
        let stats = IORegistryEntryCreateCFProperty(service, kIOBlockStorageDriverStatisticsKey as CFString,
                                                    nil, 0)?.takeRetainedValue() as? [String: Any]
        return DiskCounters(read: hardwareCounter(stats?[kIOBlockStorageDriverStatisticsBytesReadKey]),
                            written: hardwareCounter(stats?[kIOBlockStorageDriverStatisticsBytesWrittenKey]),
                            time: DispatchTime.now().uptimeNanoseconds)
    }
}
