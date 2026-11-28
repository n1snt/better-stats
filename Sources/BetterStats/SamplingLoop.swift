import Dispatch
import Foundation
import MonitoringCore

/// Arms one timer for the next group of readers. No timer runs during a read.
@MainActor
final class SamplingLoop {
    private let timer = DispatchSource.makeTimerSource(queue: .main)
    private var schedule = SamplingSchedule()
    private var reading = false
    private let read: @MainActor ([Metric]) async -> Void

    init(read: @escaping @MainActor ([Metric]) async -> Void) {
        self.read = read
        timer.setEventHandler { [weak self] in self?.fire() }
        timer.activate()
    }

    func configure(_ enabled: [Metric: SampleInterval]) {
        schedule.configure(enabled, at: ProcessInfo.processInfo.systemUptime)
        if !reading { arm() }
    }

    func request(_ metric: Metric) {
        schedule.request(metric, at: ProcessInfo.processInfo.systemUptime)
        if !reading { arm() }
    }

    private func arm() {
        guard let next = schedule.nextDeadline else {
            timer.schedule(deadline: .distantFuture)
            return
        }
        let delay = max(0, next - ProcessInfo.processInfo.systemUptime)
        timer.schedule(deadline: .now() + delay, leeway: .milliseconds(100))
    }

    private func fire() {
        guard !reading else { return }
        let due = schedule.takeDue(at: ProcessInfo.processInfo.systemUptime)
        guard !due.isEmpty else { return arm() }
        reading = true
        Task {
            await read(due)
            reading = false
            arm()
        }
    }
}
