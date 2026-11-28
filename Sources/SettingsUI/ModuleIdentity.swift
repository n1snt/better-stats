import MonitoringCore
import SwiftUI

extension Metric {
    public var settingsIdentity: (symbol: String, color: Color) {
        switch self {
        case .cpu: ("cpu", .indigo)
        case .gpu: ("square.stack.3d.up", .purple)
        case .ram: ("memorychip", .green)
        case .disk: ("internaldrive", .gray)
        case .sensors: ("thermometer", .orange)
        case .network: ("network", .blue)
        case .battery: ("battery.75", .green)
        case .bluetooth: ("dot.radiowaves.left.and.right", .cyan)
        case .clock: ("clock", .pink)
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
