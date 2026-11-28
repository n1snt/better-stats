import AppKit
import Carbon
@testable import BetterStats
import MonitoringCore
import XCTest

final class PopupHotKeysTests: XCTestCase {
    @MainActor
    func testOccupiedShortcutIsReportedAndReleasedWithoutStealingIt() throws {
        _ = NSApplication.shared
        let name = "PopupHotKeysTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let chord = try XCTUnwrap(PopupShortcut(keyCode: UInt16(kVK_F18), modifiers: [.control, .option, .command]))
        defaults.set(chord.codes, forKey: PopupShortcut.key(for: .sensors))
        func reserve() -> EventHotKeyRef? {
            var occupied: EventHotKeyRef?
            let result = RegisterEventHotKey(UInt32(chord.keyCode), chord.carbonModifiers,
                                             EventHotKeyID(signature: 123, id: 1), GetApplicationEventTarget(),
                                             OptionBits(kEventHotKeyExclusive), &occupied)
            return result == noErr ? occupied : nil
        }
        guard let occupied = reserve() else { throw XCTSkip("Fixture shortcut is already in use.") }
        let hotKeys = PopupHotKeys(defaults: defaults) { _ in XCTFail("Unexpected shortcut") }
        hotKeys.configure(enabled: [.sensors])
        XCTAssertNotNil(PopupShortcutStatus.shared.failures[.sensors])
        UnregisterEventHotKey(occupied)
        hotKeys.configure(enabled: [.sensors])
        XCTAssertNil(PopupShortcutStatus.shared.failures[.sensors])
        hotKeys.stop()
        UnregisterEventHotKey(try XCTUnwrap(reserve()))
    }

    @MainActor
    func testRegistrationDispatchAndRelease() throws {
        _ = NSApplication.shared
        let name = "PopupHotKeysTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var opened: [Metric] = []
        let hotKeys = PopupHotKeys(defaults: defaults) { opened.append($0) }
        defer { hotKeys.stop() }
        // Deliberately uncommon chord; Carbon events below stay inside the test application.
        let shortcut = [59, 60, 55, 58, kVK_F19]
        for metric in [Metric.cpu, .ram] { defaults.set(shortcut, forKey: PopupShortcut.key(for: metric)) }
        hotKeys.configure(enabled: [.clock])
        try press(1)
        XCTAssertTrue(opened.isEmpty)
        hotKeys.configure(enabled: [.cpu, .ram])
        XCTAssertNil(PopupShortcutStatus.shared.failures[.cpu])
        XCTAssertNotNil(PopupShortcutStatus.shared.failures[.ram])
        try press(1, signature: 0)
        XCTAssertTrue(opened.isEmpty)
        try press(1)
        XCTAssertEqual(opened, [.cpu])
        hotKeys.configure(enabled: [.cpu, .ram]) // Unchanged bindings keep their IDs.
        try press(1)
        XCTAssertEqual(opened, [.cpu, .cpu])
        hotKeys.configure(enabled: [.ram])
        try press(1) // Stale events cannot open a different module.
        try press(2)
        XCTAssertEqual(opened, [.cpu, .cpu, .ram])
        PopupShortcutStatus.shared.recording = .gpu
        try press(2)
        XCTAssertEqual(opened.count, 3)
        PopupShortcutStatus.shared.recording = nil
        try press(3)
        XCTAssertEqual(opened.last, .ram)
        XCTAssertEqual(opened.count, 4)
        hotKeys.stop()
        try press(3)
        XCTAssertEqual(opened.count, 4)
        XCTAssertTrue(PopupShortcutStatus.shared.failures.isEmpty)
    }

    @MainActor
    private func press(_ id: UInt32, signature: OSType = PopupHotKeys.signature) throws {
        var event: EventRef?
        XCTAssertEqual(CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed),
                                   GetCurrentEventTime(), 0, &event), noErr)
        let ref = try XCTUnwrap(event)
        defer { ReleaseEvent(ref) }
        var key = EventHotKeyID(signature: signature, id: id)
        XCTAssertEqual(SetEventParameter(ref, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                         MemoryLayout.size(ofValue: key), &key), noErr)
        SendEventToEventTarget(ref, GetApplicationEventTarget())
    }
}
