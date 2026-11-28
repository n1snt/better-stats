import AppKit
import MonitoringCore
import SettingsUI
import XCTest

@MainActor
final class SettingsWindowTests: XCTestCase {
    // Stats/Stats/Views/Settings.swift: selection retargets the switch without
    // writing a setting. Better Stats puts the same action in the detail header.
    func testSidebarRetargetsDetailSwitchWithoutWritingSettings() throws {
        _ = NSApplication.shared
        var selected: [Metric] = []
        var actions: [SettingsAction] = []
        let intervals: [Metric: SampleInterval] = [.cpu: .one, .ram: .two, .network: .five, .sensors: .ten]
        let controller = SettingsWindow(model: .init(enabled: [.cpu, .network], intervals: intervals, paused: false),
                                        onSelectModule: { selected.append($0) }, onAction: { actions.append($0) })
        let window = try XCTUnwrap(controller.window)
        window.layoutIfNeeded()
        let sidebar = try XCTUnwrap(sidebar(in: try XCTUnwrap(window.contentView)))
        XCTAssertEqual(sidebar.numberOfRows, 5)
        let firstRowHeight = sidebar.rect(ofRow: 0).height
        XCTAssertGreaterThanOrEqual(firstRowHeight, 38)
        for row in 1..<sidebar.numberOfRows {
            XCTAssertEqual(sidebar.rect(ofRow: row).height, firstRowHeight, accuracy: 0.5)
        }
        XCTAssertEqual(sidebar.selectedRow, 0)
        XCTAssertEqual(window.title, "Better Stats")
        XCTAssertTrue(selected.isEmpty)

        for (row, metric) in Metric.allCases.enumerated() {
            if row == 0 {
                XCTAssertTrue(window.makeFirstResponder(sidebar))
                let arrow = String(UnicodeScalar(NSDownArrowFunctionKey)!)
                sidebar.keyDown(with: try XCTUnwrap(NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad],
                    timestamp: 0, windowNumber: window.windowNumber, context: nil,
                    characters: arrow, charactersIgnoringModifiers: arrow, isARepeat: false, keyCode: 125)))
            } else {
                sidebar.selectRowIndexes(IndexSet(integer: row + 1), byExtendingSelection: false)
            }
            let interval = try XCTUnwrap(intervals[metric])
            XCTAssertTrue(rendered(["\(interval.rawValue) sec"], in: window))
            _ = try enableSwitch(metric, on: [.cpu, .network].contains(metric), in: window)
            XCTAssertEqual(window.title, "Better Stats")
            XCTAssertEqual(sidebar.selectedRow, row + 1)
        }
        XCTAssertEqual(selected, Metric.allCases)
        XCTAssertEqual(actions, [])

        let toggle = try enableSwitch(.sensors, on: false, in: window)
        toggle.performClick(nil)
        XCTAssertEqual(actions, [.setEnabled(.sensors, true)])
        // External acceptance of the user's change, then an external change back.
        controller.update(.init(enabled: [.sensors], intervals: [:], paused: false))
        _ = try enableSwitch(.sensors, on: true, in: window)
        controller.update(.init(enabled: [], intervals: [:], paused: true))
        _ = try enableSwitch(.sensors, on: false, in: window)
        XCTAssertEqual(sidebar.selectedRow, 4)
        XCTAssertEqual(selected, Metric.allCases)
        XCTAssertEqual(actions, [.setEnabled(.sensors, true)])
        XCTAssertFalse(window.isVisible)
    }

    // Stats/Stats/Views/Settings.swift puts Settings, Support, Report, Pause and
    // Quit in a horizontal footer. Links here must go to the Better Stats repo.
    func testFooterActionsNavigateWithoutChangingModuleSettings() throws {
        _ = NSApplication.shared
        // SwiftUI creates its offscreen button AX nodes only with accessibility active.
        // This attribute on the test process has no NSAccessibilityProtocol setter.
        let attribute = "AXEnhancedUserInterface"
        let previous = NSApp.perform(NSSelectorFromString("accessibilityAttributeValue:"), with: attribute)?
            .takeUnretainedValue()
        let setter = NSSelectorFromString("accessibilitySetValue:forAttribute:")
        NSApp.perform(setter, with: true, with: attribute)
        defer { NSApp.perform(setter, with: previous, with: attribute) }
        var quits = 0
        var urls: [URL] = []
        var actions: [SettingsAction] = []
        let controller = SettingsWindow(model: .init(enabled: [], intervals: [:], paused: false),
                                       onQuit: { quits += 1 }, openURL: { urls.append($0) },
                                       onAction: { actions.append($0) })
        let window = try XCTUnwrap(controller.window)
        func button(_ label: String) throws -> AnyObject {
            let button: AnyObject? = query(window) { nodes in
                nodes.first { $0.accessibilityRole?() == .button &&
                    ($0.accessibilityLabel?() == label || $0.accessibilityTitle?() == label) }
            }
            return try XCTUnwrap(button, "Missing settings button: \(label)")
        }
        let titles = ["General Settings", "Support Better Stats", "Report a bug", "Pause monitoring", "Quit Better Stats"]
        let frames = try titles.map { try XCTUnwrap(try button($0).accessibilityFrame?()) }
        for (before, after) in zip(frames, frames.dropFirst()) {
            XCTAssertFalse(before.isEmpty)
            XCTAssertLessThanOrEqual(before.maxX, after.minX)
            XCTAssertEqual(before.midY, after.midY, accuracy: 1)
        }
        _ = try button("General Settings").accessibilityPerformPress?()
        let list = try XCTUnwrap(sidebar(in: try XCTUnwrap(window.contentView)))
        XCTAssertTrue(rendered(["Check for updates"], in: window))
        XCTAssertEqual(list.selectedRow, -1)
        _ = try button("Support Better Stats").accessibilityPerformPress?()
        _ = try button("Report a bug").accessibilityPerformPress?()
        XCTAssertEqual(urls.map(\.absoluteString), ["https://github.com/n1snt/better-stats",
                                                   "https://github.com/n1snt/better-stats/issues/new/choose"])
        _ = try button("Quit Better Stats").accessibilityPerformPress?()
        XCTAssertTrue(actions.allSatisfy { $0 == .general(.refreshLogin) })
        actions.removeAll()
        XCTAssertEqual(quits, 1)
        _ = try button("Pause monitoring").accessibilityPerformPress?()
        controller.update(.init(enabled: [], intervals: [:], paused: true))
        _ = try button("Resume monitoring").accessibilityPerformPress?()
        XCTAssertEqual(actions, [.setPaused(true), .setPaused(false)])
        XCTAssertFalse(window.isVisible)
    }

    func testOpenModuleAndReopenOnDashboard() throws {
        _ = NSApplication.shared
        var selected: [Metric] = []
        let controller = SettingsWindow(model: .init(enabled: [], intervals: [:], paused: false),
                                        onSelectModule: { selected.append($0) },
                                        onAction: { XCTAssertEqual($0, .general(.refreshLogin)) })
        let window = try XCTUnwrap(controller.window)
        defer { window.orderOut(nil) }
        controller.open(module: .network)
        let list = try XCTUnwrap(sidebar(in: try XCTUnwrap(window.contentView)))
        _ = try enableSwitch(.network, on: false, in: window)
        XCTAssertEqual(list.selectedRow, 3)
        let shortcut = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
            timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: ",", charactersIgnoringModifiers: ",", isARepeat: false, keyCode: 43))
        XCTAssertTrue(window.performKeyEquivalent(with: shortcut))
        XCTAssertTrue(query(window) { _ in list.selectedRow == -1 ? true : nil } ?? false)
        controller.open()
        XCTAssertTrue(query(window) { _ in list.selectedRow == 0 ? true : nil } ?? false)
        XCTAssertEqual(selected, [.network])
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
        list.selectRowIndexes(IndexSet(integer: 4), byExtendingSelection: false)
        XCTAssertTrue(rendered(["Original sensor", "2 sec"], in: window))
        controller.update(model(nil, .five))
        XCTAssertTrue(rendered(["\(key) (unavailable)", "5 sec"], in: window))
        controller.update(model("Restored sensor", .ten))
        XCTAssertTrue(rendered(["Restored sensor", "10 sec"], in: window))
        XCTAssertEqual(selected, [.sensors])
        XCTAssertEqual(actions, [])
        XCTAssertFalse(window.isVisible)
    }

    // Stats' Mini widget offers pressure only for RAM and utilization for CPU/RAM.
    // Switching modules or accepting an external edit must not rewrite the color.
    func testMenuBarColorTracksModuleAndExternalUpdates() throws {
        _ = NSApplication.shared
        var actions: [SettingsAction] = []
        var model = SettingsModel(enabled: [], intervals: [:], paused: false,
                                  colors: [.cpu: .blue, .ram: .pressure])
        let controller = SettingsWindow(model: model, onAction: { actions.append($0) })
        let window = try XCTUnwrap(controller.window)
        let root = try XCTUnwrap(window.contentView)
        window.layoutIfNeeded()
        let list = try XCTUnwrap(sidebar(in: root))
        list.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        XCTAssertTrue(rendered(["Blue"], in: window))
        list.selectRowIndexes(IndexSet(integer: 2), byExtendingSelection: false)
        XCTAssertTrue(rendered(["Based on pressure"], in: window))
        list.selectRowIndexes(IndexSet(integer: 3), byExtendingSelection: false)
        XCTAssertTrue(rendered(["Automatic"], in: window))
        model = .init(enabled: [], intervals: [:], paused: true, colors: [.network: .accent])
        controller.update(model)
        XCTAssertTrue(rendered(["System accent"], in: window))
        XCTAssertEqual(actions, [])
    }

    private func sidebar(in root: NSView) -> NSTableView? {
        if let table = root as? NSTableView { return table }
        for view in root.subviews {
            if let table = sidebar(in: view) { return table }
        }
        return nil
    }

    private func enableSwitch(_ module: Metric, on: Bool, in window: NSWindow,
                              file: StaticString = #filePath, line: UInt = #line) throws -> NSSwitch {
        let toggle: NSSwitch? = query(window) { nodes in
            // The fixtures omit alerts and process settings, so there is exactly
            // one detail switch. Its hosted AppKit role is AXButton on macOS 27.
            let switches = nodes.compactMap { $0 as? NSSwitch }
            guard switches.count == 1, let control = switches.first,
                  [.checkBox, .button].contains(control.accessibilityRole()) else { return nil }
            let value: Any? = (control as AnyObject).accessibilityValue?()
            guard (value as? NSNumber)?.intValue == (on ? 1 : 0) else { return nil }
            return control
        }
        return try XCTUnwrap(toggle, "Enable \(module.rawValue) switch with value \(on)", file: file, line: line)
    }

    private func rendered(_ expected: Set<String>, in window: NSWindow) -> Bool {
        query(window) { nodes in
            let text = nodes.flatMap { node -> [String] in
                let value: Any? = node.accessibilityValue?()
                return [node.accessibilityTitle?(), node.accessibilityLabel?(), value as? String].compactMap { $0 }
            }
            return expected.isSubset(of: text) ? true : nil
        } ?? false
    }

    // SwiftUI can host separate AX trees in each native view. Read from the
    // content area only, after pending view and selection updates have run.
    private func query<T>(_ window: NSWindow, _ match: ([AnyObject]) -> T?) -> T? {
        guard let root = window.contentView else { return nil }
        var seen = Set<ObjectIdentifier>()
        var nodes: [AnyObject] = []
        func visit(_ node: AnyObject) {
            guard seen.insert(ObjectIdentifier(node)).inserted else { return }
            nodes.append(node)
            for child in node.accessibilityChildren?() ?? [] { visit(child as AnyObject) }
            for view in (node as? NSView)?.subviews ?? [] { visit(view) }
        }
        let deadline = Date().addingTimeInterval(1)
        repeat {
            nodes.removeAll(keepingCapacity: true)
            seen.removeAll(keepingCapacity: true)
            window.layoutIfNeeded()
            _ = window.accessibilityChildren()
            visit(root)
            if let result = match(nodes) { return result }
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        } while Date() < deadline
        return nil
    }
}
