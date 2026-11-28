import AppKit
import SettingsUI
import XCTest

@MainActor
final class SettingsChromeTests: XCTestCase {
    func testTabsUseTheDetailWidthAndStayOutsideScrollableSettings() throws {
        _ = NSApplication.shared
        let controller = SettingsWindow(model: .init(enabled: [], intervals: [:], paused: false)) { _ in }
        let window = try XCTUnwrap(controller.window)
        let originalFrame = window.frame
        defer {
            window.setFrame(originalFrame, display: false)
            window.orderOut(nil)
        }
        controller.open(module: .cpu)
        let split = try XCTUnwrap(window.contentViewController as? NSSplitViewController)
        let detail = split.splitViewItems[1].viewController.view
        func tabs(in view: NSView) -> NSSegmentedControl? {
            if let control = view as? NSSegmentedControl, control.label(forSegment: 0) == "Module" { return control }
            return view.subviews.lazy.compactMap { tabs(in: $0) }.first
        }
        for width in [760, 1_240] {
            window.setContentSize(.init(width: width, height: 500))
            window.layoutIfNeeded()
            let control = try XCTUnwrap(tabs(in: detail))
            XCTAssertNil(control.enclosingScrollView)
            XCTAssertGreaterThan(control.bounds.width, detail.bounds.width - 48)
            XCTAssertLessThan(control.bounds.width, detail.bounds.width)
        }
    }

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
