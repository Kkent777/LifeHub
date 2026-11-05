import Foundation
import Combine
import UserNotifications

@MainActor final class ReminderCenter: ObservableObject {
    @Published private(set) var authorization: UNAuthorizationStatus = .notDetermined
    @Published var isEnabled: Bool { didSet { defaults.set(isEnabled, forKey: PreferenceKeys.notificationsEnabled) } }
    @Published private(set) var itemStatuses: [UUID: ReminderStatus] = [:]
    @Published private(set) var weatherStatuses: [UUID: ReminderStatus] = [:]
    @Published private(set) var lastError: String?
    private let backend: NotificationBackend
    private let defaults: UserDefaults
    private let now: () -> Date
    private var tail: Task<Void, Never>?
    private var delivered: Set<String>
    private var weatherAttempts: [String: Date]

    init(backend: NotificationBackend? = nil, defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init)
    {
        self.backend = backend ?? SystemNotificationBackend()
        self.defaults = defaults
        self.now = now
        isEnabled = defaults.object(forKey: PreferenceKeys.notificationsEnabled) as? Bool ?? true
        delivered = Set(defaults.stringArray(forKey: PreferenceKeys.deliveredWeather) ?? [])
        weatherAttempts =
            defaults.data(forKey: PreferenceKeys.weatherAttempts)
            .flatMap { try? JSONDecoder().decode([String: Date].self, from: $0) } ?? [:]
    }

    func status(for item: LifeItem) -> ReminderStatus { itemStatuses[item.id] ?? .off }

    func status(for rule: WeatherReminder) -> ReminderStatus { weatherStatuses[rule.id] ?? .off }

    func refreshAuthorization() async { authorization = await backend.authorizationStatus() }

    /// Call only from an explicit user action. Reconciliation never requests permission.
    @discardableResult func requestAuthorization() async -> Bool {
        do {
            let granted = try await backend.requestAuthorization()
            await refreshAuthorization()
            lastError = nil
            return granted
        } catch {
            lastError = error.localizedDescription
            await refreshAuthorization()
            return false
        }
    }

    func reconcile(items: [LifeItem], forecasts: [String: WeatherForecast]) async {
        let snapshots = items.map(NotificationItemSnapshot.init)
        let previous = tail
        let task = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            await self.perform(items: snapshots, forecasts: forecasts)
        }
        tail = task
        await task.value
    }

    private func perform(items: [NotificationItemSnapshot], forecasts: [String: WeatherForecast]) async {
        await refreshAuthorization()
        let pending = await backend.pendingRequests()
        let deliveredRequests = await backend.deliveredRequests()
        for request in deliveredRequests where request.identifier.hasPrefix(NotificationPlanner.prefix) {
            if let fingerprint = request.weatherFingerprint { delivered.insert(fingerprint) }
        }
        // Old days cannot be scheduled again by the planner; retain a bounded year of delivery evidence.
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        let cutoff = formatter.string(from: now().addingTimeInterval(-366 * 86400))

        func retainedKeys(_ keys: [String]) -> Set<String> {
            Set(
                keys.filter { fingerprint in
                    guard let day = fingerprint.split(separator: "|").last, day.count == 10 else { return false }
                    return String(day) >= cutoff
                }
                .sorted { left, right in
                    let leftDay = left.split(separator: "|").last ?? ""
                    let rightDay = right.split(separator: "|").last ?? ""
                    return leftDay == rightDay ? left < right : leftDay > rightDay
                }
                .prefix(4096)
            )
        }
        delivered = retainedKeys(Array(delivered))
        let attemptKeys = retainedKeys(Array(weatherAttempts.keys))
        weatherAttempts = weatherAttempts.filter { attemptKeys.contains($0.key) }
        defaults.set(Array(delivered).sorted(), forKey: PreferenceKeys.deliveredWeather)
        let unmanagedCount = pending.filter { !$0.identifier.hasPrefix(NotificationPlanner.prefix) }.count
        var plan = NotificationPlanner.plan(
            items: items,
            forecasts: forecasts,
            now: now(),
            capacity: max(0, 64 - unmanagedCount),
            deliveredFingerprints: delivered,
            attemptedFingerprints: Set(weatherAttempts.filter { $0.value <= now() }.keys)
        )
        for item in items where !item.completed {
            guard let offset = item.offset else { continue }
            let identifier = NotificationPlanner.prefix + "item." + item.id.uuidString
            let date = item.dueDate.addingTimeInterval(-Double(max(0, offset)) * 60)
            if deliveredRequests.contains(where: {
                $0.identifier == identifier && $0.ownerID == item.id && $0.date == date && $0.title == item.title
                    && $0.weatherFingerprint == nil
            }) {
                plan.itemStatuses[item.id] = ReminderStatus(kind: .delivered, message: "This reminder was delivered.")
                plan.requests.removeAll { $0.identifier == identifier }
            }
        }
        let allowed = authorization == .authorized || authorization == .provisional || authorization == .ephemeral
        if !isEnabled || !allowed {
            let status =
                isEnabled
                ? ReminderStatus(
                    kind: .permission,
                    message: authorization == .notDetermined
                        ? "Allow notifications in Settings to schedule reminders."
                        : "Notifications are unavailable. Check system notification permissions."
                ) : ReminderStatus.off
            for item in items where !item.completed {
                if item.offset != nil { plan.itemStatuses[item.id] = status }
                if let rule = item.weather, rule.enabled { plan.weatherStatuses[rule.id] = status }
            }
            plan.requests = []
        }
        let desired = Dictionary(uniqueKeysWithValues: plan.requests.map { ($0.identifier, $0) })
        let managed = pending.filter { $0.identifier.hasPrefix(NotificationPlanner.prefix) }
        // A canceled future request must not count as an attempt once its old time passes.
        // Past successful scheduling evidence is retained even when an alert was dismissed.
        weatherAttempts = weatherAttempts.filter { fingerprint, date in
            date <= now()
                || managed.contains { request in
                    request.weatherFingerprint == fingerprint && request.date == date
                        && desired[request.identifier] == request
                }
        }
        let remove = managed.filter { desired[$0.identifier] != $0 }.map(\.identifier)
        backend.removePending(identifiers: remove)
        lastError = nil
        for request in plan.requests {
            // Time may have advanced while reading the system inventory.
            guard request.date > now() else {
                set(
                    ReminderStatus(kind: .late, message: "The reminder time passed before scheduling."),
                    for: request,
                    plan: &plan
                )
                continue
            }
            do {
                if !managed.contains(request) { try await backend.add(request) }
                set(
                    ReminderStatus(
                        kind: .pending,
                        message: request.weatherFingerprint == nil
                            ? "A local reminder is scheduled."
                            : "The forecast meets your threshold. A local weather reminder is scheduled."
                    ),
                    for: request,
                    plan: &plan
                )
                if let fingerprint = request.weatherFingerprint { weatherAttempts[fingerprint] = request.date }
            } catch {
                lastError = error.localizedDescription
                set(
                    ReminderStatus(
                        kind: .failed,
                        message: "The reminder could not be scheduled. \(error.localizedDescription)"
                    ),
                    for: request,
                    plan: &plan
                )
            }
        }
        let finalAttemptKeys = retainedKeys(Array(weatherAttempts.keys))
        weatherAttempts = weatherAttempts.filter { finalAttemptKeys.contains($0.key) }
        defaults.set(try? JSONEncoder().encode(weatherAttempts), forKey: PreferenceKeys.weatherAttempts)
        itemStatuses = plan.itemStatuses
        weatherStatuses = plan.weatherStatuses
    }

    private func set(_ status: ReminderStatus, for request: PlannedNotification, plan: inout NotificationPlan) {
        if request.weatherFingerprint != nil {
            plan.weatherStatuses[request.ownerID] = status
        } else {
            plan.itemStatuses[request.ownerID] = status
        }
    }
}
