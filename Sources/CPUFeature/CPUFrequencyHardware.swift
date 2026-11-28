import Foundation
import IOKit

// pmgr table keys and units follow Stats, Kit/plugins/SystemKit.swift and Kit/helpers.swift (MIT).
extension FrequencyCalibration {
    static func discover() throws -> Self {
        var brand = [UInt8](repeating: 0, count: 128)
        var size = brand.count
        guard sysctlbyname("machdep.cpu.brand_string", &brand, &size, nil, 0) == 0,
              let generation = generation(for: String(decoding: brand.prefix(size).prefix(while: { $0 != 0 }), as: UTF8.self))
        else { throw CPUFrequencyError.unsupported }
        let topology = CPUHardware.clusters(generation: generation)
        guard !topology.isEmpty, topology.count == CPUHardware.physicalCount() else { throw CPUFrequencyError.unsupported }
        let counts = topology.values.reduce(into: [CPUCluster: Int]()) { $0[$1, default: 0] += 1 }
        let names = generation == 6 ? ["pmgr", "pmgr-child"] : ["pmgr"]
        var blobs = [String: Set<Data>]()
        for name in names {
            var iterator: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceNameMatching(name), &iterator) == KERN_SUCCESS
            else { continue }
            defer { IOObjectRelease(iterator) }
            while case let child = IOIteratorNext(iterator), child != 0 {
                defer { IOObjectRelease(child) }
                for key in ["voltage-states1-sram", "voltage-states5-sram", "voltage-states22-sram"] {
                    if let data = IORegistryEntryCreateCFProperty(child, key as CFString, nil, 0)?.takeRetainedValue() as? Data {
                        blobs[key, default: []].insert(data)
                    }
                }
            }
        }
        func table(_ key: String) -> [Double]? {
            guard let matches = blobs[key], matches.count == 1, let data = matches.first else { return nil }
            return decodeTable(data, generation: generation)
        }
        var tables: [CPUCluster: [Double]] = [:]
        tables[.efficiency] = table("voltage-states1-sram")
        if generation >= 5 {
            tables[.super] = table("voltage-states5-sram")
            tables[.performance] = generation == 6 && blobs["voltage-states22-sram"] == nil
                ? tables[.super] : table("voltage-states22-sram")
        } else {
            tables[.performance] = table("voltage-states5-sram")
        }
        guard !counts.keys.allSatisfy({ tables[$0] == nil }) else { throw CPUFrequencyError.unsupported }
        return Self(generation: generation, coreCounts: counts, tables: tables)
    }

    static func generation(for brand: String) -> Int? {
        let words = brand.split(separator: " ")
        guard words.count >= 2, words[0] == "Apple", words[1].first == "M",
              let n = Int(words[1].dropFirst()), (1...6).contains(n) else { return nil }
        return n
    }

    static func decodeTable(_ data: Data, generation: Int) -> [Double]? {
        guard !data.isEmpty, data.count.isMultiple(of: 8), data.count <= 256 * 8 else { return nil }
        var frequencies = [Double]()
        for i in stride(from: data.startIndex, to: data.endIndex, by: 8) {
            let raw = UInt32(data[i]) | UInt32(data[i + 1]) << 8 | UInt32(data[i + 2]) << 16 | UInt32(data[i + 3]) << 24
            let mhz = Double(raw) / (generation < 4 ? 1_000_000 : 1_000)
            guard (1...10_000).contains(mhz), frequencies.last.map({ $0 < mhz }) != false else { return nil }
            frequencies.append(mhz)
        }
        return frequencies
    }
}
