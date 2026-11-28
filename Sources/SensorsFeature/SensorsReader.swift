import Foundation

/// Own the reader on one sampling queue; it keeps an SMC connection and metadata across ticks.
public final class SensorsReader {
    public static let defaultKey = "Average System Total"

    private let source: any SensorSource
    private let now: () -> TimeInterval
    private let catalog: SensorCatalog
    private let makeReport: () -> (any EnergyReporting)?
    private lazy var energyReport = makeReport()
    private var discovered: (keys: Set<String>, details: Set<String>, unknown: Set<String>, fans: [String])?
    private var maximumRPM: [String: Double] = [:]
    private var powerSince: TimeInterval?
    private var wattSeconds = 0.0
    private var measuredSeconds = 0.0

    public convenience init() throws {
        #if arch(arm64)
        let makeReport: () -> (any EnergyReporting)? = { EnergyReport() }
        #else
        let makeReport: () -> (any EnergyReporting)? = { nil }
        #endif
        try self.init(source: SMCDevice(), catalog: SensorCatalog(isM1: SensorCatalog.hostIsM1), makeReport: makeReport,
                      now: { ProcessInfo.processInfo.systemUptime })
    }

    init(source: any SensorSource, catalog: SensorCatalog, makeReport: @escaping () -> (any EnergyReporting)? = { nil }, now: @escaping () -> TimeInterval) {
        self.source = source
        self.catalog = catalog
        self.now = now
        self.makeReport = makeReport
        powerSince = now()
    }

    public func read() throws -> SensorsSample { try read(selectedKey: Self.defaultKey) }

    public func read(selectedKey: String, additionalKeys: Set<String> = [], includeDetails: Bool = false,
                     includeUnknown: Bool = false) throws -> SensorsSample {
        var requested = additionalKeys
        requested.insert(selectedKey)
        if includeDetails {
            if discovered == nil {
                let keys = Set(try source.keys().filter { catalog.unit($0) != nil })
                let fans = keys.filter { catalog.unit($0) == .rpm }.sorted()
                var details = keys.intersection(catalog.names.keys).union(fans)
                let unknown = keys.subtracting(details)
                if keys.contains("PSTR") { details.formUnion([Self.defaultKey, "Total System Consumption"]) }
                if !keys.isDisjoint(with: catalog.cpu) { details.formUnion(["Average CPU", "Hottest CPU"]) }
                if !keys.isDisjoint(with: catalog.gpu) { details.formUnion(["Average GPU", "Hottest GPU"]) }
                if fans.count > 1 { details.insert("Fastest fan") }
                discovered = (keys, details, unknown, fans)
            }
            if let discovered {
                requested.formUnion(discovered.details)
                if includeUnknown { requested.formUnion(discovered.unknown) }
            }
        }
        var reportWatts: [String: Double] = [:]
        if includeDetails || !requested.isDisjoint(with: EnergyReport.keys), let energyReport {
            reportWatts = energyReport.watts(at: now())
            if includeDetails { requested.formUnion(EnergyReport.keys) }
        }

        // nil values are cached, too: a popup and an alert see the exact same sample.
        var values: [String: Double?] = [:]
        func physical(_ key: String) -> Double? {
            if let cached = values[key] { return cached }
            guard let unit = catalog.unit(key) else { return nil }
            let value = catalog.validated(source.value(key), key: key, unit: unit)
            values.updateValue(value, forKey: key)
            return value
        }
        func aggregate(_ candidates: [String], maximum: Bool, minimumCount: Int = 1) -> Double? {
            var present: [Double] = []
            for key in candidates where discovered?.keys.contains(key) ?? !source.isAbsent(key) {
                if let value = physical(key) { present.append(value) }
                else if discovered?.keys.contains(key) == true || !source.isAbsent(key) { return nil }
            }
            guard present.count >= minimumCount else { return nil }
            return maximum ? present.max() : present.reduce(0, +) / Double(present.count)
        }
        let needsPower = !requested.isDisjoint(with: ["PSTR", Self.defaultKey, "Total System Consumption"])
        let summary = needsPower ? integrate(physical("PSTR")) : nil
        var readings: [SensorReading] = []
        for key in requested.sorted() {
            guard let unit = catalog.unit(key) else { continue }
            var maxRPM: Double?
            let value: Double?
            switch key {
            case _ where EnergyReport.keys.contains(key): value = reportWatts[key]
            case Self.defaultKey: value = summary?.watts
            case "Total System Consumption": value = summary?.wattHours
            case "Average CPU", "Hottest CPU": value = aggregate(catalog.cpu, maximum: key == "Hottest CPU")
            case "Average GPU", "Hottest GPU": value = aggregate(catalog.gpu, maximum: key == "Hottest GPU")
            case "Fastest fan":
                let fanKeys = discovered?.fans ?? (0..<10).map { "F\($0)Ac" }
                value = aggregate(fanKeys, maximum: true, minimumCount: 2)
                if let value, let fastest = fanKeys.first(where: { physical($0) == value }) { maxRPM = fanMaximum(fastest) }
            default:
                value = physical(key)
                if unit == .rpm, value != nil { maxRPM = fanMaximum(key) }
            }
            readings.append(SensorReading(key: key, name: catalog.names[key] ?? key, unit: unit,
                                          value: value, maximumRPM: maxRPM))
        }
        return SensorsSample(selected: readings.first { $0.key == selectedKey }, readings: readings)
    }

    private func fanMaximum(_ key: String) -> Double? {
        if let cached = maximumRPM[key] { return cached }
        guard let speed = source.value(String(key.prefix(2)) + "Mx"),
              speed > 0, speed <= 65535 else { return nil }
        maximumRPM[key] = speed
        return speed
    }

    private func integrate(_ watts: Double?) -> (watts: Double, wattHours: Double)? {
        guard let watts else { powerSince = nil; return nil }
        let end = now()
        defer { powerSince = end }
        guard end.isFinite, let start = powerSince, end > start else { return nil }
        let seconds = end - start
        let energy = wattSeconds + watts * seconds
        let duration = measuredSeconds + seconds
        guard energy.isFinite, duration.isFinite else { return nil }
        wattSeconds = energy
        measuredSeconds = duration
        return (energy / duration, energy / 3600)
    }
}
