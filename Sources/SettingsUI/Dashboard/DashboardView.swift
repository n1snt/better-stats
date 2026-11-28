import SwiftUI

@MainActor
public struct DashboardView: View {
    @State private var hardware: DashboardHardware?
    @State private var displays: [DashboardDisplay] = []
    @State private var visible = false

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                VStack(spacing: 3) {
                    if let image = NSImage(named: NSImage.computerName) {
                        Image(nsImage: image)
                            .resizable().interpolation(.high).scaledToFit()
                            .frame(width: 140, height: 140)
                            .accessibilityHidden(true)
                    }
                    Text(hardware?.title ?? "Mac")
                        .font(.system(size: 17, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(hardware?.osDescription ?? "macOS")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                if let hardware {
                    GroupBox {
                        VStack(spacing: 0) {
                            row("Processor", hardware.processorDescription)
                            Divider()
                            row("Memory", hardware.memoryDescription)
                            Divider()
                            row("Graphics", hardware.graphics.map(\.description).joined(separator: "\n"))
                            Divider()
                            row("Disks", hardware.disks.map(\.description).joined(separator: "\n"))
                            Divider()
                            row("Display", displays.map(\.description).joined(separator: "\n"))
                        }
                    }
                    GroupBox {
                        VStack(spacing: 0) {
                            row("Model identifier", hardware.model)
                            if let year = hardware.modelYear {
                                Divider()
                                row("Model year", year)
                            }
                        }
                    }
                    GroupBox { row("Uptime", hardware.uptimeDescription) }
                } else {
                    ProgressView("Reading hardware…").controlSize(.small)
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: 640)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        }
        .background(DashboardWindowVisibility(visible: $visible).accessibilityHidden(true).allowsHitTesting(false))
        .task(id: visible) {
            guard visible else { return }
            guard let snapshot = try? await DashboardHardwareReader.read(), !Task.isCancelled else { return }
            displays = DashboardDisplay.current()
            hardware = snapshot
        }
    }

    private func row(_ label: String, _ value: String?) -> some View {
        let description = value.flatMap { $0.isEmpty ? nil : $0 } ?? "Unavailable"
        return HStack(spacing: 12) {
            Text(label).fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 0)
            Text(description).multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 12))
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .frame(minHeight: 32)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(description)
    }
}
