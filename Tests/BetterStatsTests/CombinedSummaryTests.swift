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
    #expect(opened == [.ram, .gpu]) // Opting into combined mode alone must not change existing clicks.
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
    var opened: [Metric] = []
    let items = StatusItems(defaults: defaults, open: { metric, _ in opened.append(metric) }, settings: { _ in })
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
    group.activate(atX: 0, modifiers: [.option, .shift])
    let summary = try #require(group.summary)
    #expect(summary.model.rows.map(\.value) == ["31%", "Unavailable"])
    items.update(.module(.init(metric: .gpu, text: "47%")))
    #expect(summary.model.rows.first?.value == "47%")
    items.update(.unavailable(.gpu, "Fixture failure"))
    #expect(summary.model.rows.first?.value == "Unavailable")
    defaults.set(true, forKey: CombinedPreferences.Key.summary)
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
    items.configure(enabled: [.gpu], paused: true, styles: [:], colors: [:], combined: true)
    #expect(group.summary == nil && items.combinedItem == nil)
}
