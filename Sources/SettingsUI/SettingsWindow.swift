import AppKit
import MonitoringCore
import SwiftUI

@MainActor
final class WindowState: ObservableObject {
    @Published var model: SettingsModel
    @Published var module: Metric = .cpu

    init(_ model: SettingsModel) { self.model = model }
}

@MainActor
public final class SettingsWindow: NSWindowController, NSToolbarDelegate {
    private let state: WindowState
    private let onSelectModule: (@MainActor (Metric) -> Void)?
    private let split = NSSplitViewController()

    public init(model: SettingsModel, onSelectModule: (@MainActor (Metric) -> Void)? = nil,
                onQuit: @escaping @MainActor () -> Void = { NSApplication.shared.terminate(nil) },
                onAction: @escaping @MainActor (SettingsAction) -> Void) {
        state = WindowState(model)
        self.onSelectModule = onSelectModule
        let size = NSSize(width: 760, height: 600)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: true)
        super.init(window: window)
        window.isReleasedWhenClosed = false
        window.title = "Better Stats"
        window.toolbarStyle = .unifiedCompact

        let sidebar = SettingsNavigationPane(state: state, select: { [weak self] module in
            // The SwiftUI list can deliver its selection while updating the AppKit table.
            DispatchQueue.main.async { [weak self] in self?.visit(module) }
        }, send: onAction, quit: onQuit)
        let side = NSSplitViewItem(sidebarWithViewController: NSHostingController(rootView: sidebar))
        side.minimumThickness = 184
        side.maximumThickness = 280
        side.preferredThicknessFraction = 0.30
        side.canCollapse = false
        side.titlebarSeparatorStyle = .none
        split.splitView.isVertical = true
        split.addSplitViewItem(side)
        split.addSplitViewItem(NSSplitViewItem(viewController: NSHostingController(
            rootView: SettingsView(state: state, send: onAction))))
        window.contentViewController = split
        window.contentMinSize = NSSize(width: 620, height: 400)
        window.setContentSize(size)
        split.splitView.setPosition(222, ofDividerAt: 0)
        window.center()
        window.setFrameAutosaveName("BetterStats.Settings.WindowFrame")

        let toolbar = NSToolbar(identifier: "BetterStats.Settings.Toolbar")
        toolbar.displayMode = .iconOnly
        toolbar.delegate = self
        window.toolbar = toolbar
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    public func open(module: Metric? = nil) {
        if let module, state.module != module {
            visit(module)
        } else {
            onSelectModule?(state.module)
        }
        window?.deminiaturize(nil)
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    public func update(_ model: SettingsModel) {
        if state.model != model { state.model = model }
    }

    private func visit(_ module: Metric) {
        guard module != state.module else { return }
        state.module = module
        onSelectModule?(module)
    }

    public func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.sidebarTrackingSeparator]
    }

    public func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }

}

private struct SettingsNavigationPane: View {
    @ObservedObject var state: WindowState
    let select: (Metric) -> Void
    let send: (SettingsAction) -> Void
    let quit: () -> Void

    var body: some View {
        SettingsSidebar(module: state.module, paused: state.model.paused, select: select, togglePause: {
            send(.setPaused(!state.model.paused))
        }, quit: quit)
    }
}
