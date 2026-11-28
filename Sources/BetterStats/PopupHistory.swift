import Foundation
import MonitoringCore
import PopupUI
import SensorsFeature

/// Append in place while closed. Only materialize time-ordered chart arrays for an open popup.
struct PopupHistory {
    private struct Point {
        let first, second: Double?
    }
    private(set) var capacity: Int
    private var points: [Point] = []
    private var next = 0
    private var sensorKey: String?
    private(set) var sensorUnit: SensorUnit?

    init(capacity: Int) { self.capacity = min(1024, max(1, capacity)) }

    mutating func record(_ reading: MetricReading) {
        switch reading {
        case .cpu(let sample): append(sample.totalUsage * 100)
        case .ram(let sample): append(sample.usage * 100)
        case .network(let sample): append(sample.receivedBytesPerSecond, sample.sentBytesPerSecond)
        case .module(let sample):
            switch sample.metric {
            case .disk: append(sample.readRate, sample.writeRate)
            case .gpu, .battery: append(sample.fraction.map { $0 * 100 })
            default: break
            }
        case .sensors(let sample):
            if let sensor = sample.selected, sensor.key != sensorKey || sensor.unit != sensorUnit {
                points.removeAll(keepingCapacity: true)
                next = 0
                sensorKey = sensor.key
                sensorUnit = sensor.unit
            }
            append(sample.selected?.value)
        case .unavailable: gap()
        }
    }

    mutating func gap() { append(nil) }

    mutating func resize(to requestedCapacity: Int) {
        let newCapacity = min(1024, max(1, requestedCapacity))
        guard capacity != newCapacity else { return }
        let offset = points.count == capacity ? next : 0
        let retained = points.indices.suffix(newCapacity).map { points[($0 + offset) % capacity] }
        capacity = newCapacity
        points = retained
        next = retained.count % newCapacity
    }

    mutating func append(_ first: Double?, _ second: Double? = nil) {
        let point = Point(first: first, second: second)
        if points.count < capacity { points.append(point) } else { points[next] = point }
        next = (next + 1) % capacity
    }

    func recentSamples(limit: Int, second: Bool = false, convert: (Double) -> Double = { $0 }) -> [Double?] {
        let offset = points.count == capacity ? next : 0
        return points.indices.suffix(limit).map { index in
            let point = points[(index + offset) % capacity]
            return (second ? point.second : point.first).map(convert)
        }
    }

    func chart(unit: String, second: Bool = false, convert: (Double) -> Double = { $0 }) -> PopupChart {
        PopupChart(samples: recentSamples(limit: capacity, second: second, convert: convert), capacity: capacity, unit: unit, secondary: second)
    }

    static func capacity(for metric: Metric, defaults: UserDefaults = .standard) -> Int {
        PopupPreferences.capacity(for: metric, defaults: defaults)
    }
}
