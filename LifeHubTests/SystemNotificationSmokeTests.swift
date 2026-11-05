import XCTest
import UserNotifications
@testable import LifeHub

@MainActor final class SystemNotificationSmokeTests: XCTestCase {
    func testActualLocalRequestIsQueuedAndDelivered() async throws {
        guard ProcessInfo.processInfo.environment["LIFEHUB_NOTIFICATION_SMOKE"] == "1" else {
            throw XCTSkip("Opt-in real simulator notification check after explicit UI permission setup")
        }
        let system = UNUserNotificationCenter.current()
        guard await system.notificationSettings().authorizationStatus == .authorized else {
            throw XCTSkip("Enable notifications through the app first")
        }
        let backend = SystemNotificationBackend()
        let id = "verification.notification.\(UUID())"
        defer {
            system.removePendingNotificationRequests(withIdentifiers: [id])
            system.removeDeliveredNotifications(withIdentifiers: [id])
        }
        let request = PlannedNotification(
            identifier: id,
            ownerID: UUID(),
            title: "LifeHub verification",
            body: "A local notification delivery test.",
            date: Date.now.addingTimeInterval(5),
            weatherFingerprint: nil
        )
        try await backend.add(request)
        let pending = await backend.pendingRequests()
        XCTAssertTrue(pending.contains { $0.identifier == id })
        var delivered = false
        for _ in 0..<20 {
            try await Task.sleep(for: .seconds(1))
            if await backend.deliveredRequests().contains(where: { $0.identifier == id }) {
                delivered = true
                break
            }
        }
        XCTAssertTrue(delivered, "The actual iOS notification inventory should confirm delivery")
    }
}
