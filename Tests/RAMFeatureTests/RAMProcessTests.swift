import Foundation
import XCTest
@testable import RAMFeature

final class RAMProcessTests: XCTestCase {
    // Process names and sizes from stats/Tests/RAM.swift; libproc gives bytes,
    // unlike `top`'s rounded K/M/G strings and PID/change markers.
    func testReferenceProcessFixtures() {
        let k: Int64 = 1024, m: Int64 = 1024 * 1024
        let fixtures: [(Int32, String, Int64)] = [
            (3127, "lldb-rpc-server", 611*m), (257, "WindowServer", 210*m),
            (7752, "phpstorm", 1819*m), (359, "NotificationCent", 62*m),
            (623, "SafariCloudHisto", 1608*k), (174, "WindowServer", 1442*m),
            (329, "Finder", 488*m), (7163, "AutoCAD LT 2023", 11*1024*m),
            (0, "kernel_task", 270*m), (0, "kernel_task", 280*m),
            (0, "com.apple.Virtua", 8463*m), (0, "Safari", 658*m),
        ]
        for (pid, command, bytes) in fixtures {
            XCTAssertEqual(displayName(command: command, app: nil), command)
            let process = RAMProcess(pid: pid, name: command, bytes: bytes)
            XCTAssertEqual(process.formattedMemory, ByteCountFormatter.string(fromByteCount: bytes, countStyle: .memory))
        }
        XCTAssertEqual(displayName(command: "com.apple.Virtua", app: "Docker Desktop"), "Docker")
        XCTAssertEqual(displayName(command: "NotificationCent", app: "Notification Center"), "Notification Center")
        XCTAssertEqual(RAMProcess(pid: 0, name: "kernel_task", bytes: 0).formattedMemory, "0 KB")
    }

    func testGroupsBeforeSortingAndLimiting() throws {
        let rows: [(Int32, Int64)] = [(11, 49), (12, 48), (20, 90), (30, 20)]
        let grouped = try ranked(rows, limit: 2) { $0 == 11 || $0 == 12 ? 10 : $0 }
        XCTAssertEqual(grouped.map(\.pid), [10, 20])
        XCTAssertEqual(grouped.map(\.first), [11, 20])
        XCTAssertEqual(grouped.map(\.bytes), [97, 90])
        let separate = try ranked(rows, limit: 2) { $0 }
        XCTAssertEqual(separate.map(\.pid), [20, 11])
        XCTAssertThrowsError(try ranked([(1, .max), (2, 1)], limit: 1) { _ in 1 })
    }

    func testOnDemandProcesses() async throws {
        let reader = RAMReader()
        let none = try await reader.topProcesses(limit: 0)
        XCTAssertTrue(none.isEmpty)
        let top = try await reader.topProcesses(limit: 3, combined: true)
        XCTAssertFalse(top.isEmpty)
        XCTAssertLessThanOrEqual(top.count, 3)
        XCTAssertEqual(top.map(\.bytes), top.map(\.bytes).sorted(by: >))
    }
}
