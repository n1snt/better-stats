import Foundation
import MonitoringCore
import NetworkFeature

extension AppDelegate {
    var needsNetworkTextConfiguration: Bool {
        networkOptions.textWidgetEnabled && ["$addr.private", "$interface.", "$type", "$wifi."].contains(where: networkOptions.textTemplate.contains)
    }
    var needsNetworkTextWiFi: Bool {
        networkOptions.textWidgetEnabled && (networkOptions.textTemplate.contains("$wifi.") || networkOptions.textTemplate.contains("$interface.transmitRate"))
    }

    func withNetworkProbeStatus(_ reading: MetricReading) -> MetricReading {
        guard case let .network(raw) = reading else { return reading }
        let probe = networkDetails.probes
        var sample = raw.withConnectivity(probe.status)
        if networkOptions.textWidgetEnabled {
            sample.widgetText = NetworkWidgetText.render(networkOptions.textTemplate, options: networkOptions, sample: sample,
                config: networkDetails.snapshot, wifi: networkDetails.wifi, publicIP: probe.address, status: probe.status,
                reachable: networkDetails.reachable)
        }
        if popups.isVisible(.network), popups.shows("Connectivity history", in: .network), !networkOptions.probeHost.isEmpty {
            sample.latencyHistory = probe.latencyHistory
        }
        return .network(sample)
    }
}

enum NetworkWidgetText {
    private static let tokens = try! NSRegularExpression(pattern: #"\$[A-Za-z]+(?:\.[A-Za-z0-9]+)?"#)
    static func render(_ template: String, options: NetworkPreferences, sample: NetworkSample, config: NetworkConfiguration?,
                       wifi: WiFiDetails?, publicIP: NetworkConfiguration.Address?, status: NetworkProbeResult?, reachable: Bool?) -> String {
        let result = NSMutableString(string: template)
        let rates = options.widgetRates(upload: sample.sentBytesPerSecond, download: sample.receivedBytesPerSecond)
        let device = config?.interfaces.first { $0.id == config?.selectedInterface }
        let local4 = config?.localIPv4.first?.debugDescription
        let local6 = config?.localIPv6.first?.debugDescription
        for hit in tokens.matches(in: template, range: NSRange(location: 0, length: result.length)).reversed() {
            let value: String?
            switch result.substring(with: hit.range) {
            case "$upload": value = options.speed(rates.upload)
            case "$download": value = options.speed(rates.download)
            case "$upload.total": value = bytes(sample.totalSentBytes)
            case "$download.total": value = bytes(sample.totalReceivedBytes)
            case "$addr.public": value = publicIP?.description
            case "$addr.publicV4": if case .v4 = publicIP { value = publicIP?.description } else { value = nil }
            case "$addr.publicV6": if case .v6 = publicIP { value = publicIP?.description } else { value = nil }
            case "$addr.private": value = local4 ?? local6
            case "$addr.privateV4": value = local4
            case "$addr.privateV6": value = local6
            case "$interface.BSDName": value = sample.interfaceName
            case "$interface.displayName": value = device?.name
            case "$interface.transmitRate": value = wifi?.transmitMbps?.formatted()
            case "$interface.address": value = device?.hardwareAddress
            case "$type": value = device?.type
            case "$wifi.ssid": value = wifi?.ssid
            case "$wifi.bssid": value = wifi?.bssid
            case "$wifi.RSSI": value = wifi?.rssiDBm.map(String.init)
            case "$wifi.noise": value = wifi?.noiseDBm.map(String.init)
            case "$wifi.standard": value = wifi?.standard
            case "$wifi.mode": value = wifi?.mode
            case "$wifi.security": value = wifi?.security
            case "$wifi.channel", "$wifi.channelNumber": value = wifi?.channel.map(String.init)
            case "$wifi.channelWidth": value = wifi?.widthMHz.map { "\($0) MHz" }
            case "$wifi.channelBand": value = wifi?.bandGHz.map { "\($0.formatted()) GHz" }
            case "$status": value = reachable.map { $0 ? "UP" : "DOWN" }
            case "$icmp.status": value = sample.connected.map { $0 ? "UP" : "DOWN" }
            case "$icmp.latency":
                if case let .reachable(ms) = status { value = ms.map { "\($0.formatted()) ms" } } else { value = nil }
            default: value = nil
            }
            result.replaceCharacters(in: hit.range, with: value ?? "—")
        }
        return result as String
    }

    private static func bytes(_ count: UInt64) -> String {
        Int64(exactly: count).map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "\(count) B"
    }
}
