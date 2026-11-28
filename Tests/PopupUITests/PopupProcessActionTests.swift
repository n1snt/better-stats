import AppKit
import Testing
@testable import PopupUI

// Fixtures mirror the reordering in Stats' Kit/process.swift. No test calls a live quit or signal.
@Test func lockedSlotTracksBirthIdentityAcrossRankChanges() {
    var list = PopupProcessRanking()
    func row(_ pid: Int32, _ start: UInt64, _ percent: String) -> PopupRow {
        PopupRow("Process \(pid)", percent, processID: pid, processStart: .absolute(start))
    }
    let a = row(10, 1, "9%"), b = row(12, 2, "8%"), updated = row(10, 1, "5%")
    list.toggle(0, row: a)
    #expect(list.display([b, updated]) == [updated, b])
    let reused = row(10, 999, "12%")
    let display = list.display([reused, b])
    #expect(display.first?.processStart == a.processStart && display.first?.value == nil)
    #expect(display.last == reused)
    list.toggle(0, row: a)
    #expect(list.display([reused, b]) == [reused, b])
}

@Test @MainActor func quitRequiresConsentAndOriginalApplicationAfterConfirmation() {
    var current = true, requests = 0
    let target = PopupProcessQuit(name: "Fixture", pid: 42, isCurrent: { current }, request: { requests += 1; return true })
    #expect(target.perform { false } == nil)
    #expect(requests == 0)
    #expect(target.perform { current = false; return true } == false)
    #expect(requests == 0)
    current = true
    #expect(target.perform { true } == true)
    #expect(requests == 1)
    #expect(PopupProcessQuit.target(for: .init("No identity", nil, processID: 42)) == nil)
    #expect(PopupProcessQuit.target(for: .init("Current process", nil, processID: getpid(), processStart: .absolute(1))) == nil)
}

@Test @MainActor func processButtonAndDisplayedSlotFollowTheLock() throws {
    _ = NSApplication.shared
    let body = PopupBody()
    let a = PopupRow("App A", "9%", processID: 42, processStart: .absolute(2))
    let b = PopupRow("App B", "7%", processID: 55, processStart: .absolute(3))
    func update(_ rows: [PopupRow]) {
        body.update(.init(sections: [.init(title: "Top processes", rows: rows)]))
    }
    update([a, b])
    let first = try #require(body.subviews.compactMap { $0 as? PopupValueRow }.first)
    let button = try #require(first.subviews.compactMap { $0 as? PopupProcessButton }.first)
    button.toggle?(a)
    update([b, a])
    #expect(first.processStart == a.processStart && button.locked)
    button.toggle?(a)
    #expect(first.processStart == b.processStart && !button.locked)
    update([.init("No processes", nil)])
    #expect(body.subviews.flatMap(\.subviews).allSatisfy { !($0 is PopupProcessButton) })
}
