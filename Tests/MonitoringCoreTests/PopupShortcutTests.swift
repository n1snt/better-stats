import Foundation
import MonitoringCore
import XCTest

final class PopupShortcutTests: XCTestCase {
    func testReferenceKeyOrderAndDefaults() throws {
        // Stats/Stats/helpers.swift handleKeyEvent: Control, Shift, Command, Option, then physical key.
        let raw = [59, 60, 55, 58, 0]
        let shortcut = try XCTUnwrap(PopupShortcut(stored: raw))
        XCTAssertEqual(shortcut.keyCode, 0)
        XCTAssertEqual(shortcut.modifiers, [.command, .control, .option, .shift])
        XCTAssertEqual(shortcut.codes.map(Int.init), raw)
        XCTAssertEqual(PopupShortcut.key(for: .network), "Network_popup_keyboardShortcut")
        let name = "PopupShortcutTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertNil(PopupShortcut.load(.cpu, defaults: defaults))
        defaults.set(raw, forKey: PopupShortcut.key(for: .cpu))
        XCTAssertEqual(PopupShortcut.load(.cpu, defaults: defaults), shortcut)
    }

    func testMalformedPreferencesDoNotCaptureKeys() {
        let invalid: [Any] = [[], [0], [55, 55], [55, 63], [55, 127], [55, 70_000], [55, -1],
                              [55, 55, 0], [55, 59, 0], [58, 0, 1], ["55", "0"], [55, true] as [Any],
                              [55, 0.5] as [Any], [55, 1.0] as [Any]]
        for raw in invalid { XCTAssertNil(PopupShortcut(stored: raw), "\(raw)") }
    }
}
