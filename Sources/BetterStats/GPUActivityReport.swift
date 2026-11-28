import Foundation
import MonitoringCore
#if arch(arm64)
import CCPUReport
#endif

/// A rate requires the same counters on both sides of the interval. A disappearance or reset is a gap.
struct GPUCounterSeries {
    struct ID: Hashable { let driver, channel: UInt64 }
    struct Value { let count: Int64, divisor: Double }
    private var previous: ([ID: Value], UInt64)?

    mutating func rate(_ counters: [ID: Value], at now: UInt64, expecting count: Int) -> Double? {
        guard count > 0, counters.count == count,
              counters.values.allSatisfy({ $0.count >= 0 && $0.divisor.isFinite && $0.divisor > 0 }) else { previous = nil; return nil }
        defer { previous = (counters, now) }
        guard let (old, start) = previous, now > start else { return nil }
        var delta = 0.0
        for (id, next) in counters {
            guard let last = old[id], last.divisor == next.divisor, next.count >= last.count else { return nil }
            delta += Double(next.count - last.count) / next.divisor
        }
        let rate = delta / (Double(now - start) / 1e9)
        return rate.isFinite ? rate : nil
    }

    static func jouleDivisor(_ label: String?) -> Double? {
        switch label?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "j": 1
        case "mj": 1e3
        case "uj", "µj", "μj": 1e6
        case "nj": 1e9
        case "pj": 1e12
        default: nil
        }
    }
}

#if arch(arm64)
/// Subscribe only to simple display-swap and ANE energy counters, not the whole Energy Model.
final class GPUActivityReport {
    private enum Kind { case frames, energy }
    private let channels: CFMutableDictionary, subscription: CFTypeRef
    private let descriptors: [GPUCounterSeries.ID: (Kind, Double)]
    private let frameCount, energyCount: Int
    private var frames = GPUCounterSeries(), energy = GPUCounterSeries()

    init?() {
        let groups = ["DCP", "DCP0", "DCPEXT0", "DCPEXT1", "DCPEXT2", "DCPEXT3", "Energy Model"]
        var selected: [NSDictionary] = []
        var schema: [GPUCounterSeries.ID: (Kind, Double)] = [:]
        var frameCount = 0, energyCount = 0
        var validFrames = true, validEnergy = true
        var base: CFMutableDictionary?
        for group in groups {
            let isEnergy = group == "Energy Model"
            guard let dict = IOReportCopyChannelsInGroup(group as CFString, isEnergy ? nil : "swap" as CFString, 0, 0, 0),
                  let items = (dict as NSDictionary)["IOReportChannels"] as? [NSDictionary] else { continue }
            for entry in items {
                let channel = entry as CFDictionary
                guard IOReportChannelGetGroup(channel) as String? == group,
                      isEnergy ? (IOReportChannelGetChannelName(channel) as String?)?.hasPrefix("ANE") == true
                               : IOReportChannelGetSubGroup(channel) as String? == "swap" else { continue }
                guard IOReportChannelGetFormat(channel) == 1, let id = Self.id(entry) else {
                    if isEnergy { validEnergy = false } else { validFrames = false }
                    continue
                }
                guard schema[id] == nil else { continue }
                if isEnergy {
                    guard let unit = GPUCounterSeries.jouleDivisor(IOReportChannelGetUnitLabel(channel) as String?) else {
                        validEnergy = false
                        continue
                    }
                    schema[id] = (.energy, unit)
                    energyCount += 1
                } else {
                    schema[id] = (.frames, 1)
                    frameCount += 1
                }
                selected.append(entry)
                if base == nil { base = CFDictionaryCreateMutableCopy(nil, 0, dict) }
            }
        }
        guard let base, !selected.isEmpty else { return nil }
        (base as NSMutableDictionary)["IOReportChannels"] = selected
        var subscribed: Unmanaged<CFMutableDictionary>?
        let token = IOReportCreateSubscription(nil, base, &subscribed, 0, nil)
        defer { subscribed?.release() }
        guard let token else { return nil }
        channels = base
        subscription = token
        descriptors = schema
        self.frameCount = validFrames ? frameCount : 0
        self.energyCount = validEnergy ? energyCount : 0
    }

    func read() -> (fps: Double?, aneWatts: Double?) {
        var swaps: [GPUCounterSeries.ID: GPUCounterSeries.Value] = [:], joules = swaps
        if let snapshot = IOReportCreateSamples(subscription, channels, nil),
           let items = (snapshot as NSDictionary)["IOReportChannels"] as? [NSDictionary] {
            for item in items {
                guard let id = Self.id(item), let (kind, divisor) = descriptors[id] else { continue }
                let count = IOReportSimpleGetIntegerValue(item as CFDictionary, 0)
                let value = GPUCounterSeries.Value(count: count, divisor: divisor)
                switch kind { case .energy: joules[id] = value; case .frames: swaps[id] = value }
            }
        }
        let now = DispatchTime.now().uptimeNanoseconds
        return (frames.rate(swaps, at: now, expecting: frameCount), energy.rate(joules, at: now, expecting: energyCount))
    }

    private static func id(_ entry: NSDictionary) -> GPUCounterSeries.ID? {
        guard let driver = hardwareCounter(entry["DriverID"]), let legend = entry["LegendChannel"] as? [Any],
              let channel = hardwareCounter(legend.first) else { return nil }
        return .init(driver: driver, channel: channel)
    }
}
#endif
