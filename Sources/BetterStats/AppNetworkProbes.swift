import Foundation
import MonitoringCore
import NetworkFeature
import PopupUI

/// Independent tasks: changing a display unit must not restart a probe or cause a public IP request.
@MainActor
final class AppNetworkProbes {
    private var addressTask: Task<Void, Never>?, probeTask: Task<Void, Never>?
    private var refresh: PublicIPRefresh?
    private var probe: Probe?
    private(set) var address: NetworkConfiguration.Address?
    private(set) var status: NetworkProbeResult?
    private(set) var latencyHistory: [Double?] = []
    private struct Probe: Equatable { let mode: NetworkProbeMode; let host: String; let interval: SampleInterval }

    func configure(_ settings: NetworkPreferences?,
                   onAddress: @escaping @MainActor (NetworkConfiguration.Address?) -> Void,
                   onProbe: @escaping @MainActor (NetworkProbeResult) -> Void) {
        let refresh = settings.flatMap { $0.publicIP ? $0.refresh : nil }
        if refresh != self.refresh {
            self.refresh = refresh
            addressTask?.cancel()
            addressTask = nil
            address = nil
            if let refresh {
                addressTask = Task { [weak self] in
                    repeat {
                        guard !Task.isCancelled else { return }
                        let ip = await NetworkProbes.publicAddress()
                        guard !Task.isCancelled else { return }
                        self?.address = ip
                        onAddress(ip)
                        guard let hours = refresh.hours else { return }
                        try? await Task.sleep(nanoseconds: UInt64(hours) * 3_600_000_000_000)
                    } while !Task.isCancelled
                }
            }
            onAddress(nil)
        }
        let probe = settings.flatMap {
            $0.probeHost.isEmpty ? nil : Probe(mode: $0.probeMode, host: $0.probeHost, interval: $0.probeInterval)
        }
        if probe != self.probe {
            self.probe = probe
            probeTask?.cancel()
            probeTask = nil
            status = nil
            latencyHistory = []
            if let probe {
                probeTask = Task { [weak self] in
                    repeat {
                        guard !Task.isCancelled else { return }
                        let status = probe.mode == .icmp ? await NetworkProbes.icmp(host: probe.host) : await NetworkProbes.http(host: probe.host)
                        guard !Task.isCancelled else { return }
                        self?.status = status
                        if let self {
                            if latencyHistory.count == 120 { latencyHistory.removeFirst() }
                            if case let .reachable(ms) = status { latencyHistory.append(ms) } else { latencyHistory.append(nil) }
                        }
                        onProbe(status)
                        try? await Task.sleep(nanoseconds: UInt64(probe.interval.rawValue) * 1_000_000_000)
                    } while !Task.isCancelled
                }
            }
            onProbe(.unavailable)
        }
    }

    var rows: [PopupRow] {
        var rows: [PopupRow] = []
        if refresh != nil { rows.append(PopupRow("Public IP", address?.description)) }
        if let probe {
            let value: String?
            switch status {
            case let .reachable(ms): value = ms.map { "Up · \($0.formatted(.number.precision(.fractionLength(1)))) ms" } ?? "Up"
            case .unreachable: value = "Down"
            case .unavailable, nil: value = nil
            }
            rows.append(PopupRow("\(probe.mode.rawValue.uppercased()) · \(probe.host)", value))
        }
        return rows
    }
}
