import AppKit
import MonitoringCore
import Testing
@testable import BetterStats

// Every advertised section is hidden using the same defaults key as its settings switches.
// A missing first sample and a failed read are synthetic; neither should unhide content.
@Test @MainActor func allHiddenPopupsStayEmptyUntilRestored() throws {
    _ = NSApplication.shared
    let suite = "tests.all-hidden.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let popups = ModulePopups(defaults: defaults, settings: { _ in })
    defer { popups.closeDisabled([]) }
    let screen = try #require(NSScreen.main)
    let host = NSWindow(contentRect: .init(x: screen.frame.midX, y: screen.frame.midY, width: 32, height: 22),
                        styleMask: .borderless, backing: .buffered, defer: false)
    let button = NSStatusBarButton(frame: host.contentView!.bounds)
    host.contentView = button
    func labels(_ view: NSView) -> [String] {
        (view as? NSTextField).map { [$0.stringValue] } ?? view.subviews.flatMap { labels($0) }
    }
    for metric in Metric.allCases {
        popups.toggle(metric, at: button, reading: nil, processLimit: 2)
        let controller = try #require(popups.visibleController(for: metric))
        let panel = try #require(NSApp.windows.first { $0.delegate === controller })
        let body = try #require(panel.contentView?.subviews.compactMap { ($0 as? NSScrollView)?.documentView }.first)
        defaults.set(metric.popupSections, forKey: metric.hiddenSectionsKey)
        popups.refreshDisplayPreferences()
        #expect(labels(body) == ["No visible sections"], "\(metric) first read")
        let failed = MetricReading.unavailable(metric, "Fixture read failed")
        popups.update(failed, sensorDetailsLoaded: true)
        #expect(labels(body) == ["No visible sections"], "\(metric) failed read")
        defaults.removeObject(forKey: metric.hiddenSectionsKey)
        popups.refreshDisplayPreferences()
        #expect(!labels(body).isEmpty && !labels(body).contains("No visible sections"), "\(metric) restored live")
        popups.closeDisabled([])
    }
    withExtendedLifetime(host) {}
}
