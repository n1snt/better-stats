import Foundation
#if arch(arm64)
import CCPUReport
#endif

/// Keep this reader only while frequency is requested. Its first read establishes a baseline.
public final class CPUFrequencyReader {
    #if arch(arm64)
    private let calibration: FrequencyCalibration
    private let subscription: CFTypeRef
    private let channels: CFMutableDictionary
    private var previous: CFDictionary?
    #endif

    public init() throws {
        #if arch(arm64)
        calibration = try FrequencyCalibration.discover()
        guard let group = IOReportCopyChannelsInGroup("CPU Stats" as CFString, "CPU Core Performance States" as CFString, 0, 0, 0),
              let channels = CFDictionaryCreateMutableCopy(nil, 0, group) else { throw CPUFrequencyError.missingChannels }
        var subscribed: Unmanaged<CFMutableDictionary>?
        let subscription = IOReportCreateSubscription(nil, channels, &subscribed, 0, nil)
        guard let selected = subscribed?.takeRetainedValue(), let subscription else { throw CPUFrequencyError.missingChannels }
        self.channels = selected
        self.subscription = subscription
        #else
        throw CPUFrequencyError.unsupported
        #endif
    }

    public func read() throws -> CPUFrequencySample {
        #if arch(arm64)
        guard let next = IOReportCreateSamples(subscription, channels, nil) else {
            previous = nil
            throw CPUFrequencyError.missingSnapshot
        }
        defer { previous = next }
        guard let previous else { throw CPUReadError.noInterval }
        guard let delta = IOReportCreateSamplesDelta(previous, next, nil),
              let entries = (delta as NSDictionary)["IOReportChannels"] as? [NSDictionary] else {
            throw CPUFrequencyError.missingSnapshot
        }
        let samples: [FrequencyChannel] = entries.compactMap { entry in
            let channel = entry as CFDictionary
            guard IOReportChannelGetGroup(channel) as String? == "CPU Stats",
                  IOReportChannelGetSubGroup(channel) as String? == "CPU Core Performance States",
                  let name = IOReportChannelGetChannelName(channel) as String? else { return nil }
            let count = IOReportStateGetCount(channel)
            guard count > 0, count <= 259 else { return nil }
            var states: [(String, Int64)] = []
            states.reserveCapacity(Int(count))
            for i in 0..<count {
                guard let label = IOReportStateGetNameForIndex(channel, i) as String? else { return nil }
                states.append((label, IOReportStateGetResidency(channel, i)))
            }
            return FrequencyChannel(name: name, states: states)
        }
        return calibration.sample(samples)
        #else
        throw CPUFrequencyError.unsupported
        #endif
    }
}
