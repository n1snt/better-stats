import MonitoringCore
import SwiftUI

extension Metric {
    var settingsIdentity: (symbol: String, color: Color, description: String) {
        switch self {
        case .cpu: ("cpu", .indigo, "See how much processing power your apps are using.")
        case .ram: ("memorychip", .green, "See how much memory is in use and check memory pressure.")
        case .network: ("network", .blue, "Track upload and download speeds on your network interface.")
        case .sensors: ("thermometer", .orange, "Check readings from your Mac’s available hardware sensors.")
        }
    }
}

struct ModuleTile: View {
    let module: Metric
    let size: CGFloat

    var body: some View {
        let identity = module.settingsIdentity
        Image(systemName: identity.symbol)
            .font(.system(size: size * 0.60, weight: .medium))
            .symbolRenderingMode(.monochrome)
            .foregroundColor(.white)
            .frame(width: size, height: size)
            .background(identity.color, in: RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .accessibilityHidden(true)
    }
}
