import Foundation

/// Own the reader on one sampling queue; it keeps an SMC connection and metadata across ticks.
public final class SensorsReader {
    public static let defaultKey = "Average System Total"

    private let source: any SensorSource
    private let now: () -> TimeInterval
    private let catalog: SensorCatalog
    private let makeHID: () -> (any HIDSensorSource)?
    private var hid: (any HIDSensorSource)?
    private var triedHID = false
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
        try self.init(source: SMCDevice(), catalog: SensorCatalog(isM1: SensorCatalog.hostIsM1), makeHID: { HIDEventSensors() }, makeReport: makeReport,
                      now: { ProcessInfo.processInfo.systemUptime })
    }

    init(source: any SensorSource, catalog: SensorCatalog, makeHID: @escaping () -> (any HIDSensorSource)? = { nil },
         makeReport: @escaping () -> (any EnergyReporting)? = { nil }, now: @escaping () -> TimeInterval) {
        self.source = source
        self.catalog = catalog
        self.makeHID = makeHID
        self.now = now
        self.makeReport = makeReport
        powerSince = now()
    }

    public func read() throws -> SensorsSample { try read(selectedKey: Self.defaultKey) }

    /// Settings need names and units, not a new power baseline or a reading from every chip.
    public func inventory(includeUnknown: Bool, includeHID: Bool) throws -> [SensorReading] {
        // A user-requested rescan can find reconnected HID services; sampling ticks reuse them.
        triedHID = false
        configureHID(enabled: includeHID, needed: true)
        var keys = try detailKeys(includeUnknown: includeUnknown)
        if let energyReport { keys.formUnion(energyReport.availableKeys) }
        return keys.sorted().compactMap { key in
            guard let unit = catalog.unit(key) ?? hid?.units[key] else { return nil }
            let maximum = unit == .rpm && key != "Fastest fan" ? fanMaximum(key) : nil
            return SensorReading(key: key, name: catalog.names[key] ?? key, unit: unit, value: nil, maximumRPM: maximum)
        }
    }

    private func configureHID(enabled: Bool, needed: Bool) {
        if !enabled {
            hid = nil
            triedHID = false
        } else if needed && !triedHID {
            hid = makeHID()
            triedHID = true
        }
    }

    private func detailKeys(includeUnknown: Bool) throws -> Set<String> {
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
        guard let discovered else { return [] }
        var keys = discovered.details
        if includeUnknown { keys.formUnion(discovered.unknown) }
        if let hid { keys.formUnion(hid.units.keys) }
        return keys
    }

    public func read(selectedKey: String, additionalKeys: Set<String> = [], includeDetails: Bool = false,
                     includeUnknown: Bool = false, includeHID: Bool = false, stackKeys: [String] = [],
                     hiddenKeys: Set<String> = []) throws -> SensorsSample {
        var requested = additionalKeys
        requested.insert(selectedKey)
        var positions: [String: Int] = [:]
        for key in stackKeys where positions[key] == nil {
            if includeUnknown || key.utf8.count != 4 || catalog.names[key] != nil || catalog.unit(key) == .rpm {
                positions[key] = positions.count
            }
        }
        requested.formUnion(positions.keys)
        configureHID(enabled: includeHID, needed: includeHID && (includeDetails || requested.contains {
            catalog.unit($0) == nil && HIDEventSensors.validKey($0)
        }))
        var popupKeys: Set<String> = []
        if includeDetails {
            popupKeys = try detailKeys(includeUnknown: includeUnknown)
            if let energyReport { popupKeys.formUnion(energyReport.availableKeys) }
            popupKeys.subtract(hiddenKeys)
            requested.formUnion(popupKeys)
        }
        var reportWatts: [String: Double] = [:]
        if !requested.isDisjoint(with: EnergyReport.keys), let energyReport {
            reportWatts = energyReport.watts(at: now())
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
        var stack = [SensorReading?](repeating: nil, count: positions.count)
        for key in requested.sorted() {
            guard let unit = catalog.unit(key) ?? hid?.units[key] else { continue }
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
                if catalog.unit(key) == nil {
                    value = catalog.validated(hid?.value(key), key: key, unit: unit)
                } else {
                    value = physical(key)
                }
                if unit == .rpm, value != nil { maxRPM = fanMaximum(key) }
            }
            let reading = SensorReading(key: key, name: catalog.names[key] ?? key, unit: unit,
                                        value: value, maximumRPM: maxRPM, inPopupInventory: popupKeys.contains(key))
            readings.append(reading)
            if let position = positions[key] { stack[position] = reading }
        }
        return SensorsSample(selected: readings.first { $0.key == selectedKey }, readings: readings,
                             stack: stack.compactMap { $0 })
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
