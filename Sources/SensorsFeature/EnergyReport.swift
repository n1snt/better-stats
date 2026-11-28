// Energy Model channel names and signatures from Stats/Modules/Sensors (MIT, see SensorCatalog.swift).
import Foundation

/// IOReport is private and its channel set varies by machine. Resolve it only when requested.
private final class ReportLibrary {
    private let handle: UnsafeMutableRawPointer
    init?() {
        guard let handle = dlopen("/usr/lib/libIOReport.dylib", RTLD_LOCAL | RTLD_LAZY) else { return nil }
        self.handle = handle
    }
    deinit { dlclose(handle) }
    func symbol<T>(_ name: String, as: T.Type) -> T? {
        dlsym(handle, name).map { unsafeBitCast($0, to: T.self) }
    }
}

protocol EnergyReporting {
    var availableKeys: Set<String> { get }
    func watts(at time: Double) -> [String: Double]
}

final class EnergyReport: EnergyReporting {
    static let keys: Set<String> = ["CPU Power", "GPU Power", "ANE Power", "RAM Power", "PCI Power"]
    private typealias CopyChannels = @convention(c) (CFString?, CFString?, UInt64, UInt64, UInt64) -> Unmanaged<CFDictionary>?
    private typealias Subscribe = @convention(c) (UnsafeRawPointer?, CFMutableDictionary, UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>, UInt64, CFTypeRef?) -> Unmanaged<CFTypeRef>?
    private typealias Sample = @convention(c) (CFTypeRef, CFMutableDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias Text = @convention(c) (CFDictionary) -> Unmanaged<CFString>?
    private typealias Integer = @convention(c) (CFDictionary, Int32) -> Int64
    private let library: ReportLibrary
    private let channels: CFMutableDictionary
    private let subscription: CFTypeRef
    private let sample: Sample, name: Text, unit: Text, value: Integer
    private var last: (joules: [String: Double], time: Double)?
    let availableKeys: Set<String>

    private static func sensorKey(_ name: String) -> String? {
        if name.hasSuffix("CPU Energy") { return "CPU Power" }
        if name.hasSuffix("GPU Energy") { return "GPU Power" }
        if name.hasPrefix("ANE") { return "ANE Power" }
        if name.hasPrefix("DRAM") { return "RAM Power" }
        if name.hasPrefix("PCI"), name.hasSuffix("Energy") { return "PCI Power" }
        return nil
    }

    init?() {
        guard let library = ReportLibrary(),
              let copy = library.symbol("IOReportCopyChannelsInGroup", as: CopyChannels.self),
              let subscribe = library.symbol("IOReportCreateSubscription", as: Subscribe.self),
              let sample = library.symbol("IOReportCreateSamples", as: Sample.self),
              let name = library.symbol("IOReportChannelGetChannelName", as: Text.self),
              let unit = library.symbol("IOReportChannelGetUnitLabel", as: Text.self),
              let value = library.symbol("IOReportSimpleGetIntegerValue", as: Integer.self),
              let energy = copy("Energy Model" as CFString, nil, 0, 0, 0)?.takeRetainedValue(),
              let channels = CFDictionaryCreateMutableCopy(nil, 0, energy) else { return nil }
        var subscribed: Unmanaged<CFMutableDictionary>?
        let token = subscribe(nil, channels, &subscribed, 0, nil)?.takeRetainedValue()
        subscribed?.release()
        guard let token else { return nil }
        self.library = library
        self.channels = channels
        subscription = token
        self.sample = sample
        self.name = name
        self.unit = unit
        self.value = value
        let items = (channels as NSDictionary)["IOReportChannels"] as? [NSDictionary] ?? []
        availableKeys = Set(items.compactMap { item in
            guard let label = name(item as CFDictionary)?.takeUnretainedValue() as String? else { return nil }
            return Self.sensorKey(label)
        })
    }

    func watts(at time: Double) -> [String: Double] {
        guard let frame = sample(subscription, channels, nil)?.takeRetainedValue(),
              let items = (frame as NSDictionary)["IOReportChannels"] as? [NSDictionary] else { last = nil; return [:] }
        var joules: [String: Double] = [:]
        for item in items {
            let channel = item as CFDictionary
            guard let name = name(channel)?.takeUnretainedValue() as String?, let key = Self.sensorKey(name),
                  let unit = unit(channel)?.takeUnretainedValue() as String? else { continue }
            let scale: Double
            switch unit {
            case "mJ": scale = 1e3
            case "uJ": scale = 1e6
            case "nJ": scale = 1e9
            default: continue
            }
            let counter = value(channel, 0)
            if counter >= 0 { joules[key] = Double(counter) / scale }
        }
        defer { last = (joules, time) }
        guard let last else { return [:] }
        return Self.rates(joules, since: last.joules, seconds: time - last.time)
    }

    static func rates(_ joules: [String: Double], since previous: [String: Double], seconds: Double) -> [String: Double] {
        guard seconds.isFinite, seconds > 0 else { return [:] }
        var watts: [String: Double] = [:]
        for (key, value) in joules {
            guard let old = previous[key], value >= old else { continue }
            let power = (value - old) / seconds
            if power.isFinite { watts[key] = power }
        }
        return watts
    }
}
