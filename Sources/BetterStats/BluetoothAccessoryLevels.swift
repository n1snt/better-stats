import Foundation
import IOKit.ps

/// Read the same powerd accessory descriptions as `pmset -g accps`, without launching pmset.
final class BluetoothAccessoryLevels {
    private typealias CopySources = @convention(c) (Int32) -> Unmanaged<CFTypeRef>?
    private let copySources: CopySources? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "IOPSCopyPowerSourcesByType")
        .map { unsafeBitCast($0, to: CopySources.self) }
    private let changes = ["attach", "source", "timeremaining"].map { BatteryChangeToken("com.apple.system.accpowersources." + $0) }
    private var cache: [BluetoothDeviceSample]?

    func read() -> [BluetoothDeviceSample] {
        guard let copySources else { return [] }
        let changed = changes.map(\.changed).contains(true)
        if !changed, let cache { return cache }
        // IOKitUser/ps.subproj/IOPowerSourcesPrivate.h: kIOPSSourceForAccessories = 4.
        cache = BatteryPlatform.descriptions(copySources(4)?.takeRetainedValue()).map(Self.parse)
        return cache ?? []
    }

    static func parse(_ list: [[String: Any]]) -> [BluetoothDeviceSample] {
        let grouped = Dictionary(grouping: list) { ($0["Group Identifier"] ?? $0["Accessory Identifier"]) as? String }
        return grouped.compactMap { key, items in
            guard let key, !key.isEmpty else { return nil }
            let main = items.first { $0["Part Identifier"] as? String == "Combined" } ?? items[0]
            guard let name = main[kIOPSNameKey] as? String else { return nil }
            func level(_ dict: [String: Any]) -> Double? {
                if dict[kIOPSMaxCapacityKey] != nil { return BatteryPlatform.fraction(dict) }
                // powerd's accessory and Combined Parts entries may report only a percentage.
                return BatteryPlatform.int(dict[kIOPSCurrentCapacityKey], in: 0...100).map { Double($0) / 100 }
            }
            var levels: [String: Double] = [:]
            for item in items {
                let part = (item["Part Identifier"] as? String)?.capitalized ?? "Battery"
                if part != "Combined" { levels[part] = level(item) }
                for child in item["Combined Parts"] as? [[String: Any]] ?? [] {
                    if let part = child["Part Identifier"] as? String { levels[part.capitalized] = level(child) }
                }
            }
            if levels.isEmpty { levels["Battery"] = level(main) }
            return BluetoothDeviceSample(id: main["Accessory Identifier"] as? String ?? key, name: name,
                                         vendor: BatteryPlatform.int(main["Vendor ID"], in: 0...65535),
                                         product: BatteryPlatform.int(main["Product ID"], in: 0...65535), levels: levels)
        }
    }
}
