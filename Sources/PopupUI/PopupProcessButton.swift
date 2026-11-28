import AppKit

/// Resolve the application only when the menu is opened, never on a sampling tick.
@MainActor
final class PopupProcessButton: NSButton {
    var row: PopupRow?
    var locked = false
    var toggle: ((PopupRow) -> Void)?

    init() {
        super.init(frame: .zero)
        title = ""
        isBordered = false
        bezelStyle = .inline
        imagePosition = .imageOnly
        target = self
        action = #selector(openMenu)
        configure(locked: false)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func configure(locked: Bool) {
        self.locked = locked
        image = NSImage(systemSymbolName: locked ? "lock.fill" : "ellipsis.circle", accessibilityDescription: nil)
    }

    @objc private func openMenu() {
        guard let row, let pid = row.processID else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        let info = menu.addItem(withTitle: "\(row.label) (PID \(pid))", action: nil, keyEquivalent: "")
        info.isEnabled = false
        let lock = menu.addItem(withTitle: locked ? "Unlock row" : "Lock row", action: #selector(toggleLock(_:)), keyEquivalent: "")
        lock.target = self
        lock.representedObject = row
        let quit = menu.addItem(withTitle: "Quit application…", action: #selector(quitApplication(_:)), keyEquivalent: "")
        quit.target = self
        quit.representedObject = PopupProcessQuit.target(for: row)
        quit.isEnabled = quit.representedObject != nil
        menu.popUp(positioning: nil, at: NSPoint(x: bounds.minX, y: bounds.minY), in: self)
    }

    @objc private func toggleLock(_ sender: NSMenuItem) {
        if let selected = sender.representedObject as? PopupRow { toggle?(selected) }
    }

    @objc private func quitApplication(_ sender: NSMenuItem) {
        (sender.representedObject as? PopupProcessQuit)?.showConfirmation()
    }
}
