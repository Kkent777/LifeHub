import XCTest
import UserNotifications
@testable import LifeHub

@MainActor final class NotificationTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func item(_ minutes: Int = 60) -> LifeItem {
        let item = LifeItem(title: "Pay bill", category: .bill, dueDate: now.addingTimeInterval(Double(minutes * 60)))
        item.reminderOffsetMinutes = 10
        return item
    }

    func defaults() -> UserDefaults {
        let value = UserDefaults(suiteName: UUID().uuidString)!
        return value
    }

    func testPlannerSkipsPastCompletedAndDisabledAndSortsCapacity() {
        let first = item(30)
        let second = item(60)
        let past = item(5)
        let done = item()
        done.isCompleted = true
        let plan = NotificationPlanner.plan(
            items: [
                NotificationItemSnapshot(second), NotificationItemSnapshot(past), NotificationItemSnapshot(done),
                NotificationItemSnapshot(first)
            ],
            forecasts: [:],
            now: now,
            capacity: 1
        )
        XCTAssertEqual(plan.requests.map(\.ownerID), [first.id])
        XCTAssertEqual(plan.itemStatuses[past.id]?.kind, .late)
        XCTAssertEqual(plan.itemStatuses[second.id]?.kind, .capacity)
    }

    func testWeatherRequiresFreshMatchingHourAndThreshold() {
        let item = item(120)
        let rule = WeatherReminder(name: "Walk", message: "Umbrella")
        rule.activityDate = now.addingTimeInterval(3600)
        rule.latitude = WeatherLocation.melbourne.latitude
        rule.longitude = WeatherLocation.melbourne.longitude
        item.weatherReminder = rule
        let forecast = WeatherForecast(
            fetchedAt: now,
            location: .melbourne,
            currentTemperature: nil,
            currentCode: nil,
            high: nil,
            low: nil,
            rainProbability: nil,
            hourly: [HourlyForecast(date: rule.activityDate, temperature: 20, rainProbability: 60, code: nil)]
        )
        let plan = NotificationPlanner.plan(
            items: [NotificationItemSnapshot(item)],
            forecasts: [WeatherLocation.melbourne.id: forecast],
            now: now
        )
        XCTAssertEqual(plan.requests.filter { $0.weatherFingerprint != nil }.count, 1)
        let stale = WeatherForecast(
            fetchedAt: now.addingTimeInterval(-3601),
            location: forecast.location,
            currentTemperature: nil,
            currentCode: nil,
            high: nil,
            low: nil,
            rainProbability: nil,
            hourly: forecast.hourly
        )
        XCTAssertEqual(
            NotificationPlanner.plan(
                items: [NotificationItemSnapshot(item)],
                forecasts: [forecast.location.id: stale],
                now: now
            )
            .weatherStatuses[rule.id]?
            .kind,
            .unavailable
        )
    }

    func testReconcileDedupesEditsCancelsAndPreservesUnmanaged() async {
        let backend = MockNotificationBackend()
        let center = ReminderCenter(backend: backend, defaults: defaults(), now: { self.now })
        let value = item()
        backend.pending = [
            PlannedNotification(
                identifier: "other",
                ownerID: UUID(),
                title: "Other",
                body: "Other",
                date: now.addingTimeInterval(900),
                weatherFingerprint: nil
            )
        ]
        await center.reconcile(items: [value], forecasts: [:])
        XCTAssertEqual(backend.addCount, 1)
        await center.reconcile(items: [value], forecasts: [:])
        XCTAssertEqual(backend.addCount, 1)
        value.title = "New title"
        await center.reconcile(items: [value], forecasts: [:])
        XCTAssertEqual(backend.addCount, 2)
        value.isCompleted = true
        await center.reconcile(items: [value], forecasts: [:])
        XCTAssertEqual(backend.pending.map(\.identifier), ["other"])
    }

    func testDeniedRemovesManagedAndFailuresNeverClaimPending() async {
        let backend = MockNotificationBackend()
        let center = ReminderCenter(backend: backend, defaults: defaults(), now: { self.now })
        let value = item()
        backend.failAdds = true
        await center.reconcile(items: [value], forecasts: [:])
        XCTAssertEqual(center.status(for: value).kind, .failed)
        backend.failAdds = false
        await center.reconcile(items: [value], forecasts: [:])
        XCTAssertTrue(center.status(for: value).pending)
        backend.authorization = .denied
        await center.reconcile(items: [value], forecasts: [:])
        XCTAssertTrue(backend.pending.isEmpty)
        XCTAssertEqual(center.status(for: value).kind, .permission)
    }

    func testWeatherBelowThresholdCancelsAndMasterSwitchCancelsAll() async {
        let backend = MockNotificationBackend()
        let value = item(120)
        let rule = WeatherReminder(name: "Walk", message: "Umbrella")
        rule.activityDate = now.addingTimeInterval(3600)
        rule.latitude = WeatherLocation.melbourne.latitude
        rule.longitude = WeatherLocation.melbourne.longitude
        value.weatherReminder = rule

        func forecast(_ rain: Double) -> WeatherForecast {
            WeatherForecast(
                fetchedAt: now,
                location: .melbourne,
                currentTemperature: nil,
                currentCode: nil,
                high: nil,
                low: nil,
                rainProbability: nil,
                hourly: [HourlyForecast(date: rule.activityDate, temperature: nil, rainProbability: rain, code: nil)]
            )
        }
        let center = ReminderCenter(backend: backend, defaults: defaults(), now: { self.now })
        await center.reconcile(items: [value], forecasts: [WeatherLocation.melbourne.id: forecast(60)])
        XCTAssertEqual(backend.pending.count, 2)
        await center.reconcile(items: [value], forecasts: [WeatherLocation.melbourne.id: forecast(59)])
        XCTAssertEqual(backend.pending.count, 1)
        XCTAssertEqual(center.status(for: rule).kind, .belowThreshold)
        center.isEnabled = false
        await center.reconcile(items: [value], forecasts: [:])
        XCTAssertTrue(backend.pending.isEmpty)
    }

    func testCapacityAccountsForUnmanagedRequests() async {
        let backend = MockNotificationBackend()
        backend.pending = (0..<64)
            .map {
                PlannedNotification(
                    identifier: "other.\($0)",
                    ownerID: UUID(),
                    title: "Other",
                    body: "",
                    date: now.addingTimeInterval(100),
                    weatherFingerprint: nil
                )
            }
        let value = item()
        let center = ReminderCenter(backend: backend, defaults: defaults(), now: { self.now })
        await center.reconcile(items: [value], forecasts: [:])
        XCTAssertEqual(backend.pending.count, 64)
        XCTAssertEqual(center.status(for: value).kind, .capacity)
    }

    func testQueuedReconciliationUsesLatestEditAfterSuspendedInventoryRead() async {
        let backend = MockNotificationBackend()
        let value = item()
        backend.pauseNextInventory = true
        let paused = expectation(description: "Inventory suspended")
        backend.onInventoryPause = { paused.fulfill() }
        let center = ReminderCenter(backend: backend, defaults: defaults(), now: { self.now })
        let first = Task { await center.reconcile(items: [value], forecasts: [:]) }
        await fulfillment(of: [paused], timeout: 2)
        XCTAssertNotNil(backend.inventoryContinuation)
        value.title = "Edited while reading"
        value.dueDate = now.addingTimeInterval(7200)
        let second = Task { await center.reconcile(items: [value], forecasts: [:]) }
        await Task.yield()
        backend.inventoryContinuation?.resume()
        backend.inventoryContinuation = nil
        await first.value
        await second.value
        XCTAssertEqual(backend.pending.count, 1)
        XCTAssertEqual(backend.pending.first?.title, "Edited while reading")
        XCTAssertEqual(backend.pending.first?.date, now.addingTimeInterval(6600))
    }

    func testWeatherLocationMismatchThresholdEditAndMissingHourDoNotSchedule() {
        let value = item(120)
        let rule = WeatherReminder(name: "Walk", message: "Umbrella")
        value.reminderOffsetMinutes = nil
        rule.activityDate = now.addingTimeInterval(3600)
        rule.latitude = WeatherLocation.melbourne.latitude
        rule.longitude = WeatherLocation.melbourne.longitude
        value.weatherReminder = rule
        let other = WeatherLocation(name: "Other", country: nil, latitude: 1, longitude: 2, timeZoneIdentifier: "UTC")

        func forecast(_ location: WeatherLocation, date: Date) -> WeatherForecast {
            WeatherForecast(
                fetchedAt: now,
                location: location,
                currentTemperature: nil,
                currentCode: nil,
                high: nil,
                low: nil,
                rainProbability: nil,
                hourly: [HourlyForecast(date: date, temperature: nil, rainProbability: 60, code: nil)]
            )
        }

        func plan(_ forecast: WeatherForecast) -> NotificationPlan {
            NotificationPlanner.plan(
                items: [NotificationItemSnapshot(value)],
                forecasts: [WeatherLocation.melbourne.id: forecast],
                now: now
            )
        }
        XCTAssertTrue(plan(forecast(other, date: rule.activityDate)).requests.isEmpty)
        XCTAssertTrue(plan(forecast(.melbourne, date: rule.activityDate.addingTimeInterval(3600))).requests.isEmpty)
        rule.threshold = 61
        XCTAssertEqual(
            plan(forecast(.melbourne, date: rule.activityDate)).weatherStatuses[rule.id]?.kind,
            .belowThreshold
        )
        rule.threshold = 60
        XCTAssertEqual(plan(forecast(.melbourne, date: rule.activityDate)).requests.count, 1)
    }

    func testDeliveredWeatherSameLocalDayEditsStayDedupedButNextDayCanSchedule() {
        let value = item(120)
        let rule = WeatherReminder(name: "Walk", message: "Umbrella")
        value.reminderOffsetMinutes = nil
        rule.activityDate = now.addingTimeInterval(3600)
        rule.latitude = WeatherLocation.melbourne.latitude
        rule.longitude = WeatherLocation.melbourne.longitude
        value.weatherReminder = rule

        func plan(_ delivered: Set<String> = []) -> NotificationPlan {
            let forecast = WeatherForecast(
                fetchedAt: now,
                location: .melbourne,
                currentTemperature: nil,
                currentCode: nil,
                high: nil,
                low: nil,
                rainProbability: nil,
                hourly: [HourlyForecast(date: rule.activityDate, temperature: nil, rainProbability: 90, code: nil)]
            )
            return NotificationPlanner.plan(
                items: [NotificationItemSnapshot(value)],
                forecasts: [forecast.location.id: forecast],
                now: now,
                deliveredFingerprints: delivered
            )
        }
        let delivered = Set([plan().requests.first!.weatherFingerprint!])
        rule.threshold = 70
        rule.activityDate = rule.activityDate.addingTimeInterval(60)
        XCTAssertTrue(plan(delivered).requests.isEmpty)
        XCTAssertEqual(plan(delivered).weatherStatuses[rule.id]?.kind, .delivered)
        rule.activityDate = rule.activityDate.addingTimeInterval(86400)
        XCTAssertEqual(plan(delivered).requests.count, 1)
    }

    func testOrdinaryDeliveredReminderStatusAndFutureEdit() async {
        let backend = MockNotificationBackend()
        let value = item()
        var current = now
        let center = ReminderCenter(backend: backend, defaults: defaults(), now: { current })
        await center.reconcile(items: [value], forecasts: [:])
        backend.delivered = backend.pending
        backend.pending = []
        current = now.addingTimeInterval(3100)
        await center.reconcile(items: [value], forecasts: [:])
        XCTAssertEqual(center.status(for: value).kind, .delivered)
        value.dueDate = current.addingTimeInterval(3600)
        await center.reconcile(items: [value], forecasts: [:])
        XCTAssertEqual(center.status(for: value).kind, .pending)
        XCTAssertEqual(backend.pending.count, 1)
    }

    func testPreviouslyScheduledWeatherWithClearedDeliveryDoesNotResendAfterLaterSameDayEdit() async {
        let backend = MockNotificationBackend()
        let storage = defaults()
        let value = item(120)
        value.reminderOffsetMinutes = nil
        let rule = WeatherReminder(name: "Walk", message: "Umbrella")
        rule.activityDate = now.addingTimeInterval(3600)
        rule.latitude = WeatherLocation.melbourne.latitude
        rule.longitude = WeatherLocation.melbourne.longitude
        value.weatherReminder = rule
        var current = now

        func forecasts() -> [String: WeatherForecast] {
            let forecast = WeatherForecast(
                fetchedAt: current,
                location: .melbourne,
                currentTemperature: nil,
                currentCode: nil,
                high: nil,
                low: nil,
                rainProbability: nil,
                hourly: [HourlyForecast(date: rule.activityDate, temperature: nil, rainProbability: 90, code: nil)]
            )
            return [forecast.location.id: forecast]
        }
        let center = ReminderCenter(backend: backend, defaults: storage, now: { current })
        await center.reconcile(items: [value], forecasts: forecasts())
        XCTAssertEqual(backend.pending.count, 1)
        backend.pending = []
        current = now.addingTimeInterval(1900)
        rule.activityDate = now.addingTimeInterval(7200)
        let restarted = ReminderCenter(backend: backend, defaults: storage, now: { current })
        await restarted.reconcile(items: [value], forecasts: forecasts())
        XCTAssertTrue(backend.pending.isEmpty)
        XCTAssertFalse(restarted.status(for: rule).pending)
        XCTAssertNotEqual(restarted.status(for: rule).kind, .delivered)
        XCTAssertEqual(restarted.status(for: rule).kind, .attempted)
    }

    func testWeatherCancellationBeforeScheduledTimeAllowsSameDayFutureEdit() async {
        let backend = MockNotificationBackend()
        let value = item(120)
        value.reminderOffsetMinutes = nil
        let rule = WeatherReminder(name: "Walk", message: "Umbrella")
        rule.activityDate = now.addingTimeInterval(3600)
        rule.latitude = WeatherLocation.melbourne.latitude
        rule.longitude = WeatherLocation.melbourne.longitude
        value.weatherReminder = rule
        let center = ReminderCenter(backend: backend, defaults: defaults(), now: { self.now })

        func forecasts() -> [String: WeatherForecast] {
            let forecast = WeatherForecast(
                fetchedAt: now,
                location: .melbourne,
                currentTemperature: nil,
                currentCode: nil,
                high: nil,
                low: nil,
                rainProbability: nil,
                hourly: [HourlyForecast(date: rule.activityDate, temperature: nil, rainProbability: 90, code: nil)]
            )
            return [forecast.location.id: forecast]
        }
        await center.reconcile(items: [value], forecasts: forecasts())
        rule.isEnabled = false
        await center.reconcile(items: [value], forecasts: forecasts())
        XCTAssertTrue(backend.pending.isEmpty)
        rule.isEnabled = true
        rule.activityDate = rule.activityDate.addingTimeInterval(600)
        await center.reconcile(items: [value], forecasts: forecasts())
        XCTAssertEqual(backend.pending.count, 1)
        XCTAssertTrue(center.status(for: rule).pending)
    }

    func testDeliveredWeatherFingerprintSurvivesRestart() async {
        let backend = MockNotificationBackend()
        let storage = defaults()
        let value = item(120)
        let rule = WeatherReminder(name: "Walk", message: "Umbrella")
        rule.activityDate = now.addingTimeInterval(3600)
        rule.latitude = WeatherLocation.melbourne.latitude
        rule.longitude = WeatherLocation.melbourne.longitude
        value.weatherReminder = rule
        let forecast = WeatherForecast(
            fetchedAt: now,
            location: .melbourne,
            currentTemperature: nil,
            currentCode: nil,
            high: nil,
            low: nil,
            rainProbability: nil,
            hourly: [HourlyForecast(date: rule.activityDate, temperature: nil, rainProbability: 80, code: nil)]
        )
        let center = ReminderCenter(backend: backend, defaults: storage, now: { self.now })
        await center.reconcile(items: [value], forecasts: [forecast.location.id: forecast])
        let delivered = backend.pending.first { $0.weatherFingerprint != nil }!
        backend.delivered = [delivered]
        backend.pending.removeAll { $0.identifier == delivered.identifier }
        await center.reconcile(items: [value], forecasts: [forecast.location.id: forecast])
        backend.delivered = []
        let restarted = ReminderCenter(backend: backend, defaults: storage, now: { self.now })
        await restarted.reconcile(items: [value], forecasts: [forecast.location.id: forecast])
        XCTAssertEqual(restarted.status(for: rule).kind, .delivered)
        XCTAssertFalse(backend.pending.contains { $0.weatherFingerprint != nil })
    }
}

@MainActor final class MockNotificationBackend: NotificationBackend {
    var authorization: UNAuthorizationStatus = .authorized
    var pending: [PlannedNotification] = []
    var delivered: [PlannedNotification] = []
    var addCount = 0
    var failAdds = false
    var pauseNextInventory = false
    var inventoryContinuation: CheckedContinuation<Void, Never>?
    var onInventoryPause: (() -> Void)?

    func authorizationStatus() async -> UNAuthorizationStatus { authorization }

    func requestAuthorization() async throws -> Bool { authorization == .authorized }

    func pendingRequests() async -> [PlannedNotification] {
        if pauseNextInventory {
            pauseNextInventory = false
            await withCheckedContinuation {
                inventoryContinuation = $0
                onInventoryPause?()
            }
        }
        return pending
    }

    func deliveredRequests() async -> [PlannedNotification] { delivered }

    func removePending(identifiers: [String]) { pending.removeAll { identifiers.contains($0.identifier) } }

    func add(_ request: PlannedNotification) async throws {
        if failAdds { throw NSError(domain: "notification", code: 1) }
        addCount += 1
        pending.removeAll { $0.identifier == request.identifier }
        pending.append(request)
    }
}
