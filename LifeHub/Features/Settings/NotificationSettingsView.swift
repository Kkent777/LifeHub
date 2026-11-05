import SwiftUI
import UserNotifications

struct NotificationSettingsView: View {
    @EnvironmentObject private var reminders: ReminderCenter
    @AppStorage(PreferenceKeys.defaultReminderMinutes) private var defaultMinutes = LifeItemDraft.defaultReminderMinutes
    @State private var explaining = false
    @State private var openingSettings = false
    @State private var settingsError: String?
    var body: some View {
        List {
            Group {
                Section("Permission") {
                    Text(permissionText).accessibilityIdentifier("notificationPermissionStatus")
                    if reminders.authorization == .notDetermined {
                        Button("Enable notifications") { explaining = true }
                    }
                    Button("Open system settings") { Task { await openNotificationSettings() } }
                        .disabled(openingSettings).accessibilityIdentifier("openNotificationSettings")
                }
                Section {
                    Toggle("LifeHub reminders", isOn: $reminders.isEnabled)
                    Text(
                        "Turn off to cancel LifeHub’s scheduled alerts. Turning on checks your saved future reminders again."
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Default timing for new items") {
                    Picker("Before due date", selection: $defaultMinutes) {
                        Text("At due time").tag(0)
                        Text("15 minutes").tag(15)
                        Text("1 hour").tag(60)
                        Text("1 day").tag(1440)
                    }
                    Text(
                        "Existing items keep their own settings. Expiry advance notice controls when an item appears in Today; its notification uses the reminder timing you choose."
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }
                Section("How reminders work") {
                    Text(
                        "Future task, bill, expiry and routine reminders can arrive while LifeHub is closed once they have been scheduled."
                    )
                    Text(
                        "Weather alerts are scheduled after a fresh forecast matches your activity’s place, hour and threshold. Open LifeHub before an activity to refresh the forecast. Forecast checks while the app is closed are not guaranteed."
                    )
                    Text(
                        "Missed reminder times are skipped. Scheduled does not mean delivered; Focus and system settings can affect alerts."
                    )
                    Text("Notification settings do not change your saved items.")
                }
                .font(.footnote)
                if let error = reminders.lastError {
                    Section("Scheduling issue") { Text(error).foregroundStyle(Theme.danger) }
                }
            }
            .listRowBackground(Theme.surface)
        }
        .plannerListBackground().navigationTitle("Notifications").navigationBarTitleDisplayMode(.inline)
        .task { await reminders.refreshAuthorization() }
        .alert(
            "Couldn’t open notification settings",
            isPresented: Binding(get: { settingsError != nil }, set: { if !$0 { settingsError = nil } })
        ) {
            Button("OK") { settingsError = nil }
        } message: {
            Text(settingsError ?? "")
        }
        .sheet(isPresented: $explaining) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 20) {
                    Image(systemName: "bell.badge").font(.largeTitle).foregroundStyle(Theme.accent)
                    Text("A reminder before it slips your mind").font(.title2.bold())
                    Text(
                        "Allow alerts for reminders you enable on your items and weather plans. You can keep using LifeHub if you decline."
                    )
                    Button("Continue") {
                        Task {
                            _ = await reminders.requestAuthorization()
                            explaining = false
                            NotificationCenter.default.post(name: .lifeItemsChanged, object: nil)
                        }
                    }
                    .buttonStyle(EmeraldPrimaryStyle())
                    Button("Not now") { explaining = false }
                    Spacer()
                }
                .padding(24).emeraldBackground().navigationTitle("Allow reminders")
                .navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.medium, .large])
        }
    }

    // Request the required permission from an explicit tap before opening the relevant iOS page.
    @MainActor private func openNotificationSettings() async {
        openingSettings = true
        defer { openingSettings = false }
        await reminders.refreshAuthorization()
        if reminders.authorization == .notDetermined {
            _ = await reminders.requestAuthorization()
            NotificationCenter.default.post(name: .lifeItemsChanged, object: nil)
            if reminders.authorization == .notDetermined {
                settingsError = reminders.lastError ?? "Try Enable notifications to request permission again."
                return
            }
        }
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        let accepted = await UIApplication.shared.open(url)
        if !accepted { settingsError = "Open iPhone Settings → Notifications → LifeHub." }
    }

    private var permissionText: String {
        switch reminders.authorization {
        case .authorized: "Allowed by iOS"
        case .denied: "Not allowed. Enable notifications in system settings."
        case .provisional: "Quiet notifications allowed"
        case .ephemeral: "Temporary notification permission"
        case .notDetermined: "Permission has not been requested"
        @unknown default: "Check notification permission in system settings"
        }
    }
}
