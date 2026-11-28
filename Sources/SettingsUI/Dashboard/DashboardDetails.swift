import MonitoringCore
import SwiftUI

struct DashboardDetails: View {
    let hardware: DashboardHardware
    let displays: [DashboardDisplay]
    let compact: Bool

    var body: some View {
        section("Hardware") {
            row("Processor", Metric.cpu.settingsIdentity, [hardware.processorDescription])
            Divider()
            row("Memory", Metric.ram.settingsIdentity, [hardware.memoryDescription])
            Divider()
            row("Graphics", Metric.gpu.settingsIdentity, hardware.graphics.map(\.description))
            Divider()
            row("Storage", Metric.disk.settingsIdentity, hardware.disks.map(\.description))
            Divider()
            row("Display", ("display", .blue), displays.map(\.description))
        }
        section("System details") {
            row("Model identifier", ("number", .secondary), [hardware.model])
            if let year = hardware.modelYear {
                Divider()
                row("Model year", ("calendar", .secondary), [year])
            }
            Divider()
            row("Uptime", Metric.clock.settingsIdentity, [hardware.uptimeDescription])
        }
    }

    private func section(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            GroupBox {
                VStack(spacing: 0, content: rows)
                    .padding(.horizontal, 8)
            }
        }
    }

    private func row(_ label: String, _ icon: (symbol: String, color: Color), _ values: [String?]) -> some View {
        let available = values.compactMap { $0 }.filter { !$0.isEmpty }
        let title = Text(label).foregroundStyle(.secondary)
        let detail = VStack(alignment: .leading, spacing: 8) {
            if available.isEmpty { Text("Unavailable").foregroundStyle(.secondary) }
            ForEach(available.indices, id: \.self) { index in
                let lines = available[index].split(separator: "\n", maxSplits: 1)
                VStack(alignment: .leading, spacing: 3) {
                    if let name = lines.first { Text(verbatim: String(name)) }
                    if lines.count == 2 {
                        Text(verbatim: String(lines[1]))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon.symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(icon.color)
                .frame(width: 26, height: 26)
                .background(icon.color.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
                .accessibilityHidden(true)
            if compact {
                VStack(alignment: .leading, spacing: 3) {
                    title.font(.caption.weight(.medium))
                    detail
                }
            } else {
                title.frame(width: 98, alignment: .leading).padding(.top, 5)
                detail.padding(.top, 5)
            }
        }
        .font(.body)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 7)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(label)
        .accessibilityValue(available.isEmpty ? "Unavailable" : available.joined(separator: "\n"))
    }
}
