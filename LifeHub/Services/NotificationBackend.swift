import Foundation
import UserNotifications

@MainActor protocol NotificationBackend {
    func authorizationStatus() async -> UNAuthorizationStatus

    func requestAuthorization() async throws -> Bool

    func pendingRequests() async -> [PlannedNotification]

    func deliveredRequests() async -> [PlannedNotification]

    func removePending(identifiers: [String])

    func add(_ request: PlannedNotification) async throws
}

@MainActor final class SystemNotificationBackend: NotificationBackend {
    private let center = UNUserNotificationCenter.current()

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    func pendingRequests() async -> [PlannedNotification] {
        await center.pendingNotificationRequests().map(Self.decode)
    }

    func deliveredRequests() async -> [PlannedNotification] {
        await center.deliveredNotifications().map { Self.decode($0.request) }
    }

    func removePending(identifiers: [String]) { center.removePendingNotificationRequests(withIdentifiers: identifiers) }

    func add(_ request: PlannedNotification) async throws {
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        content.sound = .default
        var metadata: [String: Any] = ["owner": request.ownerID.uuidString, "date": request.date.timeIntervalSince1970]
        if let fingerprint = request.weatherFingerprint { metadata["weatherFingerprint"] = fingerprint }
        content.userInfo = metadata
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: request.date)
        components.timeZone = calendar.timeZone
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try await center.add(UNNotificationRequest(identifier: request.identifier, content: content, trigger: trigger))
    }

    private static func decode(_ request: UNNotificationRequest) -> PlannedNotification {
        let info = request.content.userInfo
        // Keep all pending entries in the inventory, including notifications outside our ownership.
        return PlannedNotification(
            identifier: request.identifier,
            ownerID: (info["owner"] as? String).flatMap(UUID.init(uuidString:)) ?? UUID(
                uuidString: "00000000-0000-0000-0000-000000000000"
            )!,
            title: request.content.title,
            body: request.content.body,
            date: (info["date"] as? Double).map(Date.init(timeIntervalSince1970:)) ?? .distantFuture,
            weatherFingerprint: info["weatherFingerprint"] as? String
        )
    }
}
