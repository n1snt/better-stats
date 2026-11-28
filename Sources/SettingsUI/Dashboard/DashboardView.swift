import SwiftUI

@MainActor
public struct DashboardView: View {
    @State private var hardware: DashboardHardware?
    @State private var displays: [DashboardDisplay] = []
    @State private var visible = false

    public init() {}

    public var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.width < 430
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    identity
                    if let hardware {
                        DashboardDetails(hardware: hardware, displays: displays, compact: compact)
                    } else {
                        ProgressView("Reading hardware…").controlSize(.small)
                    }
                }
                .textSelection(.enabled)
                .frame(maxWidth: 660, alignment: .leading)
                .padding(.horizontal, compact ? 16 : 24)
                .padding(.top, 12)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
        }
        .background(DashboardWindowVisibility(visible: $visible).accessibilityHidden(true).allowsHitTesting(false))
        .task(id: visible) {
            guard visible else { return }
            guard let snapshot = try? await DashboardHardwareReader.read(), !Task.isCancelled else { return }
            displays = DashboardDisplay.current()
            hardware = snapshot
        }
    }

    private var identity: some View {
        HStack(spacing: 14) {
            if let image = NSImage(named: NSImage.computerName) {
                Image(nsImage: image)
                    .resizable().interpolation(.high).scaledToFit()
                    .frame(width: 76, height: 72)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(hardware?.title ?? "Mac")
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(hardware?.osDescription ?? "macOS")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
