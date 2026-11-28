import Foundation
import Network

/// Demand-driven SNTP. One request at a time; dropping the reader cancels an outstanding lookup.
final class ClockNetworkTime: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.betterstats.clock.ntp", qos: .utility)
    private var connection: NWConnection?
    private var retryAfter: TimeInterval = 0
    private var measurement: (date: Date, received: TimeInterval)?
    // Unlike uptime, this advances during sleep; never replay a pre-sleep time after wake.
    private var monotonic: TimeInterval { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 }

    func date() -> Date? {
        queue.sync {
            let now = monotonic
            if now >= retryAfter, connection == nil {
                retryAfter = now + 60
                request()
            }
            guard let measurement, now - measurement.received < 120 else { return nil }
            return measurement.date.addingTimeInterval(now - measurement.received)
        }
    }

    private func request() {
        let started = monotonic
        let socket = NWConnection(host: "pool.ntp.org", port: 123, using: .udp)
        connection = socket
        socket.start(queue: queue)
        var packet = Data(repeating: 0, count: 48)
        packet[0] = 0x23 // NTP v4 client; opaque request timestamp is echoed by the server.
        var nonce = UInt64.random(in: 1...UInt64.max)
        packet.replaceSubrange(40..<48, with: withUnsafeBytes(of: &nonce) { Data($0) })
        let origin = packet.suffix(8)
        socket.send(content: packet, completion: .contentProcessed { [weak self, weak socket] error in
            guard let self, let socket, socket === connection else { return }
            guard error == nil else { finish(socket); return }
            let sent = monotonic
            socket.receiveMessage { [weak self, weak socket] data, _, _, error in
                guard let self, let socket, socket === connection else { return }
                let received = monotonic
                if received - started <= 2, error == nil, let data,
                   let date = Self.serverDate(data, origin: origin, near: Date(), roundTrip: received - sent) {
                    measurement = (date, received)
                }
                finish(socket)
            }
        })
        queue.asyncAfter(deadline: .now() + 2) { [weak self, weak socket] in
            if let self, let socket, socket === connection { finish(socket) }
        }
    }

    private func finish(_ socket: NWConnection) {
        socket.cancel()
        connection = nil
    }
    deinit { connection?.cancel() }

    static func serverDate(_ data: Data, origin: Data, near now: Date, roundTrip: TimeInterval = 0) -> Date? {
        guard data.count >= 48, (0...2).contains(roundTrip) else { return nil }
        let bytes = Array(data.prefix(48))
        guard bytes[0] >> 6 != 3, (3...4).contains((bytes[0] >> 3) & 7), bytes[0] & 7 == 4,
              (1...15).contains(bytes[1]), bytes[24..<32].elementsEqual(origin),
              bytes[32..<40].contains(where: { $0 != 0 }), bytes[40..<48].contains(where: { $0 != 0 }) else { return nil }
        let era = 4_294_967_296.0
        func word(_ index: Int) -> Double {
            Double(bytes[index..<index+4].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) })
        }
        func seconds(_ offset: Int) -> TimeInterval {
            let raw = word(offset) + word(offset + 4) / era - 2_208_988_800
            return raw + ((now.timeIntervalSince1970 - raw) / era).rounded() * era
        }
        let transmit = seconds(40), processing = transmit - seconds(32)
        guard processing >= 0, processing <= 2 else { return nil }
        return Date(timeIntervalSince1970: transmit + max(0, roundTrip - processing) / 2)
    }
}
