import AppKit
import CPUFeature
import MonitoringCore
import NetworkFeature
import PopupUI
import RAMFeature
import SensorsFeature

@MainActor
final class ModulePopups {
    private let settings: (Metric) -> Void
    private let visibilityChanged: (Metric, Bool) -> Void
    private var controllers: [Metric: PopupController] = [:]
    private var histories = Dictionary(uniqueKeysWithValues: Metric.allCases.map {
        ($0, PopupHistory(capacity: PopupHistory.capacity(for: $0)))
    })
    private var active: Set<Metric> = []
    private var units: PopupUnits?
    private var visibleSections: [Metric: [PopupSection]] = [:]
    private var processes: [Metric: [PopupRow]] = [:]
    private var extras: [Metric: [PopupRow]] = [:]
    private var summaries: [Metric: PopupSummary] = [:]
    private lazy var uptimeFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.maximumUnitCount = 2
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    init(settings: @escaping (Metric) -> Void,
         visibilityChanged: @escaping (Metric, Bool) -> Void = { _, _ in }) {
        self.settings = settings
        self.visibilityChanged = visibilityChanged
    }

    func isVisible(_ metric: Metric) -> Bool { controllers[metric]?.isVisible == true }

    func toggle(_ metric: Metric, at button: NSStatusBarButton, reading: MetricReading?) {
        if let controller = controllers[metric], controller.isVisible { controller.close(); return }
        let controller = PopupController(title: metric.rawValue, onSettings: { [weak self] in self?.settings(metric) },
                                         onVisibilityChanged: { [weak self] shown in
            guard let self else { return }
            if !shown {
                controllers.removeValue(forKey: metric)
                visibleSections.removeValue(forKey: metric)
                processes.removeValue(forKey: metric)
                extras.removeValue(forKey: metric)
                summaries.removeValue(forKey: metric)
            }
            visibilityChanged(metric, shown)
        })
        controllers[metric] = controller
        controller.show(below: button)
        guard controller.isVisible else { controllers.removeValue(forKey: metric); return }
        units = PopupUnits()
        render(reading, for: metric)
    }

    func closeDisabled(_ enabled: Set<Metric>) {
        for metric in Metric.allCases where !enabled.contains(metric) {
            controllers[metric]?.close()
            if active.contains(metric) { histories[metric]?.gap() }
        }
        active = enabled
    }

    func update(_ reading: MetricReading, details: CPUDetails? = nil) {
        histories[reading.metric]?.record(reading)
        render(reading, for: reading.metric, details: details)
    }

    func setProcesses(_ rows: [PopupRow], for metric: Metric) {
        guard isVisible(metric), processes[metric] != rows else { return }
        processes[metric] = rows
        present(metric)
    }

    func setExtraRows(_ rows: [PopupRow], for metric: Metric) {
        guard isVisible(metric), extras[metric] != rows else { return }
        extras[metric] = rows
        present(metric)
    }

    private func render(_ reading: MetricReading?, for metric: Metric, details: CPUDetails? = nil) {
        guard isVisible(metric), let history = histories[metric], let units else { return }
        switch metric {
        case .cpu:
            let sample: CPUSample? = if case let .cpu(value) = reading { value } else { nil }
            let uptime = uptimeFormatter.string(from: ProcessInfo.processInfo.systemUptime)
            summaries[metric] = cpuSummary(sample, details: details, units: units, uptime: uptime)
            if let limits = details?.limits {
                extras[.cpu] = [PopupRow("Scheduler limit", limits.schedulerPercent.map { "\($0)%" }),
                                PopupRow("Speed limit", limits.speedPercent.map { "\($0)%" })]
            } else {
                extras[.cpu] = nil
            }
            visibleSections[metric] = cpuSections(sample, history: history, units: units)
        case .ram:
            let sample: RAMSample? = if case let .ram(value) = reading { value } else { nil }
            summaries[metric] = ramSummary(sample)
            visibleSections[metric] = ramSections(sample, history: history)
        case .network:
            let sample: NetworkSample? = if case let .network(value) = reading { value } else { nil }
            visibleSections[metric] = networkSections(sample, history: history, units: units)
        case .sensors:
            let sample: SensorsSample? = if case let .sensors(value) = reading { value } else { nil }
            visibleSections[metric] = sensorSections(sample, history: history, units: units)
        }
        present(metric)
    }

    private func present(_ metric: Metric) {
        guard var sections = visibleSections[metric] else { return }
        if let rows = extras[metric], !rows.isEmpty {
            let title = metric == .network ? "Interface" : "Details"
            if let index = sections.firstIndex(where: { $0.title == title }) {
                let section = sections[index]
                sections[index] = PopupSection(title: title, rows: section.rows + rows, chart: section.chart)
            } else {
                sections.append(PopupSection(title: title, rows: rows))
            }
        }
        if let rows = processes[metric], !rows.isEmpty {
            sections.append(PopupSection(title: "Top processes", rows: rows))
        }
        controllers[metric]?.update(PopupModel(sections: sections, summary: summaries[metric]))
    }
}
