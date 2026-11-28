import Foundation
import MonitoringCore
import PopupUI

final class DiskReader {
    struct Space {
        let total, free: Int64
        var used: Int64 { total - free }
        var fraction: Double { Double(used) / Double(total) }

        init?(total: Int64?, free: Int64?) {
            guard let total, let free, total > 0, (0...total).contains(free) else { return nil }
            self.total = total
            self.free = free
        }
        static func read(_ volume: DiskVolume) -> Self? {
            var fs = statfs()
            guard statfs(volume.url.path, &fs) == 0,
                  withUnsafeBytes(of: fs.f_mntfromname, { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }) == "/dev/" + volume.bsd,
                  let blocks = Int64(exactly: fs.f_blocks), let available = Int64(exactly: fs.f_bavail) else { return nil }
            let (total, overflow) = blocks.multipliedReportingOverflow(by: Int64(fs.f_bsize))
            let (free, freeOverflow) = available.multipliedReportingOverflow(by: Int64(fs.f_bsize))
            guard !overflow, !freeOverflow else { return nil }
            return Self(total: total, free: free)
        }
    }
    private let changes = DiskMountEvents()
    private let smart = DiskSMART()
    private var volumes: [DiskVolume]?
    private var drivers: [String: DiskDriver] = [:]
    private var visitedVolumes: Set<String> = []
    private var previous: [UInt64: DiskCounters] = [:]
    private var recoverable: [String: (time: TimeInterval, bytes: Int64?)] = [:]
    private var processes = DiskProcesses()
    private var volumeHistory = DiskVolumeHistories()
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    static func size(_ value: Int64) -> String { ByteCountFormatter.string(fromByteCount: value, countStyle: .decimal) }

    func read(details: Bool) throws -> ModuleSample {
        if changes.takeChanges() || volumes == nil {
            volumes = DiskVolume.discover()
            drivers.removeAll()
            visitedVolumes.removeAll()
            recoverable.removeAll()
        }
        let removable = defaults.bool(forKey: DiskSetting.removable.rawValue)
        let visible = volumes?.filter { !$0.removable || removable } ?? []
        let selection = defaults.string(forKey: DiskSetting.volume.rawValue) ?? ""
        let main = selection.isEmpty ? visible.first { $0.url.path == "/" } : visible.first { $0.id == selection || $0.name == selection }
        let hidden = details ? Metric.disk.hiddenPopupSections(in: defaults) : []
        let format = details ? DiskRateFormat(defaults) : nil
        let readCharts = details && !hidden.contains("Per-volume read history")
        let writeCharts = details && !hidden.contains("Per-volume write history")
        let capacity = readCharts || writeCharts ? PopupHistory.capacity(for: .disk, defaults: defaults) : 0
        var visibleCharts: Set<String> = []
        var sample = ModuleSample(metric: .disk, sourceName: main?.name)
        var current = [UInt64: DiskCounters]()
        defer { previous = current }
        for volume in visible {
            let isMain = volume.id == main?.id
            let showSpace = details && !hidden.contains("Volume")
            let showIO = details && !hidden.contains("Activity")
            if isMain || showSpace {
                let space = availableSpace(volume)
                if isMain, let space {
                    sample.fraction = space.fraction
                    sample.lines = [Self.size(space.free), Self.size(space.used)]
                    let template = defaults.string(forKey: DiskSetting.text.rawValue) ?? "$capacity.free/$capacity.total"
                    sample.text = Self.text(template, space: space)
                }
                if showSpace {
                    var rows = [PopupRow("Mount point", volume.url.path), PopupRow("Format", volume.fileSystem)]
                    if let model = volume.model { rows.append(.init("Device", model)) }
                    if let connection = volume.connection { rows.append(.init("Connection", connection)) }
                    rows += [PopupRow("Used", space.map { Self.size($0.used) }), PopupRow("Available", space.map { Self.size($0.free) }),
                             PopupRow("Capacity", space.map { Self.size($0.total) })]
                    sample.sections.append(.init(title: volume.name, rows: rows, visibilityTitle: "Volume"))
                }
            }
            if isMain || showIO || readCharts || writeCharts {
                var rates: (read: Double?, write: Double?) = (nil, nil)
                if visitedVolumes.insert(volume.id).inserted { drivers[volume.id] = DiskDriver(bsd: volume.bsd) }
                if let driver = drivers[volume.id] {
                    let counters = current[driver.id] ?? driver.counters()
                    rates = counters.rates(since: previous[driver.id])
                    current[driver.id] = counters
                }
                if isMain { sample.readRate = rates.read; sample.writeRate = rates.write }
                if showIO {
                    sample.sections.append(.init(title: "\(volume.name) activity", rows: [
                        PopupRow("Read", format?.speed(rates.read)), PopupRow("Write", format?.speed(rates.write))
                    ], visibilityTitle: "Activity"))
                }
                if !isMain, readCharts || writeCharts, let driver = drivers[volume.id] {
                    visibleCharts.insert(volume.id)
                    sample.sections += volumeHistory.sections(id: volume.id, name: volume.name, driver: driver.id,
                        read: rates.read, write: rates.write, showRead: readCharts, showWrite: writeCharts, capacity: capacity)
                }
            }
        }
        volumeHistory.keep(visibleCharts)
        guard details else { processes = DiskProcesses(); return sample }
        if main == nil, !hidden.contains("Volume") {
            sample.sections.insert(.init(title: "Volume", rows: [.init("Selected volume unavailable", nil)]), at: 0)
        }
        if !hidden.contains("SMART"), (defaults.object(forKey: DiskSetting.smart.rawValue) as? Bool ?? true), let main {
            if let driver = drivers[main.id], driver.nvmeSMART || (driver.ataSMART && defaults.bool(forKey: DiskSetting.ataSMART.rawValue)) {
                let interval = DiskSetting.smartIntervals.contains(defaults.integer(forKey: DiskSetting.smartInterval.rawValue))
                    ? defaults.integer(forKey: DiskSetting.smartInterval.rawValue) : 30
                sample.sections.append(smart.section(for: main, interval: interval, defaults: defaults))
            } else { sample.sections.append(.init(title: "SMART", rows: [.init("Drive health unavailable", nil)])) }
        }
        let limit = defaults.object(forKey: DiskSetting.processes.rawValue) as? Int ?? 5
        if !hidden.contains("Top processes"), [3, 5, 8, 10, 15].contains(limit), let format {
            sample.sections.append(processes.read(limit: limit, format: format))
        } else { processes = DiskProcesses() }
        return sample
    }

    static func text(_ template: String, space: Space) -> String {
        String(template.prefix(256))
            .replacingOccurrences(of: "$capacity.free", with: size(space.free))
            .replacingOccurrences(of: "$capacity.used", with: size(space.used))
            .replacingOccurrences(of: "$capacity.total", with: size(space.total))
            .replacingOccurrences(of: "$percentage.used", with: "\(Int(space.fraction * 100))%")
            .replacingOccurrences(of: "$percentage.free", with: "\(Int(Double(space.free) / Double(space.total) * 100))%")
    }

    private func availableSpace(_ volume: DiskVolume) -> Space? {
        guard let measured = Space.read(volume) else { return nil }
        guard volume.fileSystem == "apfs" else { return measured }
        let now = ProcessInfo.processInfo.systemUptime
        if recoverable[volume.id].map({ now - $0.time >= 60 }) ?? true {
            var path = volume.url
            path.removeAllCachedResourceValues()
            let estimate = try? path.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
            let bytes = estimate.flatMap { (measured.free...measured.total).contains($0) ? $0 - measured.free : nil }
            recoverable[volume.id] = (now, bytes)
        }
        guard let extra = recoverable[volume.id]?.bytes, extra <= measured.used else { return measured }
        return Space(total: measured.total, free: measured.free + extra)
    }
}
