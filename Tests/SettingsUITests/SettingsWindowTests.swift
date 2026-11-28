import AppKit
import MonitoringCore
@testable import SettingsUI
import XCTest

@MainActor
final class SettingsWindowTests: XCTestCase {
    // Stats/Stats/Views/Settings.swift: selection retargets the switch without
    // writing a setting. Better Stats puts the same action in the detail header.
    func testSidebarRetargetsDetailSwitchWithoutWritingSettings() throws {
        _ = NSApplication.shared
        let restore = activateAccessibility()
        defer { restore() }
        var selected: [Metric] = []
        var actions: [SettingsAction] = []
        let intervals: [Metric: SampleInterval] = [.cpu: .one, .ram: .two, .network: .five, .sensors: .ten]
        let controller = SettingsWindow(model: .init(enabled: [.cpu, .network], intervals: intervals, paused: false),
                                        onSelectModule: { selected.append($0) }, onAction: { actions.append($0) })
        let window = try XCTUnwrap(controller.window)
        window.layoutIfNeeded()
        let sidebar = try XCTUnwrap(sidebar(in: try XCTUnwrap(window.contentView)))
        let modules: [Metric] = [.cpu, .gpu, .ram, .disk, .sensors, .network, .battery, .bluetooth, .clock]
        XCTAssertEqual(sidebar.numberOfRows, modules.count + 1)
        let firstRow = sidebar.rect(ofRow: 0)
        let closeButton = try XCTUnwrap(window.standardWindowButton(.closeButton))
        XCTAssertLessThanOrEqual(sidebar.convert(firstRow, to: nil).maxY, closeButton.convert(closeButton.bounds, to: nil).minY)
        let firstRowHeight = firstRow.height
        XCTAssertGreaterThanOrEqual(firstRowHeight, 38)
        for row in 1..<sidebar.numberOfRows {
            XCTAssertEqual(sidebar.rect(ofRow: row).height, firstRowHeight, accuracy: 0.5)
        }
        XCTAssertEqual(sidebar.selectedRow, 0)
        XCTAssertEqual(window.title, "Better Stats")
        XCTAssertTrue(selected.isEmpty)

        let moduleControl: [Metric: String] = [
            .cpu: "Update interval", .gpu: "GPU to show", .ram: "Update interval", .disk: "Disk to show",
            .sensors: "Sensor to show", .network: "Network interface", .battery: "Time format",
            .bluetooth: "Connected devices", .clock: "Menu bar clocks"
        ]
        for (row, metric) in modules.enumerated() {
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
            if let interval = intervals[metric] {
                XCTAssertTrue(rendered(["\(interval.rawValue) sec"], in: window))
            }
            _ = try enableSwitch(metric, on: [.cpu, .network].contains(metric), in: window)
            XCTAssertTrue(rendered([try XCTUnwrap(moduleControl[metric])], in: window), "Module controls for \(metric.rawValue)")
            let expected = ["Module", "Widgets", "Popup"] + (metric == .clock ? [] : ["Notifications"])
            let tabs = try tabControl(in: window)
            XCTAssertEqual((0..<tabs.segmentCount).compactMap { tabs.label(forSegment: $0) }, expected)
            XCTAssertEqual(tabs.selectedSegment, 0)
            XCTAssertEqual(window.title, "Better Stats")
            XCTAssertEqual(sidebar.selectedRow, row + 1)
        }
        XCTAssertEqual(selected, modules)
        XCTAssertEqual(actions, [])

        let toggle = try enableSwitch(.clock, on: false, in: window)
        XCTAssertEqual(toggle.accessibilityPerformPress?(), true)
        XCTAssertEqual(actions, [.setEnabled(.clock, true)])
        // External acceptance of the user's change, then an external change back.
        controller.update(.init(enabled: [.clock], intervals: [:], paused: false))
        _ = try enableSwitch(.clock, on: true, in: window)
        controller.update(.init(enabled: [], intervals: [:], paused: true))
        _ = try enableSwitch(.clock, on: false, in: window)
        XCTAssertEqual(sidebar.selectedRow, modules.count)
        XCTAssertEqual(selected, modules)
        XCTAssertEqual(actions, [.setEnabled(.clock, true)])
        XCTAssertFalse(window.isVisible)
    }

    // Stats/Stats/Views/Settings.swift puts Settings, Support, Report, Pause and
    // Quit in a horizontal footer. Links here must go to the Better Stats repo.
    func testFooterActionsNavigateWithoutChangingModuleSettings() throws {
        _ = NSApplication.shared
        let restore = activateAccessibility()
        defer { restore() }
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
        let restore = activateAccessibility()
        defer { restore() }
        var selected: [Metric] = []
        let controller = SettingsWindow(model: .init(enabled: [], intervals: [:], paused: false),
                                        onSelectModule: { selected.append($0) },
                                        onAction: { XCTAssertEqual($0, .general(.refreshLogin)) })
        let window = try XCTUnwrap(controller.window)
        defer { window.orderOut(nil) }
        controller.open(module: .network)
        let list = try XCTUnwrap(sidebar(in: try XCTUnwrap(window.contentView)))
        _ = try enableSwitch(.network, on: false, in: window)
        XCTAssertEqual(list.selectedRow, 6)
        let shortcut = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
            timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: ",", charactersIgnoringModifiers: ",", isARepeat: false, keyCode: 43))
        XCTAssertTrue(window.performKeyEquivalent(with: shortcut))
        XCTAssertTrue(query(window) { _ in list.selectedRow == -1 ? true : nil } ?? false)
        controller.open()
        XCTAssertTrue(query(window) { _ in list.selectedRow == 0 ? true : nil } ?? false)
        XCTAssertEqual(selected, [.network])
        controller.open(page: .general)
        XCTAssertTrue(rendered(["Settings backup"], in: window))
    }

    func testNetworkSwitchRowsUseTheDetailWidth() throws {
        _ = NSApplication.shared
        let restore = activateAccessibility()
        defer { restore() }
        let controller = SettingsWindow(model: .init(enabled: [.network], intervals: [.network: .two], paused: false)) { _ in }
        let window = try XCTUnwrap(controller.window)
        let originalFrame = window.frame
        defer { window.setFrame(originalFrame, display: false); window.orderOut(nil) }
        controller.open(module: .network)
        func switchRightEdge(_ title: String) throws -> CGFloat {
            let frame: NSRect? = query(window) { nodes in
                nodes.first {
                    $0.accessibilityRole?() == .checkBox &&
                        [$0.accessibilityLabel?(), $0.accessibilityTitle?()].contains(title)
                }?.accessibilityFrame?()
            }
            return try XCTUnwrap(frame, title).maxX
        }
        for width in [760, 1_100] {
            window.setContentSize(.init(width: width, height: 1_000))
            // The Bandwidth section spans the pane, including when a scrollbar reserves space.
            let expected = try switchRightEdge("Adjust bandwidth on VPN connections")
            for title in ["Widget activation threshold", "Look up public IP with ip.mac-stats.com"] {
                XCTAssertEqual(try switchRightEdge(title), expected, accuracy: 1, title)
            }
        }
    }

    func testCombinedOrderMatchesSettingsRowRhythmAndDisclosesMoveControls() throws {
        _ = NSApplication.shared
        let restore = activateAccessibility()
        defer { restore() }
        var general = GeneralSettingsModel()
        general.combinedModules = true
        let controller = SettingsWindow(model: .init(enabled: [], intervals: [:], paused: false, general: general)) {
            XCTAssertEqual($0, .general(.refreshLogin))
        }
        let window = try XCTUnwrap(controller.window)
        func control(_ role: NSAccessibility.Role, named label: String) throws -> AnyObject {
            try XCTUnwrap(query(window) { nodes in nodes.first {
                $0.accessibilityRole?() == role &&
                    [$0.accessibilityLabel?(), $0.accessibilityTitle?()].contains(label)
            } }, "Missing \(label)")
        }
        XCTAssertEqual(try control(.button, named: "General Settings").accessibilityPerformPress?(), true)
        let order = try control(.disclosureTriangle, named: "Module order")
        let orderFrame = try XCTUnwrap(order.accessibilityFrame?())
        let separator = try control(.checkBox, named: "Show separator")
        let separatorFrame = try XCTUnwrap(separator.accessibilityFrame?())
        XCTAssertEqual(separatorFrame.midY - orderFrame.midY, 37, accuracy: 1)
        let collapsed: Any? = order.accessibilityValue?()
        XCTAssertEqual((collapsed as? NSNumber)?.intValue, 0)

        XCTAssertEqual(order.accessibilityPerformPress?(), true)
        let ordered = CombinedPreferences().ordered(Metric.allCases)
        let first = try control(.button, named: "Move \(ordered[0].rawValue) down")
        let second = try control(.button, named: "Move \(ordered[1].rawValue) down")
        let firstFrame = try XCTUnwrap(first.accessibilityFrame?())
        let secondFrame = try XCTUnwrap(second.accessibilityFrame?())
        XCTAssertGreaterThanOrEqual(firstFrame.midY - secondFrame.midY, 36)
        XCTAssertEqual(firstFrame.midX, secondFrame.midX, accuracy: 1)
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
        list.selectRowIndexes(IndexSet(integer: 5), byExtendingSelection: false)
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
        let restore = activateAccessibility()
        defer { restore() }
        var actions: [SettingsAction] = []
        var model = SettingsModel(enabled: [], intervals: [:], paused: false,
                                  colors: [.cpu: .blue, .ram: .pressure])
        let controller = SettingsWindow(model: model, onAction: { actions.append($0) })
        let window = try XCTUnwrap(controller.window)
        let root = try XCTUnwrap(window.contentView)
        window.layoutIfNeeded()
        let list = try XCTUnwrap(sidebar(in: root))
        list.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        try selectTab("Widgets", in: window)
        XCTAssertTrue(rendered(["Blue"], in: window))
        list.selectRowIndexes(IndexSet(integer: 3), byExtendingSelection: false)
        XCTAssertTrue(rendered(["Based on pressure"], in: window))
        list.selectRowIndexes(IndexSet(integer: 6), byExtendingSelection: false)
        XCTAssertTrue(rendered(["Automatic"], in: window))
        model = .init(enabled: [], intervals: [:], paused: true, colors: [.network: .accent])
        controller.update(model)
        XCTAssertTrue(rendered(["System accent"], in: window))
        XCTAssertEqual(actions, [])
    }

    // Reference: Kit/module/window.swift: only the selected tab is shown;
    // Clock/config.plist omits Notifications. Bluetooth also gets our Popup visibility settings.
    func testModuleAndNotificationControlsAndUnsupportedTabFallback() throws {
        _ = NSApplication.shared
        let restore = activateAccessibility()
        defer { restore() }
        var actions: [SettingsAction] = []
        let model = SettingsModel(enabled: [.ram], intervals: [.ram: .five], paused: false,
                                  processLimits: [.ram: 8], processIntervals: [.ram: .ten],
                                  notifications: [.ram: [.init(.ramUsed, title: "Usage", setting: .init(enabled: false, level: 85))]])
        let controller = SettingsWindow(model: model, onAction: { actions.append($0) })
        let window = try XCTUnwrap(controller.window)
        window.layoutIfNeeded()
        let list = try XCTUnwrap(sidebar(in: try XCTUnwrap(window.contentView)))
        list.selectRowIndexes(IndexSet(integer: 3), byExtendingSelection: false)
        XCTAssertTrue(rendered(["5 sec", "10 sec", "8"], in: window))
        let combined = try findSwitch("Combined processes", on: false, in: window)
        XCTAssertEqual(combined.accessibilityPerformPress?(), true)
        try selectTab("Notifications", in: window)
        let notification = try findSwitch("Usage notification", on: false, in: window)
        XCTAssertEqual(notification.accessibilityPerformPress?(), true)
        XCTAssertEqual(actions, [.setCombinedRAMProcesses(true), .setAlertThreshold(.ram, percent: 85)])

        try selectTab("Popup", in: window)
        XCTAssertTrue(rendered(["Visible sections", "Top processes"], in: window))
        list.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        XCTAssertTrue(rendered(["Average load", "Per-core usage", "Top processes"], in: window))
        try selectTab("Notifications", in: window)
        list.selectRowIndexes(IndexSet(integer: 9), byExtendingSelection: false)
        _ = try enableSwitch(.clock, on: false, in: window)
        XCTAssertEqual(try tabControl(in: window).selectedSegment, 0)
        try selectTab("Popup", in: window)
        list.selectRowIndexes(IndexSet(integer: 8), byExtendingSelection: false)
        _ = try enableSwitch(.bluetooth, on: false, in: window)
        XCTAssertEqual(try tabControl(in: window).selectedSegment, 2)
        XCTAssertTrue(rendered(["Visible sections", "Devices"], in: window))
        XCTAssertEqual(actions.count, 2)
    }

    private func tabControl(in window: NSWindow) throws -> NSSegmentedControl {
        try XCTUnwrap(query(window) { nodes in
            nodes.compactMap { $0 as? NSSegmentedControl }.first { $0.label(forSegment: 0) == "Module" }
        }, "Module settings tabs")
    }

    func testLivePreviewRequestsOnlyTheVisibleExpandedEnabledModule() throws {
        _ = NSApplication.shared
        let restore = activateAccessibility()
        defer { restore() }
        var requests: [Metric] = []
        let controller = SettingsWindow(model: .init(enabled: [.cpu, .ram], intervals: [:], paused: false),
                                       cachedPreview: { module in
            requests.append(module)
            return [.init(title: "Sample", rows: [.init(module.rawValue, "\(module.rawValue) sample \(requests.count)")])]
        }, onAction: { _ in XCTFail("Preview navigation must not change preferences") })
        let window = try XCTUnwrap(controller.window)
        defer { window.orderOut(nil) }
        func previewButton(_ title: String) throws -> AnyObject {
            try XCTUnwrap(query(window) { nodes in nodes.first {
                $0.accessibilityRole?() == .button && $0.accessibilityLabel?() == title
            } })
        }
        // WindowServer marks windows in a headless XCTest session fully occluded.
        // Simulate only exposure; order out, close, reopen and navigation are real AppKit events.
        controller.isUnobscured = { _ in true }
        controller.open(module: .cpu)
        controller.sampleDidChange(.cpu)
        XCTAssertTrue(requests.isEmpty)
        XCTAssertEqual(try previewButton("Show live preview").accessibilityPerformPress?(), true)
        XCTAssertTrue(rendered(["CPU sample 1"], in: window))
        XCTAssertEqual(requests, [.cpu])

        controller.sampleDidChange(.ram)
        controller.sampleDidChange(.cpu)
        XCTAssertTrue(rendered(["CPU sample 2"], in: window))
        XCTAssertEqual(requests, [.cpu, .cpu])
        controller.open(module: .ram)
        controller.sampleDidChange(.cpu)
        XCTAssertEqual(requests, [.cpu, .cpu, .ram])
        window.orderOut(nil)
        controller.sampleDidChange(.ram)
        XCTAssertEqual(requests.count, 3)
        controller.open(module: .ram)
        XCTAssertTrue(rendered(["RAM sample 4"], in: window))

        controller.isUnobscured = { _ in false }
        NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
        controller.sampleDidChange(.ram)
        XCTAssertEqual(requests.count, 4)
        controller.isUnobscured = { _ in true }
        NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
        XCTAssertTrue(rendered(["RAM sample 5"], in: window))

        let beforeClose = requests.count
        window.close()
        controller.sampleDidChange(.ram)
        XCTAssertEqual(requests.count, beforeClose)
        controller.open(module: .ram)
        XCTAssertEqual(try previewButton("Hide live preview").accessibilityPerformPress?(), true)
        let beforeCollapse = requests.count
        controller.sampleDidChange(.ram)
        XCTAssertEqual(requests.count, beforeCollapse)
        XCTAssertEqual(try previewButton("Show live preview").accessibilityPerformPress?(), true)
        controller.update(.init(enabled: [], intervals: [:], paused: false))
        let afterDisable = requests.count
        controller.sampleDidChange(.ram)
        XCTAssertEqual(requests.count, afterDisable)
        _ = try tabControl(in: window)
    }

    private func selectTab(_ label: String, in window: NSWindow) throws {
        let control = try tabControl(in: window)
        control.selectedSegment = try XCTUnwrap((0..<control.segmentCount).first { control.label(forSegment: $0) == label })
        XCTAssertTrue(control.sendAction(control.action, to: control.target))
    }

    private func sidebar(in root: NSView) -> NSTableView? {
        if let table = root as? NSTableView { return table }
        for view in root.subviews {
            if let table = sidebar(in: view) { return table }
        }
        return nil
    }

    private func enableSwitch(_ module: Metric, on: Bool, in window: NSWindow,
                              file: StaticString = #filePath, line: UInt = #line) throws -> AnyObject {
        try findSwitch("Enable \(module.rawValue)", on: on, in: window, file: file, line: line)
    }

    private func findSwitch(_ label: String, on: Bool, in window: NSWindow,
                            file: StaticString = #filePath, line: UInt = #line) throws -> AnyObject {
        let toggle: AnyObject? = query(window) { nodes in
            nodes.first { node in
                let value: Any? = node.accessibilityValue?()
                return node.accessibilityRole?() == .checkBox &&
                    [node.accessibilityLabel?(), node.accessibilityTitle?()].contains(label) &&
                    (value as? NSNumber)?.intValue == (on ? 1 : 0)
            }
        }
        return try XCTUnwrap(toggle, "\(label) switch with value \(on)", file: file, line: line)
    }

    // SwiftUI only creates offscreen AX controls when accessibility is active.
    private func activateAccessibility() -> () -> Void {
        let attribute = "AXEnhancedUserInterface"
        let previous = NSApp.perform(NSSelectorFromString("accessibilityAttributeValue:"), with: attribute)?
            .takeUnretainedValue()
        let setter = NSSelectorFromString("accessibilitySetValue:forAttribute:")
        NSApp.perform(setter, with: true, with: attribute)
        return { NSApp.perform(setter, with: previous, with: attribute) }
    }

    private func rendered(_ expected: Set<String>, in window: NSWindow) -> Bool {
        query(window) { nodes in
            let text = nodes.flatMap { node -> [String] in
                // Some SwiftUI nodes return an attributed title despite AppKit's String declaration.
                ["accessibilityTitle", "accessibilityLabel", "accessibilityValue"].compactMap {
                    let selector = NSSelectorFromString($0)
                    guard node.responds(to: selector),
                          let value = node.perform(selector)?.takeUnretainedValue() else { return nil }
                    return value as? String ?? (value as? NSAttributedString)?.string
                }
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
