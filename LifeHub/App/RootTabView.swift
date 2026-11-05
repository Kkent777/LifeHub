import SwiftUI
import SwiftData
import Combine

struct RootTabView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var systemTextSize
    @StateObject private var weather = WeatherCenter()
    @StateObject private var reminders = ReminderCenter()
    @State private var notificationItem: LifeItem?
    @AppStorage(PreferenceKeys.appearance) private var appearance = "dark"
    @AppStorage(PreferenceKeys.textSizeChoice) private var textSizeChoice = AppTextSize.medium.rawValue
    var body: some View {
        TabView {
            NavigationStack { TodayView() }.tabItem { Label("Today", systemImage: "house.fill") }
            NavigationStack { LifeListView() }.tabItem { Label("Life", systemImage: "list.bullet") }
            NavigationStack { AIPlannerView() }.tabItem { Label("AI Planner", systemImage: "sparkles") }
            NavigationStack {
                NotificationSettingsView()
                    .navigationBarTitleDisplayMode(.large)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            NavigationLink {
                                SettingsView()
                            } label: {
                                Label("Settings", systemImage: "gearshape")
                            }
                            .accessibilityIdentifier("openAppSettings")
                        }
                    }
            }
            .tabItem { Label("Notifications", systemImage: "bell") }
        }
        .environmentObject(weather).environmentObject(reminders)
        .preferredColorScheme(appearance == "system" ? nil : (appearance == "light" ? .light : .dark))
        .onAppear {
            if !["light", "dark", "system"].contains(appearance) { appearance = "dark" }
        }
        .sheet(item: $notificationItem) { item in
            NavigationStack {
                LifeItemDetailView(item: item)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Close") { notificationItem = nil } }
                    }
            }
        }
        .onReceive(NotificationRouter.shared.$pendingOwner.compactMap { $0 }) { owner in
            // @Published emits before assigning: consume on the next actor turn.
            Task { @MainActor in
                if let items = try? context.fetch(FetchDescriptor<LifeItem>()) {
                    notificationItem = NotificationRoute.item(ownerID: owner, items: items)
                }
                NotificationRouter.shared.pendingOwner = nil
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .lifeItemsChanged)) { _ in
            Task { await synchronize(refreshWeather: true) }
        }
        .onReceive(weather.$forecasts.dropFirst()) { _ in Task { await synchronize() } }
        .onReceive(reminders.$isEnabled.dropFirst()) { _ in Task { await synchronize() } }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await synchronize(refreshWeather: true) } }
        }
        .task {
            await synchronize(refreshWeather: true)
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(60)) } catch { break }
                await synchronize(refreshWeather: true)
            }
        }
        .dynamicTypeSize((AppTextSize(rawValue: textSizeChoice) ?? .medium).resolved(relativeTo: systemTextSize))
    }

    @MainActor private func synchronize(refreshWeather: Bool = false) async {
        guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }
        do {
            let items = try context.fetch(FetchDescriptor<LifeItem>())
            await reminders.reconcile(items: items, forecasts: weather.forecasts)
            if refreshWeather {
                await weather.refresh(weather.location)
                let locations = Set(
                    items.compactMap { item -> WeatherLocation? in
                        guard item.modelContext != nil, !item.isCompleted, let rule = item.weatherReminder,
                            rule.isEnabled, rule.activityDate > .now,
                            rule.activityDate < Date.now.addingTimeInterval(WeatherPlanning.activityHorizon)
                        else { return nil }
                        return rule.location
                    }
                )
                for location in locations { await weather.refresh(location) }
                // Read again after network awaits: the user may have edited or deleted records.
                await reminders.reconcile(
                    items: try context.fetch(FetchDescriptor<LifeItem>()),
                    forecasts: weather.forecasts
                )
            }
        } catch { /* Persistence failure is shown by the originating save/open flow. */  }
    }
}

#Preview {
    if let container = try? PreviewData.makeContainer() { RootTabView().modelContainer(container).tint(Theme.accent) }
}
