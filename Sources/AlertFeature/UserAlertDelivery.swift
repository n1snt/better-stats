import Foundation
import UserNotifications

@MainActor
public protocol AlertDelivery: AnyObject {
    func show(id: String, title: String, subtitle: String)
    func clear(id: String)
}

@MainActor
public final class UserAlertDelivery: AlertDelivery {
    private var jobs: [String: Task<Void, Never>] = [:]
    public init() {}

    /// Call only in response to an explicit user action, never on launch or first sample.
    public static func requestPermission() async throws -> Bool {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return false }
        return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    public func show(id: String, title: String, subtitle: String) {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        jobs[id]?.cancel()
        jobs[id] = Task {
            let center = UNUserNotificationCenter.current()
            let status = await center.notificationSettings().authorizationStatus
            guard !Task.isCancelled, status == .authorized || status == .provisional else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.subtitle = subtitle
            content.sound = .default
            do { try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil)) }
            catch { NSLog("Better Stats notification: %@", error.localizedDescription) }
        }
    }

    public func clear(id: String) {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        jobs.removeValue(forKey: id)?.cancel()
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}
