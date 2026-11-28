import AppKit
import MonitoringCore
import SettingsUI
import XCTest

@MainActor
final class SettingsWindowTests: XCTestCase {
    // Stats/Stats/Views/Settings.swift: selecting a module changes the title and
    // toolbar switch; only pressing the switch changes that module's enabled state.
    func testSidebarRetargetsToolbarWithoutWritingSettings() async throws {
        _ = NSApplication.shared
        var selected: [Metric] = []
        var actions: [SettingsAction] = []
        let controller = SettingsWindow(model: .init(enabled: [.cpu, .network], intervals: [:], paused: false),
                                        onSelectModule: { selected.append($0) }, onAction: { actions.append($0) })
        let window = try XCTUnwrap(controller.window)
        window.layoutIfNeeded()
        let sidebar = try XCTUnwrap(sidebar(in: try XCTUnwrap(window.contentView)))
        let toggle = try XCTUnwrap(window.toolbar?.items.compactMap { $0.view as? NSSwitch }.first)
        XCTAssertEqual(sidebar.numberOfRows, 4)
        XCTAssertEqual(sidebar.selectedRow, 0)
        XCTAssertEqual(window.title, "CPU")
        XCTAssertEqual(toggle.state, .on)
        XCTAssertTrue(selected.isEmpty)

        for (row, metric) in [Metric.ram, .network, .sensors].enumerated() {
            sidebar.selectRowIndexes(IndexSet(integer: row + 1), byExtendingSelection: false)
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            XCTAssertEqual(window.title, metric.rawValue)
            XCTAssertEqual(toggle.accessibilityLabel(), "Enable \(metric.rawValue)")
            XCTAssertEqual(toggle.state, metric == .network ? .on : .off)
        }
        XCTAssertEqual(selected, [.ram, .network, .sensors])
        XCTAssertEqual(actions, [])

        toggle.performClick(nil)
        XCTAssertEqual(actions, [.setEnabled(.sensors, true)])
        // External acceptance of the user's change, then an external change back.
        controller.update(.init(enabled: [.sensors], intervals: [:], paused: false))
        XCTAssertEqual(toggle.state, .on)
        controller.update(.init(enabled: [], intervals: [:], paused: true))
        XCTAssertEqual(toggle.state, .off)
        XCTAssertEqual(sidebar.selectedRow, 3)
        XCTAssertEqual(selected, [.ram, .network, .sensors])
        XCTAssertEqual(actions, [.setEnabled(.sensors, true)])
        XCTAssertFalse(window.isVisible)
    }

    // Synthetic hot-plug: a persisted sensor disappears and reappears with a
    // different display name. Neither transition should write a fallback choice.
    func testSensorInventoryAndIntervalRerenderWithoutWritingSettings() throws {
        _ = NSApplication.shared
        let key = "fixture.selected"
        func model(_ name: String?, _ interval: SampleInterval) -> SettingsModel {
            var choices = [SensorChoice(id: "fixture.other", name: "Other sensor")]
            if let name { choices.append(.init(id: key, name: name)) }
            return .init(enabled: [.sensors], intervals: [.sensors: interval], paused: false,
                         sensors: choices, selectedSensorID: key)
        }
        var selected: [Metric] = []
        var actions: [SettingsAction] = []
        let controller = SettingsWindow(model: model("Original sensor", .two),
                                        onSelectModule: { selected.append($0) }, onAction: { actions.append($0) })
        let window = try XCTUnwrap(controller.window)
        window.layoutIfNeeded()
        let list = try XCTUnwrap(sidebar(in: try XCTUnwrap(window.contentView)))
        list.selectRowIndexes(IndexSet(integer: 3), byExtendingSelection: false)
        XCTAssertTrue(rendered(["Original sensor", "2 sec"], in: window))
        controller.update(model(nil, .five))
        XCTAssertTrue(rendered(["\(key) (unavailable)", "5 sec"], in: window))
        controller.update(model("Restored sensor", .ten))
        XCTAssertTrue(rendered(["Restored sensor", "10 sec"], in: window))
        XCTAssertEqual(selected, [.sensors])
        XCTAssertEqual(actions, [])
        XCTAssertFalse(window.isVisible)
    }

    private func sidebar(in root: NSView) -> NSTableView? {
        if let table = root as? NSTableView { return table }
        for view in root.subviews {
            if let table = sidebar(in: view) { return table }
        }
        return nil
    }

    /// Query the in-process accessibility tree. SwiftUI nodes implement the AX
    /// selectors but don't necessarily conform to NSAccessibilityProtocol.
    private func rendered(_ expected: Set<String>, in window: NSWindow) -> Bool {
        func texts(_ node: AnyObject) -> Set<String> {
            let value: Any? = node.accessibilityValue?()
            var result = Set([node.accessibilityTitle?(), node.accessibilityLabel?(),
                              value as? String].compactMap { $0 })
            for child in node.accessibilityChildren?() ?? [] {
                result.formUnion(texts(child as AnyObject))
            }
            return result
        }
        guard let root = window.contentView else { return false }
        let deadline = Date().addingTimeInterval(1)
        repeat {
            window.layoutIfNeeded()
            _ = window.accessibilityChildren()
            if expected.isSubset(of: texts(root)) { return true }
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        } while Date() < deadline
        return false
    }
}
