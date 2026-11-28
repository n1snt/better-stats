import XCTest
@testable import SensorsFeature

private final class FakeSMC: SensorSource {
    var entries = ["PSTR": 12.0, "Tp09": 42, "Tp0T": 50, "F0Ac": 0, "F0Mx": 5000, "Tzzz": 60]
    var failures: Set<String> = []
    var reads: [String] = []
    var enumerations = 0
    var time = 0.0
    func value(_ key: String) -> Double? {
        reads.append(key)
        return failures.contains(key) ? nil : entries[key]
    }
    func isAbsent(_ key: String) -> Bool { entries[key] == nil }
    func keys() -> [String] { enumerations += 1; return Array(entries.keys) }
    func reader() -> SensorsReader { SensorsReader(source: self, catalog: .init(isM1: true), now: { self.time }) }
}

final class SensorsReaderTests: XCTestCase {
    func testSettingsInventoryDoesNotReadSensorsAndDoesNotIncludeMissingSelection() throws {
        let smc = FakeSMC(), reader = smc.reader()
        let names = try reader.inventory(includeUnknown: false, includeHID: false)
        XCTAssertFalse(names.contains { $0.key == "Tzzz" })
        XCTAssertTrue(names.allSatisfy { $0.value == nil })
        XCTAssertTrue(try reader.inventory(includeUnknown: true, includeHID: false).contains { $0.key == "Tzzz" })
        XCTAssertEqual(smc.enumerations, 1)
        XCTAssertEqual(smc.reads, ["F0Mx"]) // Cached fan metadata for percentage alerts; no live samples.
    }

    func testReconnectedHIDSensorReturnsToItsPlaceAfterInventoryRescan() throws {
        final class HID: HIDSensorSource {
            let units: [String: SensorUnit] = ["NAND CH0 temp": .celsius]
            func value(_ key: String) -> Double? { 52 }
        }
        let smc = FakeSMC(), order = ["Tp09", "NAND CH0 temp", "F0Ac"]
        var attached = true
        var discoveries = 0
        let reader = SensorsReader(source: smc, catalog: .init(isM1: true),
                                   makeHID: { discoveries += 1; return attached ? HID() : nil }, now: { smc.time })
        for connected in [true, false, true] {
            attached = connected
            _ = try reader.inventory(includeUnknown: false, includeHID: true)
            let sample = try reader.read(selectedKey: "Tp09", includeHID: true, stackKeys: order)
            XCTAssertEqual(sample.stack.map(\.key), connected ? order : ["Tp09", "F0Ac"])
        }
        XCTAssertEqual(discoveries, 3)
        XCTAssertEqual(smc.enumerations, 1)
    }

    // Discovery categories and event types follow Stats/Modules/Sensors/readers.swift.
    func testHIDAndStackReadOnlyRequestedKeysWithoutInventoryScans() throws {
        final class HID: HIDSensorSource {
            let units: [String: SensorUnit] = ["NAND CH0 temp": .celsius, "Device supply": .volts]
            var values = ["NAND CH0 temp": 52.0, "Device supply": Double.nan]
            var reads: [String] = []
            func value(_ key: String) -> Double? { reads.append(key); return values[key] }
        }
        let smc = FakeSMC(), hid = HID()
        var opened = 0
        let reader = SensorsReader(source: smc, catalog: .init(isM1: true),
                                   makeHID: { opened += 1; return hid }, now: { smc.time })
        _ = try reader.read(selectedKey: "Tp09", includeHID: true)
        XCTAssertEqual(opened, 0)
        let stacked = try reader.read(selectedKey: "Tp09", includeHID: true, stackKeys: ["Tp09", "NAND CH0 temp", "Tzzz", "Tp09"])
        XCTAssertEqual(stacked.stack.map(\.key), ["Tp09", "NAND CH0 temp"])
        XCTAssertEqual(stacked.stack.map(\.value), [42, 52])
        XCTAssertEqual(smc.reads, ["Tp09", "Tp09"])
        XCTAssertEqual(smc.enumerations, 0)
        XCTAssertEqual(hid.reads, ["NAND CH0 temp"])
        let popup = try reader.read(selectedKey: "Device supply", includeDetails: true, includeUnknown: true, includeHID: true,
                                    hiddenKeys: ["Tp09", "NAND CH0 temp", "Average CPU", "Hottest CPU"])
        XCTAssertEqual(hid.reads, ["NAND CH0 temp", "Device supply"])
        XCTAssertEqual(opened, 1)
        XCTAssertNil(popup.selected?.value)
        XCTAssertFalse(popup.readings.contains { $0.key == "Tp09" })
        XCTAssertTrue(popup.readings.contains { $0.key == "Tzzz" })
        let selectedUnknown = try reader.read(selectedKey: "Tzzz", includeDetails: true)
        XCTAssertEqual(selectedUnknown.selected?.value, 60)
        XCTAssertEqual(selectedUnknown.selected?.inPopupInventory, false)
        XCTAssertNil(try reader.read(selectedKey: "NAND CH0 temp", includeHID: false).selected)
    }

    func testTemperatureOnlyReadPreservesPowerBaselines() throws {
        final class Report: EnergyReporting {
            let availableKeys: Set<String> = ["CPU Power"]
            var times: [Double] = []
            func watts(at time: Double) -> [String: Double] {
                defer { times.append(time) }
                guard let last = times.last else { return [:] }
                return ["CPU Power": 30 / (time - last)]
            }
        }
        let smc = FakeSMC(), report = Report()
        var subscriptions = 0
        let reader = SensorsReader(source: smc, catalog: .init(isM1: true), makeReport: {
            subscriptions += 1
            return report
        }, now: { smc.time })

        smc.time = 1
        XCTAssertEqual(try reader.read(selectedKey: "PSTR", additionalKeys: ["CPU Power"]).selected?.value, 12)
        smc.time = 2
        XCTAssertEqual(try reader.read(selectedKey: "Tp09").selected?.value, 42)
        smc.time = 4
        smc.entries["PSTR"] = 24
        let result = try reader.read(selectedKey: "CPU Power", additionalKeys: [SensorsReader.defaultKey, "Total System Consumption"])
        XCTAssertEqual(result.selected?.value, 10)
        XCTAssertEqual(result.readings.first { $0.key == SensorsReader.defaultKey }?.value, 21)
        XCTAssertEqual(result.readings.first { $0.key == "Total System Consumption" }?.value, 84.0 / 3600)
        XCTAssertEqual(subscriptions, 1)
        XCTAssertEqual(report.times, [1, 4])
        XCTAssertEqual(smc.reads, ["PSTR", "Tp09", "PSTR"])
    }

    func testReportRatesSkipMissingAndRegressedCounters() {
        let old = ["CPU Power": 14.0, "GPU Power": 5, "ANE Power": 1]
        let new = ["CPU Power": 17.0, "GPU Power": 4, "RAM Power": 3, "ANE Power": 1]
        XCTAssertEqual(EnergyReport.rates(new, since: old, seconds: 2), ["CPU Power": 1.5, "ANE Power": 0])
        XCTAssertEqual(EnergyReport.rates(new, since: old, seconds: 0), [:])
    }

    func testDefaultIsATimeWeightedPowerAverage() throws {
        let smc = FakeSMC(), reader = smc.reader()
        smc.time = 1
        XCTAssertEqual(try reader.read().selected?.value, 12)
        smc.time = 4
        smc.entries["PSTR"] = 24
        let sample = try reader.read(selectedKey: SensorsReader.defaultKey,
                                     additionalKeys: ["PSTR", "Total System Consumption"])
        // Reference: Stats/Modules/Sensors/readers.swift integrates PSTR * seconds / 3600.
        XCTAssertEqual(sample.selected?.value, (12 + 3*24) / 4)
        XCTAssertEqual(sample.readings.first { $0.key == "Total System Consumption" }?.value, 84.0 / 3600)
        XCTAssertEqual(smc.reads, ["PSTR","PSTR"])
        XCTAssertEqual(smc.enumerations, 0)
    }

    func testGapsDoNotContributeEnergyOrStaleValues() throws {
        let smc = FakeSMC(), reader = smc.reader()
        smc.time = 1
        _ = try reader.read()
        smc.time = 2
        smc.failures = ["PSTR"]
        XCTAssertNil(try reader.read().selected?.value)
        smc.failures = []
        smc.time = 300
        smc.entries["PSTR"] = 36
        XCTAssertNil(try reader.read().selected?.value)
        smc.time = 301
        XCTAssertEqual(try reader.read().selected?.value, 24)
    }

    func testSelectedKeyAndDetailsShareOneReadPerSample() throws {
        let smc = FakeSMC(), reader = smc.reader()
        XCTAssertEqual(try reader.read(selectedKey: "Tp09").selected?.value, 42)
        XCTAssertEqual(smc.reads, ["Tp09"])
        XCTAssertEqual(smc.enumerations, 0)
        smc.reads = []
        let details = try reader.read(selectedKey: "Average CPU", includeDetails: true)
        XCTAssertEqual(details.selected?.value, 46)
        XCTAssertNil(details.readings.first { $0.key == "Tzzz" })
        let fan = details.readings.first { $0.key == "F0Ac" }
        XCTAssertEqual(fan?.value, 0)
        XCTAssertEqual(fan?.maximumRPM, 5000)
        XCTAssertEqual(Set(smc.reads).count, smc.reads.count)
        smc.reads = []
        let expanded = try reader.read(selectedKey: "PSTR", includeDetails: true, includeUnknown: true)
        XCTAssertEqual(expanded.readings.first { $0.key == "Tzzz" }?.value, 60)
        XCTAssertFalse(smc.reads.contains("F0Mx"))
        XCTAssertEqual(smc.enumerations, 1)
    }

    func testInvalidCpuDoesNotBecomeAReadingOrAnAverage() throws {
        let smc = FakeSMC(), reader = smc.reader()
        smc.entries["Tp09"] = 124
        let sample = try reader.read(selectedKey: "Average CPU", additionalKeys: ["Tp09","Hottest CPU"])
        XCTAssertTrue(sample.readings.allSatisfy { $0.value == nil })
        XCTAssertEqual(smc.enumerations, 0)
    }

    func testMissingIsNotZeroAndMalformedSettingsNeverReachDevice() throws {
        let smc = FakeSMC(), reader = smc.reader()
        smc.failures = ["F0Ac"]
        XCTAssertNil(try reader.read(selectedKey: "F0Ac").selected?.value)
        smc.failures = []
        XCTAssertEqual(try reader.read(selectedKey: "F0Ac").selected?.value, 0)
        smc.reads = []
        for key in ["TéA", "F0md", "T\u{0}11", "not a sensor"] {
            XCTAssertNil(try reader.read(selectedKey: key).selected)
        }
        XCTAssertTrue(smc.reads.isEmpty)
    }
}
