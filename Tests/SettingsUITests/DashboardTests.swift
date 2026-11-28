import Foundation
@testable import SettingsUI
import XCTest

final class DashboardTests: XCTestCase {
    func testM1ProHardwarePresentation() {
        // IODeviceTree:/product, hw.perflevel{0,1} and IOAccelerator on the 2021 16-inch test Mac.
        let mac = DashboardHardware(productName: "MacBook Pro (16-inch, 2021)", model: "MacBookPro18,1",
                                    osVersion: .init(majorVersion: 27, minorVersion: 2, patchVersion: 1),
                                    processor: "Apple M1 Pro", physicalCores: 10, threads: 10,
                                    efficiencyCores: 2, performanceCores: 8, memoryBytes: 32 << 30,
                                    graphics: [.init(name: "Apple M1 Pro", cores: 16)])
        XCTAssertEqual(mac.title, "MacBook Pro (16-inch, 2021)")
        XCTAssertEqual(mac.modelYear, "2021")
        XCTAssertEqual(mac.osDescription, "macOS Golden Gate (27.2.1)")
        XCTAssertEqual(mac.processorDescription, "Apple M1 Pro\n10 cores, 10 threads\n2 efficiency cores\n8 performance cores")
        XCTAssertEqual(mac.graphics.first?.description, "Apple M1 Pro (16 cores)")
        XCTAssertNotNil(mac.memoryDescription)
    }

    func testUnavailableHardwareDoesNotBecomeZero() {
        let mac = DashboardHardware(memoryBytes: 0, uptime: .nan)
        XCTAssertNil(mac.processorDescription)
        XCTAssertNil(mac.memoryDescription)
        XCTAssertNil(mac.uptimeDescription)
        XCTAssertNil(mac.modelYear)
        XCTAssertTrue(mac.disks.isEmpty)
        XCTAssertEqual(DashboardHardware.Disk(name: "SSD", bytes: nil).description, "SSD")
        XCTAssertEqual(DashboardDisplay(name: "External", sizeMM: .zero, pixelWidth: 0, pixelHeight: 0,
                                        refreshRate: 0).description, "External")
        XCTAssertNil(DashboardHardwareReader.text(Data([0xFF, 0])))
        XCTAssertNil(DashboardHardwareReader.text(" \n "))
    }

    func testIntelFamilyWithoutProductNodeOrPerformanceLevels() {
        let mac = DashboardHardware(model: "MacBookPro15,1", processor: "Intel Core i7", physicalCores: 6, threads: 12)
        XCTAssertEqual(mac.title, "MacBook Pro")
        XCTAssertEqual(mac.processorDescription, "Intel Core i7\n6 cores, 12 threads")
        XCTAssertNil(mac.modelYear)
        XCTAssertEqual(DashboardHardwareReader.text(Data("Apple M1 Pro\0".utf8)), "Apple M1 Pro")
    }
}
