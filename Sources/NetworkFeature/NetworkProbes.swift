import Foundation
import Network

public enum NetworkProbeResult: Equatable, Sendable {
    case reachable(milliseconds: Double?), unreachable, unavailable
}

/// No redirects or stored credentials. Each probe contacts only the endpoint the user selected.
private final class ProbeDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

public enum NetworkProbes {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 5
        return URLSession(configuration: config, delegate: ProbeDelegate(), delegateQueue: nil)
    }()

    static func httpURL(_ host: String) -> URL? {
        guard !host.isEmpty, host.utf8.count <= 2048, !host.contains(where: { $0.isWhitespace || $0.isNewline }),
              let parts = URLComponents(string: host.contains("://") ? host : "https://" + host),
              ["http","https"].contains(parts.scheme?.lowercased()), parts.user == nil, parts.password == nil,
              let name = parts.host, !name.isEmpty, parts.fragment == nil else { return nil }
        return parts.url
    }

    public static func http(host: String) async -> NetworkProbeResult {
        guard let url = httpURL(host), !Task.isCancelled else { return .unavailable }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 4)
        request.httpMethod = "HEAD"
        let start = DispatchTime.now().uptimeNanoseconds
        do {
            let (_, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return .unavailable }
            return (200..<400).contains(http.statusCode)
                ? .reachable(milliseconds: Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6) : .unreachable
        } catch let error as URLError {
            switch error.code {
            case .timedOut, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .notConnectedToInternet, .networkConnectionLost:
                return .unreachable
            default: return .unavailable
            }
        } catch { return .unavailable }
    }

    public static func publicAddress() async -> NetworkConfiguration.Address? {
        guard !Task.isCancelled, let url = URL(string: "https://ip.mac-stats.com") else { return nil }
        do {
            let (bytes, response) = try await session.bytes(from: url)
            defer { bytes.task.cancel() }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            var data = Data()
            for try await byte in bytes {
                guard data.count < 4096 else { return nil }
                data.append(byte)
            }
            return decodePublicAddress(data)
        } catch {}
        return nil
    }

    static func decodePublicAddress(_ data: Data) -> NetworkConfiguration.Address? {
        struct Response: Decodable { let ipv4: String?; let ipv6: String? }
        guard let decoded = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        if let ip = decoded.ipv4.flatMap(NetworkConfiguration.Address.init), case .v4 = ip { return ip }
        if let ip = decoded.ipv6.flatMap(NetworkConfiguration.Address.init), case .v6 = ip { return ip }
        return nil
    }

    static func pingTarget(_ host: String) -> String? {
        guard !host.isEmpty, host.utf8.count <= 253, !host.hasPrefix("-") else { return nil }
        if let address = NetworkConfiguration.Address(host) { return address.description }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.allSatisfy({ label in
            !label.isEmpty && label.count <= 63 && label.first != "-" && label.last != "-" &&
            label.utf8.allSatisfy { (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }
        }) else { return nil }
        return host
    }

    public static func icmp(host: String) async -> NetworkProbeResult {
        guard let target = pingTarget(host), !Task.isCancelled else { return .unavailable }
        let tool = NetworkTool()
        return await withTaskCancellationHandler {
            do {
                let ipv6 = IPv6Address(target) != nil
                let flags = ipv6 ? ["-n", "-c", "1"] : ["-n", "-c", "1", "-t", "2"]
                let (status, bytes) = try tool.execute(ipv6 ? "/sbin/ping6" : "/sbin/ping", flags + [target])
                if status == 2 { return .unreachable } // Darwin ping: no replies received.
                guard status == 0, let text = String(data: bytes, encoding: .utf8) else { return .unavailable }
                let latency = text.range(of: "time=").flatMap { range in
                    Double(text[range.upperBound...].prefix { $0.isNumber || $0 == "." })
                }.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
                return .reachable(milliseconds: latency)
            } catch { return .unavailable }
        } onCancel: { tool.cancel() }
    }
}
