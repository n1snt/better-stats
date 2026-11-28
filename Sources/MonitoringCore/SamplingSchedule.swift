/// Deadlines use monotonic uptime in seconds. A late read skips missed ticks.
public struct SamplingSchedule: Sendable {
    private var periods: [Metric: SampleInterval] = [:]
    private var deadlines: [Metric: Double] = [:]

    public init() {}

    public mutating func configure(_ enabled: [Metric: SampleInterval], at now: Double) {
        deadlines = deadlines.filter { enabled[$0.key] != nil }
        for (metric, interval) in enabled where periods[metric] != interval {
            deadlines[metric] = now
        }
        periods = enabled
    }

    public mutating func takeDue(at now: Double) -> [Metric] {
        var due: [Metric] = []
        for metric in Metric.allCases {
            guard let deadline = deadlines[metric], deadline <= now,
                  let interval = periods[metric] else { continue }
            let period = Double(interval.rawValue)
            deadlines[metric] = deadline + (((now - deadline) / period).rounded(.down) + 1) * period
            due.append(metric)
        }
        return due
    }

    public mutating func request(_ metric: Metric, at now: Double) {
        guard periods[metric] != nil else { return }
        deadlines[metric] = now
    }

    public var nextDeadline: Double? { deadlines.values.min() }
}
