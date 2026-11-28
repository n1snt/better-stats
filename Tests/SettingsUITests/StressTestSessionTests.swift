import AppKit
@testable import SettingsUI
import XCTest

@MainActor
final class StressTestSessionTests: XCTestCase {
    // Synthetic workers for Stats/AppSettings' Run/Stop controls: no hardware load.
    func testOnlyOneWorkloadRunsAndLateCompletionDoesNotStopTheNext() throws {
        _ = NSApplication.shared
        let window = NSWindow()
        defer { withExtendedLifetime(window) {} }
        var launches: [StressTestTarget] = []
        var budgets: [StressTestBudget] = []
        var completions: [StressTestSession.Completion] = []
        let session = StressTestSession {
            launches.append($0); budgets.append($1); completions.append($2)
        }
        session.anchor = window.contentView
        XCTAssertTrue(launches.isEmpty)
        session.start(.performance)
        session.start(.gpu)
        XCTAssertEqual(launches, [.performance])
        let first = try XCTUnwrap(budgets.first)
        XCTAssertTrue(first.canContinue)
        session.stop()
        XCTAssertFalse(first.canContinue)
        session.start(.gpu)
        completions[0]("stale")
        XCTAssertEqual(session.active, .gpu)
        XCTAssertNil(session.failure)
        try XCTUnwrap(completions.dropFirst().first)("No Metal GPU is available.")
        XCTAssertNil(session.active)
        XCTAssertEqual(session.failure, "No Metal GPU is available.")
        session.start(.efficiency)
        XCTAssertNil(session.failure)
        try XCTUnwrap(completions.dropFirst(2).first)(nil)
        XCTAssertNil(session.active)
        XCTAssertEqual(launches, [.performance, .gpu, .efficiency])
    }

    func testClosingOnlyTheOwningWindowCancelsTheWorkload() throws {
        _ = NSApplication.shared
        let window = NSWindow()
        var budget: StressTestBudget?
        let session = StressTestSession { _, b, _ in budget = b }
        session.anchor = window.contentView
        session.start(.efficiency)
        let active = try XCTUnwrap(budget)
        NotificationCenter.default.post(name: NSWindow.willCloseNotification, object: NSWindow())
        XCTAssertTrue(active.canContinue)
        NotificationCenter.default.post(name: NSWindow.willCloseNotification, object: window)
        XCTAssertFalse(active.canContinue)
        XCTAssertNil(session.active)
    }

    func testWorkerCannotContinuePastDeadlineEvenWithoutUIStop() {
        let expired = StressTestBudget(deadline: .now())
        XCTAssertFalse(expired.cancellation.isCancelled)
        XCTAssertFalse(expired.canContinue)
    }
}
