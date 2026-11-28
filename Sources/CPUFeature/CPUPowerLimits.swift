import Foundation
import IOKit.pwr_mgt

/// On-demand popup details. Unsupported keys are missing, rather than assumed to be unrestricted.
public struct CPUPowerLimits: Sendable {
    public let schedulerPercent: Int?
    public let speedPercent: Int?
    public let availableCPUs: Int?

    public static func read() -> Self? {
        var properties: Unmanaged<CFDictionary>?
        let status = IOPMCopyCPUPowerStatus(&properties)
        guard let dict = properties?.takeRetainedValue() as? [String: Any], status == kIOReturnSuccess else { return nil }
        func integer(_ key: String, range: ClosedRange<Int>) -> Int? {
            guard let number = dict[key] as? NSNumber, CFGetTypeID(number) == CFNumberGetTypeID(),
                  let value = Int(exactly: number.doubleValue), range.contains(value) else { return nil }
            return value
        }
        let scheduler = integer(kIOPMCPUPowerLimitSchedulerTimeKey, range: 0...100)
        let speed = integer(kIOPMCPUPowerLimitProcessorSpeedKey, range: 0...100)
        let cpus = integer(kIOPMCPUPowerLimitProcessorCountKey, range: 1...Int.max)
        guard scheduler != nil || speed != nil || cpus != nil else { return nil }
        return Self(schedulerPercent: scheduler, speedPercent: speed, availableCPUs: cpus)
    }
}
