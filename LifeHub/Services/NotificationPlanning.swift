import Foundation

struct ReminderStatus: Equatable {
    enum Kind {
        case off, pending, matched, belowThreshold, unavailable, late, capacity, permission, failed, delivered,
            attempted
    }
    let kind: Kind
    let message: String

    var pending: Bool { kind == .pending }
    static let off = ReminderStatus(kind: .off, message: "Reminder is off.")
}

struct PlannedNotification: Equatable {
    let identifier: String
    let ownerID: UUID
    let title: String
    let body: String
    let date: Date
    let weatherFingerprint: String?
}

struct NotificationWeatherSnapshot {
    let id: UUID
    let condition: WeatherCondition
    let threshold: Double
    let message: String
    let activityDate: Date
    let minutesBefore: Int
    let enabled: Bool
    let location: WeatherLocation?

    init(_ rule: WeatherReminder) {
        id = rule.id
        condition = rule.condition
        threshold = rule.threshold
        message = rule.message
        activityDate = rule.activityDate
        minutesBefore = rule.reminderMinutesBefore
        enabled = rule.isEnabled
        location = rule.location
    }
}

struct NotificationItemSnapshot {
    let id: UUID
    let title: String
    let dueDate: Date
    let completed: Bool
    let offset: Int?
    let weather: NotificationWeatherSnapshot?

    init(_ item: LifeItem) {
        id = item.id
        title = item.title
        dueDate = item.dueDate
        completed = item.isCompleted
        offset = item.reminderOffsetMinutes
        weather = item.weatherReminder.map(NotificationWeatherSnapshot.init)
    }
}

struct NotificationPlan {
    var requests: [PlannedNotification] = []
    var itemStatuses: [UUID: ReminderStatus] = [:]
    var weatherStatuses: [UUID: ReminderStatus] = [:]
}

enum NotificationPlanner {
    static let prefix = "lifehub."

    static func plan(
        items: [NotificationItemSnapshot],
        forecasts: [String: WeatherForecast],
        now: Date,
        capacity: Int = 64,
        deliveredFingerprints: Set<String> = [],
        attemptedFingerprints: Set<String> = []
    ) -> NotificationPlan {
        var result = NotificationPlan()
        for item in items {
            result.itemStatuses[item.id] = .off
            if let rule = item.weather { result.weatherStatuses[rule.id] = .off }
            guard !item.completed else { continue }
            if let offset = item.offset {
                let date = item.dueDate.addingTimeInterval(-Double(max(0, offset)) * 60)
                if date > now {
                    result.requests.append(
                        PlannedNotification(
                            identifier: prefix + "item." + item.id.uuidString,
                            ownerID: item.id,
                            title: item.title,
                            body: "Your reminder is due.",
                            date: date,
                            weatherFingerprint: nil
                        )
                    )
                } else {
                    result.itemStatuses[item.id] = ReminderStatus(
                        kind: .late,
                        message: "The reminder time has passed. Choose a future reminder time."
                    )
                }
            }
            guard let rule = item.weather, rule.enabled else { continue }
            let fingerprint = weatherFingerprint(rule)
            if deliveredFingerprints.contains(fingerprint) {
                result.weatherStatuses[rule.id] = ReminderStatus(
                    kind: .delivered,
                    message: "A notification for this weather plan and location was delivered for this day."
                )
                continue
            }
            if attemptedFingerprints.contains(fingerprint) {
                result.weatherStatuses[rule.id] = ReminderStatus(
                    kind: .attempted,
                    message:
                        "Previously scheduled today; delivery cannot be confirmed. This weather plan will not send a second notification for the same location and day."
                )
                continue
            }
            let date = rule.activityDate.addingTimeInterval(-Double(max(0, rule.minutesBefore)) * 60)
            guard date > now else {
                result.weatherStatuses[rule.id] = ReminderStatus(
                    kind: .late,
                    message: "The weather reminder time has passed. Edit the activity or reminder time."
                )
                continue
            }
            let advice = WeatherPlanning.advice(
                condition: rule.condition,
                threshold: rule.threshold,
                activityDate: rule.activityDate,
                location: rule.location,
                forecast: rule.location.flatMap { forecasts[$0.id] },
                note: rule.message,
                now: now
            )
            switch advice {
            case .belowThreshold:
                result.weatherStatuses[rule.id] = ReminderStatus(
                    kind: .belowThreshold,
                    message: "The forecast is below your weather threshold; no weather notification is scheduled."
                )
            case .unavailable(let message):
                result.weatherStatuses[rule.id] = ReminderStatus(kind: .unavailable, message: message)
            case .attention(let message):
                result.requests.append(
                    PlannedNotification(
                        identifier: prefix + "weather." + rule.id.uuidString,
                        ownerID: rule.id,
                        title: item.title,
                        body: message,
                        date: date,
                        weatherFingerprint: fingerprint
                    )
                )
                result.weatherStatuses[rule.id] = ReminderStatus(
                    kind: .matched,
                    message: "The forecast meets your threshold. Scheduling the weather reminder."
                )
            }
        }
        result.requests.sort { $0.date == $1.date ? $0.identifier < $1.identifier : $0.date < $1.date }
        for request in result.requests.dropFirst(max(0, capacity)) {
            let status = ReminderStatus(
                kind: .capacity,
                message: "Notification capacity is full. Earlier reminders are scheduled first."
            )
            if request.weatherFingerprint != nil {
                result.weatherStatuses[request.ownerID] = status
            } else {
                result.itemStatuses[request.ownerID] = status
            }
        }
        result.requests = Array(result.requests.prefix(max(0, capacity)))
        return result
    }

    private static func weatherFingerprint(_ rule: NotificationWeatherSnapshot) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone =
            TimeZone(identifier: rule.location?.timeZoneIdentifier ?? "UTC") ?? TimeZone(secondsFromGMT: 0)!
        let day = calendar.dateComponents([.year, .month, .day], from: rule.activityDate)
        let key = String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
        return "\(rule.id.uuidString)|\(rule.location?.id ?? "")|\(key)"
    }
}
