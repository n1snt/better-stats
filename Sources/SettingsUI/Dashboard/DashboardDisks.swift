import Foundation
import IOKit

enum DashboardDisks {
    static func read() -> [DashboardHardware.Disk] {
        var iterator: io_iterator_t = 0
        var disks: [DashboardHardware.Disk] = []
        if IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOMedia"), &iterator) == KERN_SUCCESS {
            defer { IOObjectRelease(iterator) }
            while case let media = IOIteratorNext(iterator), media != 0 {
                defer { IOObjectRelease(media) }
                if let disk = physicalDisk(media) { disks.append(disk) }
            }
        }
        if !disks.isEmpty { return disks.sorted { $0.name < $1.name } }

        // Some VMs and network-booted Macs expose a startup volume but no physical block device.
        let url = URL(fileURLWithPath: "/")
        guard let values = try? url.resourceValues(forKeys: [.volumeNameKey, .volumeTotalCapacityKey]),
              let bytes = values.volumeTotalCapacity, bytes > 0 else { return [] }
        return [.init(name: values.volumeName ?? "Startup volume", bytes: Int64(bytes))]
    }

    private static func physicalDisk(_ media: io_registry_entry_t) -> DashboardHardware.Disk? {
        let property = DashboardHardwareReader.property
        guard property(media, "Whole") as? Bool == true else { return nil }
        var driver: io_registry_entry_t = 0
        guard IORegistryEntryGetParentEntry(media, kIOServicePlane, &driver) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(driver) }
        guard IOObjectConformsTo(driver, "IOBlockStorageDriver") != 0 else { return nil }
        var device: io_registry_entry_t = 0
        guard IORegistryEntryGetParentEntry(driver, kIOServicePlane, &device) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(device) }
        guard let transport = property(device, "Protocol Characteristics") as? [String: Any],
              let location = transport["Physical Interconnect Location"] as? String,
              ["Internal", "External"].contains(location),
              transport["Physical Interconnect"] as? String != "Virtual Interface",
              let info = property(device, "Device Characteristics") as? [String: Any],
              let name = DashboardHardwareReader.text(info["Product Name"]) else { return nil }
        let bytes = property(media, "Size") as? Int64
        return .init(name: name, bytes: bytes.flatMap { $0 > 0 ? $0 : nil })
    }
}
