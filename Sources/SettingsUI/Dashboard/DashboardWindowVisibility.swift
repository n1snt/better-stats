import SwiftUI

// Settings keeps its NSHostingController when the window closes; SwiftUI appearance alone isn't visibility.
struct DashboardWindowVisibility: NSViewRepresentable {
    @Binding var visible: Bool

    func makeNSView(context: Context) -> Observer {
        let view = Observer()
        view.onChange = { visible = $0 }
        return view
    }

    func updateNSView(_ view: Observer, context: Context) {}

    final class Observer: NSView {
        var onChange: ((Bool) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let center = NotificationCenter.default
            center.removeObserver(self)
            if let window {
                center.addObserver(self, selector: #selector(reportVisibility),
                                   name: NSWindow.didChangeOcclusionStateNotification, object: window)
            }
            // Moving to a window can happen inside a SwiftUI update.
            Task { @MainActor [weak self] in self?.reportVisibility() }
        }

        @objc private func reportVisibility() {
            onChange?(window?.occlusionState.contains(.visible) == true)
        }
    }
}
