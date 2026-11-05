import UIKit
import UserNotifications
import Combine
import SwiftData

@MainActor enum NotificationRoute {
    static func item(ownerID: UUID, items: [LifeItem]) -> LifeItem? {
        items.first { $0.modelContext != nil && ($0.id == ownerID || $0.weatherReminder?.id == ownerID) }
    }
}

@MainActor final class NotificationRouter: ObservableObject {
    static let shared = NotificationRouter()
    @Published var pendingOwner: UUID?
}

final class NotificationAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) { completionHandler([.banner, .list, .sound]) }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
            let raw = response.notification.request.content.userInfo["owner"] as? String,
            let owner = UUID(uuidString: raw)
        {
            Task { @MainActor in NotificationRouter.shared.pendingOwner = owner }
        }
        completionHandler()
    }
}
