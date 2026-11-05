import Foundation

struct WeatherDraft: Equatable {
    var locationName = WeatherLocation.melbourne.name
    var resolvedName = WeatherLocation.melbourne.name
    var latitude: Double? = WeatherLocation.melbourne.latitude
    var longitude: Double? = WeatherLocation.melbourne.longitude
    var timeZoneIdentifier: String? = WeatherLocation.melbourne.timeZoneIdentifier
    var activityDate = Date.now
    var condition: WeatherCondition = .rainProbability
    var rainThreshold = 60.0
    var heatThreshold = 30.0
    var message = ""
    var minutesBefore = 30

    var location: WeatherLocation? {
        guard locationName == resolvedName, let latitude, let longitude, let timeZoneIdentifier else { return nil }
        return WeatherLocation(
            name: locationName,
            country: nil,
            latitude: latitude,
            longitude: longitude,
            timeZoneIdentifier: timeZoneIdentifier
        )
    }

    mutating func select(_ location: WeatherLocation) {
        locationName = location.name
        resolvedName = location.name
        latitude = location.latitude
        longitude = location.longitude
        timeZoneIdentifier = location.timeZoneIdentifier
    }
}

struct LifeItemDraft: Equatable {
    static let defaultReminderMinutes = 60
    static let supportedCurrencyCodes = ["AUD", "USD", "CNY"]

    var title = ""
    var category: LifeCategory
    var dueDate = Date.now
    var priority: ItemPriority = .normal
    var notes = ""
    var amount = ""
    var currencyCode = "AUD"
    var recurrence: Recurrence = .none
    var reminderEnabled = false
    var reminderMinutes = LifeItemDraft.defaultReminderMinutes
    var expiryReminderDays = 30
    var weatherEnabled = false
    var weather = WeatherDraft()

    init(category: LifeCategory) {
        self.category = category
        if category == .routine { recurrence = .weekly }
    }

    init(item: LifeItem) {
        category = item.category
        title = item.title
        dueDate = item.dueDate
        priority = item.priority
        notes = item.notes
        currencyCode = item.currencyCode ?? "AUD"
        amount = item.amount.map { NSDecimalNumber(decimal: $0).stringValue } ?? ""
        recurrence = item.recurrence
        reminderEnabled = item.reminderOffsetMinutes != nil
        reminderMinutes = item.reminderOffsetMinutes ?? LifeItemDraft.defaultReminderMinutes
        expiryReminderDays = item.expiryReminderDays
        if let rule = item.weatherReminder {
            weatherEnabled = rule.isEnabled
            weather.locationName = rule.locationName
            weather.resolvedName = rule.locationName
            weather.latitude = rule.latitude
            weather.longitude = rule.longitude
            weather.timeZoneIdentifier = rule.timeZoneIdentifier
            weather.activityDate = rule.activityDate
            weather.condition = rule.condition
            if rule.condition == .rainProbability {
                weather.rainThreshold = rule.threshold
            } else {
                weather.heatThreshold = rule.threshold
            }
            weather.message = rule.message
            weather.minutesBefore = rule.reminderMinutesBefore
        }
    }

    var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var decimalAmount: Decimal? {
        let value = amount.trimmingCharacters(in: .whitespaces)
        guard value.range(of: #"^\d+(\.\d{1,2})?$"#, options: .regularExpression) != nil else { return nil }
        return Decimal(string: value, locale: Locale(identifier: "en_US_POSIX"))
    }

    var validationError: String? {
        if cleanTitle.isEmpty { return "Enter a title." }
        if category == .bill && decimalAmount == nil {
            return "Enter a non-negative amount with up to two decimal places (for example 49.00)."
        }
        if category == .bill && !LifeItemDraft.supportedCurrencyCodes.contains(currencyCode) {
            return "Choose a supported currency."
        }
        if category == .routine && recurrence == .none { return "Choose how often this routine repeats." }
        if category == .expiry && !(0...3650).contains(expiryReminderDays) {
            return "Advance notice must be between 0 and 3650 days."
        }
        if reminderEnabled && reminderMinutes < 0 { return "Reminder timing cannot be negative." }
        if weatherEnabled && (category == .task || category == .routine) {
            if weather.locationName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "Enter an activity location."
            }
            if !(10...100).contains(weather.rainThreshold) || !(15...45).contains(weather.heatThreshold) {
                return "Choose a valid weather threshold."
            }
            if ![15, 30, 60, 120].contains(weather.minutesBefore) { return "Choose a supported reminder time." }
        }
        return nil
    }
}
