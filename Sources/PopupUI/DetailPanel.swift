import AppKit

final class DetailPanel: NSPanel {
    var dismiss: (() -> Void)?
    override var canBecomeKey: Bool { !ignoresMouseEvents }
    override func cancelOperation(_ sender: Any?) { dismiss?() }

    func present(animated: Bool) {
        if animated { alphaValue = 0 }
        orderFrontRegardless()
        makeKey()
        if animated { fade(to: 1) }
    }

    func retire(animated: Bool) {
        ignoresMouseEvents = true
        guard animated else { close(); return }
        // Capture this outgoing panel, never the controller's potentially reopened panel.
        fade(to: 0) { MainActor.assumeIsolated { self.close() } }
    }

    private func fade(to alpha: CGFloat, completion: (@Sendable () -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.14
            animator().alphaValue = alpha
        }, completionHandler: completion)
    }
}
