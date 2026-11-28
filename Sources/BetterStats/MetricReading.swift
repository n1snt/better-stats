import CPUFeature
import MonitoringCore
import NetworkFeature
import RAMFeature
import SensorsFeature

enum MetricReading: Sendable {
    case cpu(CPUSample)
    case ram(RAMSample)
    case network(NetworkSample)
    case sensors(SensorsSample)
    case module(ModuleSample)
    case unavailable(Metric, String)

    var metric: Metric {
        switch self {
        case .cpu: .cpu
        case .ram: .ram
        case .network: .network
        case .sensors: .sensors
        case let .module(sample): sample.metric
        case let .unavailable(metric, _): metric
        }
    }

    var interfaceName: String? {
        if case let .network(sample) = self { return sample.interfaceName }
        return nil
    }
}
