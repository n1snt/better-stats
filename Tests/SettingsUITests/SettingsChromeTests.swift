import AppKit
import SettingsUI
import XCTest

@MainActor
final class SettingsChromeTests: XCTestCase {
    func testFullHeightSidebarAndAppTitleWithoutNavigationControls() throws {
        _ = NSApplication.shared
        let controller = SettingsWindow(model: .init(enabled: [], intervals: [:], paused: false)) { _ in }
        let window = try XCTUnwrap(controller.window)
        window.layoutIfNeeded()
        let split = try XCTUnwrap(window.contentViewController as? NSSplitViewController)
        XCTAssertTrue(window.styleMask.contains(.fullSizeContentView))
        XCTAssertEqual(window.title, "Better Stats")
        XCTAssertEqual(window.titleVisibility, .visible)
        XCTAssertEqual(split.splitViewItems.count, 2)
        XCTAssertEqual(split.splitViewItems[0].behavior, .sidebar)
        XCTAssertTrue(split.splitViewItems[0].allowsFullHeightLayout)
        let items = window.toolbar?.items ?? []
        XCTAssertFalse(items.contains { ["moduleNavigation", "moduleEnabled"].contains($0.itemIdentifier.rawValue) })
        XCTAssertFalse(items.contains { $0.view is NSSegmentedControl || ["Back", "Forward"].contains($0.label) })
        XCTAssertFalse(window.isVisible)
    }
}
