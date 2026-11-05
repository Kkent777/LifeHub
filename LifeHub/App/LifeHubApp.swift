import SwiftUI
import SwiftData

@main struct LifeHubApp: App {
    @UIApplicationDelegateAdaptor(NotificationAppDelegate.self) private var appDelegate
    private let container: ModelContainer?

    init() {
        do {
            container = try Persistence.makeContainer()
            container?.mainContext.autosaveEnabled = false
        } catch {
            container = nil
            // Do not silently replace a failed persistent store with an empty one.
            print("LifeHub could not open its local store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            if let container {
                RootTabView().modelContainer(container).tint(Theme.accent)
            } else {
                ContentUnavailableView(
                    "Your data couldn’t be opened",
                    systemImage: "externaldrive.badge.exclamationmark",
                    description: Text("Please close LifeHub and try again. Your saved data has not been reset.")
                )
            }
        }
    }
}
