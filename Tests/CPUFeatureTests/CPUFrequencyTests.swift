import Foundation
import XCTest
@testable import CPUFeature

final class CPUFrequencyTests: XCTestCase {
    // Channel/state spelling from M1 Pro IOReport. Short synthetic tables make weighted MHz exact.
    private func row(_ name: String, _ low: Int64 = 1, _ high: Int64 = 3) -> FrequencyChannel {
        .init(name: name, states: [("IDLE", 999), ("V0P1", low), ("V1P0", high)])
    }

    func testM1PerCoreRowsOnly() {
        let calibration = FrequencyCalibration(generation: 1, coreCounts: [.efficiency: 1, .performance: 2],
                                               tables: [.efficiency: [600, 1000], .performance: [2000, 3000]])
        let sample = calibration.sample([row("ECPU000"), row("PCPU000"), row("PCPU010", 3, 1),
                                         row("ECPU"), row("PCPU"), row("MCPU000"), row("ECPM000")])
        XCTAssertEqual(sample.eCoreMHz, 900)
        XCTAssertEqual(sample.pCoreMHz, 2500)
        XCTAssertNil(sample.sCoreMHz)
        XCTAssertEqual(sample.valueMHz, 5900.0 / 3)
    }

    func testM5ClusterRoles() {
        // Stats Kit/SystemKit maps E:1, M:22, P:5 on M5+. PCPU is super, not performance.
        let calibration = FrequencyCalibration(generation: 5, coreCounts: [.efficiency: 1, .performance: 1, .super: 1],
                                               tables: [.efficiency: [400, 800], .performance: [1000, 2000], .super: [2500, 3500]])
        let sample = calibration.sample([row("ECPU000"), row("MCPU000"), row("PCPU000")])
        XCTAssertEqual(sample.eCoreMHz, 700)
        XCTAssertEqual(sample.pCoreMHz, 1750)
        XCTAssertEqual(sample.sCoreMHz, 3250)
        XCTAssertEqual(sample.valueMHz, 1900)
    }

    func testMissingMalformedAndIdleAreNotMinimumFrequency() {
        let calibration = FrequencyCalibration(generation: 2, coreCounts: [.efficiency: 1, .performance: 1],
                                               tables: [.efficiency: [600, 800], .performance: [2000, 3000]])
        let invalid: [[FrequencyChannel]] = [
            [], [row("PCPU000", 0, 0)], [row("PCPU000", -1, 1)], [row("PCPU000"), row("PCPU000")],
            [.init(name: "PCPU000", states: [("IDLE", 12), ("V0P0", 8)])],
            [.init(name: "PCPU000", states: [("V1P0", 1), ("V0P1", 2)])],
            [.init(name: "PCPU000", states: [("UNKNOWN", 1), ("V1P0", 2)])],
        ]
        for rows in invalid {
            let sample = calibration.sample([row("ECPU000")] + rows)
            XCTAssertEqual(sample.eCoreMHz, 750)
            XCTAssertNil(sample.pCoreMHz)
            XCTAssertNil(sample.valueMHz)
        }
    }

    func testPMGRTableUnitsAndIncompleteRecords() {
        // Kit/helpers.convertCFDataToArr: [little-endian frequency, voltage], 4 bytes each.
        func data(_ first: UInt32, _ second: UInt32) -> Data {
            [first, 900, second, 1000].reduce(into: Data()) { result, v in
                withUnsafeBytes(of: v.littleEndian) { result.append(contentsOf: $0) }
            }
        }
        let hz = data(600_000_000, 3_200_000_000)
        let khz = data(600_000, 4_200_000)
        XCTAssertEqual(FrequencyCalibration.decodeTable(hz, generation: 1), [600, 3200])
        XCTAssertEqual(FrequencyCalibration.decodeTable(khz, generation: 5), [600, 4200])
        XCTAssertNil(FrequencyCalibration.decodeTable(hz.dropLast(), generation: 1))
        XCTAssertNil(FrequencyCalibration.decodeTable(data(0, 0), generation: 5))
        XCTAssertNil(FrequencyCalibration.decodeTable(data(1000, 900), generation: 5))
        XCTAssertEqual(FrequencyCalibration.generation(for: "Apple M1 Pro"), 1)
        XCTAssertNil(FrequencyCalibration.generation(for: "Apple M99"))
        XCTAssertNil(FrequencyCalibration.generation(for: "Apple A18 Pro"))
    }
}
