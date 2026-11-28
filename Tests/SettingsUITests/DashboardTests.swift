import SwiftUI
@testable import SettingsUI
import XCTest

final class DashboardTests: XCTestCase {
    @MainActor
    func testHardwareRowsPreserveValuesAtNarrowAndWideWidths() throws {
        _ = NSApplication.shared
        // SwiftUI creates the offscreen AX tree on demand; don't change system accessibility settings.
        let key = "AXEnhancedUserInterface"
        let previous = NSApp.perform(NSSelectorFromString("accessibilityAttributeValue:"), with: key)?.takeUnretainedValue()
        let setter = NSSelectorFromString("accessibilitySetValue:forAttribute:")
        NSApp.perform(setter, with: true, with: key)
        defer { NSApp.perform(setter, with: previous, with: key) }
        // Synthetic Intel Mac with two displays and no available memory reading.
        let mac = DashboardHardware(model: "MacBookPro15,1", processor: "Intel Core i7", physicalCores: 6, threads: 12)
        let displays = ["Built-in Retina Display", "External Studio Display"].map {
            DashboardDisplay(name: $0, sizeMM: nil, pixelWidth: 2560, pixelHeight: 1600, refreshRate: 60)
        }
        for width: CGFloat in [300, 520] {
            let view = NSHostingView(rootView: VStack {
                DashboardDetails(hardware: mac, displays: displays, compact: width < 430)
            })
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 820),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.contentView = view
            window.layoutIfNeeded()
            _ = window.accessibilityChildren()
            var rows: [String: AnyObject] = [:]
            var seen = Set<ObjectIdentifier>()
            func visit(_ node: AnyObject) {
                guard seen.insert(ObjectIdentifier(node)).inserted else { return }
                if let label = node.accessibilityLabel?() { rows[label] = node }
                for child in node.accessibilityChildren?() ?? [] { visit(child as AnyObject) }
                for child in (node as? NSView)?.subviews ?? [] { visit(child) }
            }
            visit(view)
            for (label, expected) in [("Processor", "Intel Core i7\n6 cores, 12 threads"),
                                      ("Memory", "Unavailable"),
                                      ("Display", displays.map(\.description).joined(separator: "\n"))] {
                let row = try XCTUnwrap(rows[label], label)
                let value: Any? = row.accessibilityValue?()
                XCTAssertEqual(value as? String, expected)
                let frame = try XCTUnwrap(row.accessibilityFrame?())
                XCTAssertFalse(frame.isEmpty)
                XCTAssertTrue(window.frame.contains(frame))
            }
        }
    }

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
