import SwiftUI

public struct PopupClock: Equatable, Sendable {
    public let name: String
    public let time: String?
    let zoneLabel, weekday: String?
    let hands: [Double] // Clockwise turns from twelve: hour, minute, second.

    public init(name: String, time: String?, date: Date?, zone: TimeZone?, isLocal: Bool,
                localCalendar: Calendar = .current) {
        self.name = name
        self.time = time
        guard let date, let zone else { zoneLabel = nil; weekday = nil; hands = []; return }
        var remote = localCalendar
        remote.timeZone = zone
        let parts = remote.dateComponents([.hour, .minute, .second], from: date)
        if let h = parts.hour, let m = parts.minute, let s = parts.second {
            hands = [(Double(h % 12) + Double(m) / 60) / 12, Double(m) / 60, Double(s) / 60]
        } else { hands = [] }
        let seconds = zone.secondsFromGMT(for: date), minutes = abs(seconds) / 60 % 60
        zoneLabel = "GMT\(seconds < 0 ? "−" : "+")\(abs(seconds) / 3600)" + (minutes == 0 ? "" : String(format: ":%02d", minutes))
        if isLocal { weekday = nil; return }
        var day = date.formatted(.dateTime.calendarStyle(remote).weekday(.abbreviated))
        // Day ordinality can be absolute across zones. Compare civil dates at the sampled offsets.
        func civilDay(_ offset: Int) -> Double { floor((date.timeIntervalSince1970 + Double(offset)) / 86_400) }
        if let diff = Int(exactly: civilDay(seconds) - civilDay(localCalendar.timeZone.secondsFromGMT(for: date))), diff != 0 {
            day += " · \(diff > 0 ? "+" : "")\(diff)"
        }
        weekday = day
    }
}

struct ClockPopupRow: View {
    let clock: PopupClock
    var body: some View {
        HStack(spacing: 8) {
            Canvas { context, size in
                let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
                context.stroke(Path(ellipseIn: rect), with: .color(.secondary), lineWidth: 1)
                let center = CGPoint(x: rect.midX, y: rect.midY)
                for (i, turn) in clock.hands.enumerated() {
                    let radius = rect.width / 2 - [6.0, 3.0, 2.0][i], angle = turn * 2 * .pi
                    var path = Path()
                    path.move(to: center)
                    path.addLine(to: CGPoint(x: center.x + sin(angle) * radius, y: center.y - cos(angle) * radius))
                    context.stroke(path, with: .color(i == 2 ? .red : .primary), lineWidth: i == 2 ? 1 : 2)
                }
            }.frame(width: 32, height: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(clock.name).font(.caption).foregroundStyle(.secondary)
                Text(clock.time ?? "—").font(.body.monospacedDigit())
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                if let zone = clock.zoneLabel { Text(zone) }
                if let day = clock.weekday { Text(day) }
            }.font(.caption).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .help("\(clock.name): \(clock.time ?? "Unavailable")")
    }
}
