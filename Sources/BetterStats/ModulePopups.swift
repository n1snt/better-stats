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
    private let defaults: UserDefaults
    private let visibilityChanged: (Metric, Bool) -> Void
    private var controllers: [Metric: PopupController] = [:]
    private var histories = Dictionary(uniqueKeysWithValues: Metric.allCases.map {
        ($0, PopupHistory(capacity: PopupHistory.capacity(for: $0)))
    })
    private var active: Set<Metric> = []
    private var units: PopupUnits?
    private var visibleSections: [Metric: [PopupSection]] = [:]
    private var processes: [Metric: PopupSection] = [:]
    private var pendingDetails: [Metric: PopupSection] = [:]
    private var extras: [Metric: [PopupRow]] = [:]
    private var summaries: [Metric: PopupSummary] = [:]
    private var hiddenSections: [Metric: Set<String>] = [:]
    private var sensorOptions: SensorModulePreferences
    private var sensorCharts = SensorPopupCharts()
    private lazy var uptimeFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.maximumUnitCount = 2
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    init(defaults: UserDefaults = .standard, settings: @escaping (Metric) -> Void,
         visibilityChanged: @escaping (Metric, Bool) -> Void = { _, _ in }) {
        self.defaults = defaults
        sensorOptions = SensorModulePreferences(defaults)
        self.settings = settings
        self.visibilityChanged = visibilityChanged
    }

    func isVisible(_ metric: Metric) -> Bool { controllers[metric]?.isVisible == true }

    func history(for metric: Metric) -> PopupHistory? { histories[metric] }

    func preview(_ reading: MetricReading?) -> [PopupSection]? {
        guard let reading, let history = histories[reading.metric] else { return nil }
        if units == nil { units = PopupUnits(defaults) }
        return units.map { reading.previewSections(history: history, units: $0) }
    }

    func refreshDisplayPreferences() {
        sensorOptions = SensorModulePreferences(defaults)
        guard !controllers.isEmpty else { units = nil; return }
        units = PopupUnits(defaults)
        for (metric, controller) in controllers {
            controller.refreshPreferences()
            hiddenSections[metric] = metric.hiddenPopupSections(in: defaults)
            present(metric)
        }
    }

    func shows(_ section: String, in metric: Metric) -> Bool {
        hiddenSections[metric]?.contains(section) != true
    }

    func needsDetailSample(for metric: Metric) -> Bool {
        guard controllers[metric] != nil else { return false }
        let hidden = hiddenSections[metric] ?? []
        switch metric {
        case .gpu: return !hidden.isSuperset(of: ["Graphics processor", "Memory usage history", "Top processes"])
        case .battery: return !hidden.isSuperset(of: ["Battery", "Battery health", "Power adapter", "Top processes"])
        case .disk: return !hidden.isSuperset(of: metric.popupSections)
        case .sensors: return !hidden.isSuperset(of: ["Fans", "Temperature", "Voltage", "Current", "Power", "Energy"])
        default: return !hidden.isSuperset(of: metric.popupSections)
        }
    }

    func reloadHistoryLimits() {
        for metric in Metric.allCases {
            histories[metric]?.resize(to: PopupHistory.capacity(for: metric, defaults: defaults))
        }
    }

    func visibleController(for metric: Metric) -> PopupController? {
        isVisible(metric) ? controllers[metric] : nil
    }

    func toggle(_ metric: Metric, at button: NSStatusBarButton, reading: MetricReading?, processLimit: Int) {
        if let controller = controllers[metric], controller.isVisible { controller.close(); return }
        guard button.window?.screen != nil else { return }
        let controller = PopupController(metric: metric, defaults: defaults, onSettings: { [weak self] in self?.settings(metric) },
                                         onVisibilityChanged: { [weak self] shown in
            guard let self else { return }
            if !shown {
                controllers.removeValue(forKey: metric)
                visibleSections.removeValue(forKey: metric)
                processes.removeValue(forKey: metric)
                pendingDetails.removeValue(forKey: metric)
                extras.removeValue(forKey: metric)
                summaries.removeValue(forKey: metric)
                hiddenSections.removeValue(forKey: metric)
            }
            visibilityChanged(metric, shown)
        })
        controllers[metric] = controller
        hiddenSections[metric] = metric.hiddenPopupSections(in: defaults)
        if metric == .cpu || metric == .ram { setProcessLimit(processLimit, for: metric) }
        if metric == .sensors {
            pendingDetails[metric] = .loading(title: "Hardware sensors", message: "Reading sensors…", reservingRows: 3)
        } else if metric == .network {
            pendingDetails[metric] = .loading(title: "Connection details", message: "Reading network configuration…", reservingRows: 4)
        }
        units = PopupUnits(defaults)
        render(reading, for: metric)
        controller.show(below: button)
        if !controller.isVisible { controllers.removeValue(forKey: metric) }
    }

    func closeDisabled(_ enabled: Set<Metric>) {
        for metric in Metric.allCases where !enabled.contains(metric) {
            controllers[metric]?.close()
            if active.contains(metric) {
                histories[metric]?.gap()
                if metric == .sensors { sensorCharts.gap() }
            }
        }
        active = enabled
    }

    func update(_ reading: MetricReading, details: CPUDetails? = nil, sensorDetailsLoaded: Bool = false) {
        histories[reading.metric]?.record(reading)
        if case let .sensors(sample) = reading, let history = histories[.sensors] {
            sensorCharts.record(sample, preferences: sensorOptions, capacity: history.capacity)
        } else if case .unavailable(.sensors, _) = reading {
            sensorCharts.gap()
        }
        if sensorDetailsLoaded { pendingDetails.removeValue(forKey: .sensors) }
        render(reading, for: reading.metric, details: details)
    }

    func setProcessLimit(_ count: Int, for metric: Metric) {
        guard controllers[metric] != nil else { return }
        processes[metric] = count > 0
            ? .loading(title: "Top processes", message: "Collecting process usage…", reservingRows: count)
            : nil
        present(metric)
    }

    func setProcesses(_ rows: [PopupRow], for metric: Metric) {
        let section = PopupSection(title: "Top processes", rows: rows.isEmpty ? [PopupRow("No processes", nil)] : rows)
        guard isVisible(metric), processes[metric] != nil, processes[metric] != section else { return }
        processes[metric] = section
        present(metric)
    }

    func setExtraRows(_ rows: [PopupRow], for metric: Metric) {
        guard isVisible(metric), extras[metric] != rows else { return }
        pendingDetails.removeValue(forKey: metric)
        extras[metric] = rows
        present(metric)
    }

    private func render(_ reading: MetricReading?, for metric: Metric, details: CPUDetails? = nil) {
        guard controllers[metric] != nil, let history = histories[metric], let units else { return }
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
            visibleSections[metric] = cpuSections(sample, history: history, units: units, frequency: details?.frequency)
        case .ram:
            let sample: RAMSample? = if case let .ram(value) = reading { value } else { nil }
            summaries[metric] = ramSummary(sample)
            visibleSections[metric] = ramSections(sample, history: history)
        case .network:
            let sample: NetworkSample? = if case let .network(value) = reading { value } else { nil }
            visibleSections[metric] = networkSections(sample, history: history, units: units)
        case .sensors:
            let sample: SensorsSample? = if case let .sensors(value) = reading { value } else { nil }
            var sections = sensorCharts.sections(sample, history: history, units: units, preferences: sensorOptions,
                                                 showGroups: pendingDetails[metric] == nil)
            if pendingDetails[metric] == nil, case .unavailable = reading {
                sections.append(PopupSection(title: "Hardware sensors", rows: [PopupRow("Sensor readings unavailable", nil)]))
            }
            visibleSections[metric] = sections
        case .gpu, .disk, .battery, .bluetooth, .clock:
            var sections: [PopupSection]
            if case let .module(sample) = reading {
                sections = sample.sections
                if sections.isEmpty, !sample.detailsLoaded, needsDetailSample(for: metric) {
                    sections = [.loading(title: metric.rawValue, message: "Reading \(metric.rawValue)…")]
                }
            } else if case let .unavailable(_, message) = reading {
                sections = [PopupSection(title: metric.rawValue, rows: [PopupRow("Unavailable", message)])]
            } else {
                sections = [.loading(title: metric.rawValue, message: "Reading \(metric.rawValue)…")]
            }
            switch metric {
            case .gpu, .battery:
                sections.append(PopupSection(title: "History", chart: history.chart(unit: "%")))
            case .disk:
                sections.append(PopupSection(title: "Read history", chart: history.chart(unit: " B/s")))
                sections.append(PopupSection(title: "Write history", chart: history.chart(unit: " B/s", second: true)))
            default: break
            }
            visibleSections[metric] = sections
        }
        present(metric)
    }

    private func present(_ metric: Metric) {
        guard var sections = visibleSections[metric] else { return }
        if let hidden = hiddenSections[metric], hidden.isSuperset(of: metric.popupSections) {
            controllers[metric]?.update(PopupModel(sections: [PopupSection(title: "No visible sections")]))
            return
        }
        if let rows = extras[metric], !rows.isEmpty {
            let title = metric == .network ? "Connection details" : "Details"
            if let index = sections.firstIndex(where: { $0.title == title }) {
                let section = sections[index]
                sections[index] = PopupSection(title: title, rows: section.rows + rows, chart: section.chart)
            } else {
                sections.append(PopupSection(title: title, rows: rows))
            }
        }
        if let pending = pendingDetails[metric] { sections.append(pending) }
        if let processSection = processes[metric] { sections.append(processSection) }
        sections.removeAll { !shows($0.visibilityTitle, in: metric) }
        let summary = shows("Summary", in: metric) ? summaries[metric] : nil
        if sections.isEmpty, summary == nil {
            sections = [PopupSection(title: "No visible sections", rows: [])]
        }
        controllers[metric]?.update(PopupModel(sections: sections, summary: summary))
    }
}
