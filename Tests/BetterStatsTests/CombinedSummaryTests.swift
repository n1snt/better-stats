import AppKit
import MonitoringCore
import Testing
@testable import BetterStats

@Test func combinedSettingsValidateBeforeImport() {
    typealias Key = CombinedPreferences.Key
    #expect(CombinedPreferences.validates(key: Key.summary, value: true) == true)
    #expect(CombinedPreferences.validates(key: Key.summary, value: 1) == false)
    #expect(CombinedPreferences.validates(key: Key.spacing, value: 8) == true)
    #expect(CombinedPreferences.validates(key: Key.spacing, value: 9) == false)
    #expect(CombinedPreferences.validates(key: Key.spacing, value: 3.5) == false)
    #expect(CombinedPreferences.validates(key: Key.modifier, value: "command") == false)
    #expect(CombinedPreferences.validates(key: Key.order, value: ["RAM", "GPU"]) == true)
    #expect(CombinedPreferences.validates(key: Key.order, value: ["RAM", "RAM"]) == false)
    #expect(CombinedPreferences.validates(key: Key.order, value: ["Other"]) == false)
}

// Stats CombinedView adds spacing on both sides of a separator, plus 3 pt for the line and its inset.
@Test @MainActor func combinedLayoutAndClicksRespectModuleBoundaries() throws {
    _ = NSApplication.shared
    let suite = UUID().uuidString, defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(["RAM", "GPU"], forKey: CombinedPreferences.Key.order)
    defaults.set(false, forKey: CombinedPreferences.Key.summary)
    defaults.set(4, forKey: CombinedPreferences.Key.spacing)
    defaults.set(true, forKey: CombinedPreferences.Key.separator)
    var opened: [Metric] = []
    let items = StatusItems(defaults: defaults, open: { metric, _ in opened.append(metric) }, settings: { _ in })
    items.configure(enabled: [.gpu, .ram], paused: false, styles: [.gpu: .icon], colors: [:], combined: true,
                    activeStyles: [.ram: [.label, .mini]])
    let group = try #require(items.combinedItem)
    let sections = try #require(group.item.button?.accessibilityChildren() as? [NSButton])
    #expect(sections.map { $0.accessibilityLabel() } == ["RAM: Label", "RAM: Mini", "GPU"])
    #expect(sections[1].frame.minX == sections[0].frame.maxX)
    #expect(sections[2].frame.minX == sections[1].frame.maxX + 11)
    group.activate(atX: sections[1].frame.maxX + 4)
    group.activate(atX: sections[2].frame.midX, modifiers: .option)
    #expect(opened == [.ram, .gpu]) // An explicit module-details preference still wins.
    defaults.set(["GPU", "RAM"], forKey: CombinedPreferences.Key.order)
    defaults.set(false, forKey: CombinedPreferences.Key.separator)
    NotificationCenter.default.post(name: CombinedPreferences.changed, object: nil)
    #expect(sections[2].frame.minX == 0 && sections[0].frame.minX == sections[2].frame.maxX + 4)
    #expect(group.summary == nil)
}

// Icon-only GPU exercises the cached tagged reading: its menu drawing does not change with a numerical sample.
@Test @MainActor func combinedSummaryUsesLiveCachedValuesAndReleasesOnClose() throws {
    _ = NSApplication.shared
    let suite = UUID().uuidString, defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set("optionShift", forKey: CombinedPreferences.Key.modifier)
    defaults.set(false, forKey: CombinedPreferences.Key.summary)
    var opened: [Metric] = []
    var historyRequests: [Metric] = []
    var settingsOpened = false
    let items = StatusItems(defaults: defaults, overview: { metric, reading, widget in
        historyRequests.append(metric)
        return CombinedSummaryReading(reading, widget: widget, history: nil)
    }, open: { metric, _ in opened.append(metric) }, settings: { settingsOpened = $0 == .general })
    items.configure(enabled: [.gpu, .cpu], paused: false, styles: [.gpu: .icon], colors: [:], combined: true)
    let group = try #require(items.combinedItem)
    // Test processes do not own a menu-bar slot. Host its real button in an on-screen window for NSPopover.
    let screen = try #require(NSScreen.main)
    let host = NSWindow(contentRect: NSRect(x: screen.frame.midX, y: screen.frame.midY, width: group.item.length, height: 24),
                        styleMask: .borderless, backing: .buffered, defer: false)
    let button = try #require(group.item.button)
    let content = try #require(host.contentView)
    content.addSubview(button)
    button.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([button.widthAnchor.constraint(equalTo: content.widthAnchor),
                                 button.leadingAnchor.constraint(equalTo: content.leadingAnchor),
                                 button.bottomAnchor.constraint(equalTo: content.bottomAnchor)])
    content.layoutSubtreeIfNeeded()
    host.orderFrontRegardless()
    defer { host.orderOut(nil) }
    items.update(.module(.init(metric: .gpu, text: "31%")))
    group.activate(atX: 0, modifiers: .option)
    group.activate(atX: 0, modifiers: [.option, .shift, .command])
    #expect(opened == [.gpu, .gpu] && group.summary == nil)
    #expect(historyRequests.isEmpty)
    group.activate(atX: 0, modifiers: [.option, .shift])
    let summary = try #require(group.summary)
    #expect(summary.rows.map(\.reading.value) == ["31%", "Unavailable"])
    #expect(historyRequests == [.gpu, .cpu])
    let cpu = try #require(summary.rows.last)
    items.update(.module(.init(metric: .gpu, text: "47%")))
    #expect(summary.rows.first?.reading.value == "47%")
    #expect(summary.rows.last === cpu && historyRequests == [.gpu, .cpu, .gpu])
    items.update(.unavailable(.gpu, "Fixture failure"))
    #expect(summary.rows.first?.reading.value == "Unavailable")
    let originalGPU = try #require(summary.rows.first)
    defaults.set(["CPU", "GPU"], forKey: CombinedPreferences.Key.order)
    NotificationCenter.default.post(name: CombinedPreferences.changed, object: nil)
    #expect(summary.rows.first === cpu && summary.rows.last === originalGPU)
    defaults.removeObject(forKey: CombinedPreferences.Key.order)
    defaults.removeObject(forKey: CombinedPreferences.Key.summary)
    NotificationCenter.default.post(name: CombinedPreferences.changed, object: nil)
    group.activate(atX: 0, modifiers: [.option, .shift])
    #expect(group.summary == nil && opened == [.gpu, .gpu, .gpu])
    let sections = try #require(button.accessibilityChildren() as? [NSButton])
    let gap = sections[0].frame.maxX
    #expect(sections[1].frame.minX == gap + 4)
    #expect(button.bounds.height == NSStatusBar.system.thickness)
    // Send a click in the default gap through AppKit's hit testing and button tracking.
    let point = button.convert(NSPoint(x: gap + 2, y: button.bounds.midY), to: nil)
    func mouseEvent(_ type: NSEvent.EventType) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                       timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: host.windowNumber,
                                       context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
    }
    NSApp.postEvent(try mouseEvent(.leftMouseUp), atStart: true)
    NSApp.sendEvent(try mouseEvent(.leftMouseDown))
    #expect(group.summary?.isShown == true)
    group.activate(atX: -1) // AppKit also accepts clicks in the status item's outer padding.
    #expect(group.summary == nil)
    group.activate(atX: group.item.length)
    #expect(group.summary?.isShown == true)
    // Press the gear in the hosted popover, not a settings action called directly by the test.
    let root = try #require(group.summary?.contentViewController?.view)
    let gear = try #require(root.subviews.compactMap { $0 as? NSButton }.first { $0.accessibilityLabel() == "Open General Settings" })
    gear.performClick(nil)
    #expect(settingsOpened && group.summary == nil)
    group.activate(atX: 0)
    let cpuRow = try #require(group.summary?.rows.first { $0.metric == .cpu })
    cpuRow.performClick(nil)
    #expect(group.summary == nil && opened.last == .cpu)
    group.activate(atX: 0)
    items.configure(enabled: [.gpu], paused: true, styles: [:], colors: [:], combined: true)
    #expect(group.summary == nil && items.combinedItem == nil)
}

// Stats' Disk portal pairs capacity with free space and read/write throughput.
// 35 observations in a 33-point ring exercise wraparound, a failed read, and a real zero.
@Test @MainActor func combinedDiskOverviewUsesBoundedSharedActivity() {
    var history = PopupHistory(capacity: 33)
    for i in 0..<34 { history.append(Double(i), Double(2 * i)) }
    history.append(nil, 0)
    let sample = ModuleSample(metric: .disk, sourceName: "Data", lines: ["12 GB", "36 GB"], fraction: 0.75,
                              readRate: nil, writeRate: 0)
    let reading = CombinedSummaryReading(.module(sample), widget: MetricWidget(.disk, style: .icon), history: history)
    #expect(reading.value == "75%" && reading.details.contains("12 GB free"))
    #expect(reading.trend == (3..<34).map { Double($0) } + [nil])
    #expect(reading.outbound.count == 32 && reading.outbound.last == 0)
    let missing = CombinedSummaryReading(.unavailable(.disk, "Offline"), widget: nil, history: history)
    #expect(missing.value == "Unavailable" && missing.trend.isEmpty && missing.fraction == nil)
}

@Test @MainActor func allModulesFitShortDisplaysByScrollingBelowTheHeader() throws {
    _ = NSApplication.shared
    let popup = CombinedSummaryPopover(order: Metric.allCases,
        reading: { _ in CombinedSummaryReading(nil, widget: nil, history: nil) },
        heightLimit: 300, settings: {}, open: { _ in })
    let scroll = try #require(popup.contentViewController?.view.subviews.compactMap { $0 as? NSScrollView }.first)
    let last = try #require(popup.rows.last)
    #expect(popup.contentSize.height == 300 && last.metric == .clock)
    last.scrollToVisible(last.bounds)
    #expect(scroll.documentVisibleRect.contains(last.frame))
}
