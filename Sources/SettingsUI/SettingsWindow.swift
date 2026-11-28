import AppKit
import MonitoringCore
import PopupUI
import SwiftUI

enum SettingsPage: Hashable {
    case dashboard, module(Metric), general
}

@MainActor
final class WindowState: ObservableObject {
    @Published var model: SettingsModel
    @Published var page: SettingsPage = .dashboard
    @Published var previewExpanded = false
    let preview = ModulePreviewContent()

    init(_ model: SettingsModel) { self.model = model }
}

@MainActor
public final class SettingsWindow: NSWindowController, NSToolbarDelegate {
    private let state: WindowState
    private let onSelectModule: (@MainActor (Metric) -> Void)?
    private let cachedPreview: @MainActor (Metric) -> [PopupSection]?
    private var previewMetric: Metric?
    var isUnobscured: (NSWindow) -> Bool = { $0.occlusionState.contains(.visible) }
    private let split = NSSplitViewController()

    public init(model: SettingsModel, onSelectModule: (@MainActor (Metric) -> Void)? = nil,
                cachedPreview: @escaping @MainActor (Metric) -> [PopupSection]? = { _ in nil },
                onQuit: @escaping @MainActor () -> Void = { NSApplication.shared.terminate(nil) },
                openURL: @escaping @MainActor (URL) -> Void = { NSWorkspace.shared.open($0) },
                onAction: @escaping @MainActor (SettingsAction) -> Void) {
        state = WindowState(model)
        self.onSelectModule = onSelectModule
        self.cachedPreview = cachedPreview
        let size = NSSize(width: 760, height: 600)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: true)
        super.init(window: window)
        window.isReleasedWhenClosed = false
        window.title = "Better Stats"
        window.toolbarStyle = .unifiedCompact

        let sidebar = SettingsSidebar(state: state, select: { [weak self] in self?.visit($0) },
                                      send: onAction, openURL: openURL, quit: onQuit)
        let side = NSSplitViewItem(sidebarWithViewController: NSHostingController(rootView: sidebar))
        side.minimumThickness = 184
        side.maximumThickness = 280
        side.preferredThicknessFraction = 0.30
        side.canCollapse = false
        side.titlebarSeparatorStyle = .none
        split.splitView.isVertical = true
        split.addSplitViewItem(side)
        split.addSplitViewItem(NSSplitViewItem(viewController: NSHostingController(
            rootView: SettingsView(state: state, togglePreview: { [weak self] in self?.togglePreview() }, send: onAction))))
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
        NotificationCenter.default.addObserver(self, selector: #selector(updatePreviewDemand),
            name: NSWindow.didChangeOcclusionStateNotification, object: window)
        NotificationCenter.default.addObserver(self, selector: #selector(stopPreview),
            name: NSWindow.willCloseNotification, object: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    public func open(module: Metric? = nil) {
        if previewMetric != nil, !previewVisible { stopPreview() }
        let page = module.map(SettingsPage.module) ?? .dashboard
        if page == state.page, let module {
            onSelectModule?(module)
        } else {
            visit(page)
        }
        window?.deminiaturize(nil)
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        updatePreviewDemand()
    }

    public func update(_ model: SettingsModel) {
        if state.model != model {
            state.model = model
            updatePreviewDemand()
        }
    }

    private func visit(_ page: SettingsPage) {
        guard page != state.page else { return }
        state.page = page
        updatePreviewDemand()
        if case let .module(module) = page { onSelectModule?(module) }
    }

    private func togglePreview() {
        state.previewExpanded.toggle()
        updatePreviewDemand()
    }

    @objc private func updatePreviewDemand() {
        guard state.previewExpanded, case let .module(metric) = state.page,
              metric.hasSettingsPreview, state.model.enabled.contains(metric), !state.model.paused else {
            if state.previewExpanded { state.previewExpanded = false }
            stopPreview()
            return
        }
        guard previewVisible else { stopPreview(); return }
        if previewMetric != metric {
            previewMetric = metric
            sampleDidChange(metric)
        }
    }

    private var previewVisible: Bool {
        guard let window else { return false }
        return window.isVisible && !window.isMiniaturized && isUnobscured(window)
    }

    @objc private func stopPreview() {
        previewMetric = nil
        if state.preview.sections != nil { state.preview.sections = nil }
    }

    public func sampleDidChange(_ metric: Metric) {
        guard previewMetric == metric else { return }
        guard previewVisible else { stopPreview(); return }
        let sections = cachedPreview(metric)
        if state.preview.sections != sections { state.preview.sections = sections }
    }

    public func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.sidebarTrackingSeparator]
    }

    public func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }

}
