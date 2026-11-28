import MonitoringCore
import SwiftUI

enum ModuleTab: String, CaseIterable {
    case module = "Module", widgets = "Widgets", popup = "Popup", notifications = "Notifications"

    static func available(for module: Metric) -> [Self] {
        module == .clock ? [.module, .widgets, .popup] : allCases
    }
}

// SwiftUI's segmented picker stays at its intrinsic width on macOS.
struct ModuleTabPicker: NSViewRepresentable {
    let tabs: [ModuleTab]
    let selection: ModuleTab
    let select: (ModuleTab) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(labels: tabs.map(\.rawValue), trackingMode: .selectOne,
                                         target: context.coordinator, action: #selector(Coordinator.changed))
        control.segmentDistribution = .fillEqually
        control.setContentHuggingPriority(.defaultLow, for: .horizontal)
        control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        control.setAccessibilityLabel("Settings tab")
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.picker = self
        if let index = tabs.firstIndex(of: selection) { control.selectedSegment = index }
    }

    @MainActor final class Coordinator: NSObject {
        var picker: ModuleTabPicker
        init(_ picker: ModuleTabPicker) { self.picker = picker }

        @objc func changed(_ sender: NSSegmentedControl) {
            guard picker.tabs.indices.contains(sender.selectedSegment) else { return }
            picker.select(picker.tabs[sender.selectedSegment])
        }
    }
}
