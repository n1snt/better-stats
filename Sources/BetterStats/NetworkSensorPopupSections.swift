import Foundation
import NetworkFeature
import PopupUI
import SensorsFeature

func networkSections(_ sample: NetworkSample?, history: PopupHistory, units: PopupUnits) -> [PopupSection] {
    func bytes(_ count: UInt64?) -> String? {
        guard let count else { return nil }
        if count == 0 { return "0 KB" }
        if let value = Int64(exactly: count) { return ByteCountFormatter.string(fromByteCount: value, countStyle: .file) }
        return "\(count.formatted()) B"
    }
    return [
        PopupSection(title: "Bandwidth", rows: [
            PopupRow("Downloading", sample.flatMap { units.speed($0.receivedBytesPerSecond) }),
            PopupRow("Uploading", sample.flatMap { units.speed($0.sentBytesPerSecond) })
        ]),
        PopupSection(title: "Download history", chart: history.chart(unit: " B/s")),
        PopupSection(title: "Upload history", chart: history.chart(unit: " B/s", second: true)),
        PopupSection(title: "Interface", rows: [
            PopupRow("Interface", sample?.interfaceName),
            PopupRow("Total upload", bytes(sample?.totalSentBytes)), PopupRow("Total download", bytes(sample?.totalReceivedBytes))
        ])
    ]
}

func sensorSections(_ sample: SensorsSample?, history: PopupHistory, units: PopupUnits, showGroups: Bool = true) -> [PopupSection] {
    let sensor = sample?.selected
    let chart: PopupChart
    if history.sensorUnit == .celsius {
        chart = history.chart(unit: " " + units.temperature.symbol, convert: units.degrees)
    } else {
        chart = history.chart(unit: history.sensorUnit.map { " " + $0.rawValue } ?? "")
    }
    var sections = [PopupSection(title: sensor?.name ?? "Selected sensor", rows: [
        PopupRow("Reading", sensor.flatMap(units.sensor))
    ], chart: chart)]
    guard showGroups else { return sections }
    let groups: [(SensorUnit, String)] = [(.rpm, "Fans"), (.celsius, "Temperature"), (.volts, "Voltage"),
                                          (.amperes, "Current"), (.watts, "Power"), (.wattHours, "Energy")]
    let readings = Dictionary(grouping: sample?.readings ?? [], by: \.unit)
    for (unit, title) in groups {
        guard let members = readings[unit] else { continue }
        sections.append(PopupSection(title: title, rows: members.map { PopupRow($0.name, units.sensor($0)) }))
    }
    return sections
}
