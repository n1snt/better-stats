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
    private let send: @MainActor (SettingsAction) -> Void
    private let onSelectModule: (@MainActor (Metric) -> Void)?
    private let toggle = NSSwitch()
    private let toggleID = NSToolbarItem.Identifier("moduleEnabled")

    public init(model: SettingsModel, onSelectModule: (@MainActor (Metric) -> Void)? = nil,
                onAction: @escaping @MainActor (SettingsAction) -> Void) {
        state = WindowState(model)
        self.onSelectModule = onSelectModule
        send = onAction
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 480),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: true)
        super.init(window: window)
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 600, height: 320)
        window.contentViewController = NSHostingController(rootView: SettingsView(
            state: state, select: { [weak self] module in
                // AppKit can deliver a sidebar selection while SwiftUI is updating its list.
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.state.module != module else { return }
                    self.select(module)
                    self.onSelectModule?(module)
                }
            }, send: onAction))
        window.setContentSize(NSSize(width: 720, height: 480))
        window.center()
        window.setFrameAutosaveName("BetterStats.Settings.WindowFrame")
        window.toolbarStyle = .unified
        let toolbar = NSToolbar(identifier: "BetterStats.Settings.Toolbar")
        toolbar.delegate = self
        window.toolbar = toolbar
        toggle.controlSize = .small
        toggle.target = self
        toggle.action = #selector(toggleModule)
        select(.cpu)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    public func open(module: Metric? = nil) {
        select(module ?? state.module)
        window?.deminiaturize(nil)
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        onSelectModule?(state.module)
    }

    /// Call when persisted settings or the sensor inventory change, including after an action.
    public func update(_ model: SettingsModel) {
        guard state.model != model else { return }
        state.model = model
        refreshToggle()
    }

    private func select(_ module: Metric) {
        if state.module != module { state.module = module }
        window?.title = module.rawValue
        refreshToggle()
    }

    private func refreshToggle() {
        toggle.state = state.model.enabled.contains(state.module) ? .on : .off
        let label = "Enable \(state.module.rawValue)"
        toggle.setAccessibilityLabel(label)
        toggle.toolTip = label
    }

    @objc private func toggleModule() {
        send(.setEnabled(state.module, toggle.state == .on))
        refreshToggle()
    }

    public func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, toggleID]
    }

    public func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }

    public func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                        willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard identifier == toggleID else { return nil }
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.label = "Enable module"
        item.view = toggle
        return item
    }
}
