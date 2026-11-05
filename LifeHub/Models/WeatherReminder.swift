import Foundation
import SwiftData

enum WeatherCondition: String, Codable {
    case rainProbability
    case highTemperature
}

@Model final class WeatherReminder {
    @Attribute(.unique) var id: UUID
    var name: String
    var condition: WeatherCondition
    var threshold: Double
    var message: String
    /// Activity time is independent of the item’s deadline.
    var activityDate: Date
    var reminderMinutesBefore: Int
    var lifeItem: LifeItem?
    var locationName: String
    var latitude: Double?
    var longitude: Double?
    var timeZoneIdentifier: String?
    var isEnabled: Bool
    var lastEvaluatedAt: Date?
    var lastMatchedAt: Date?
    /// Scheduling is distinct from actual notification delivery.
    var lastScheduledDayKey: String?
    var lastDeliveredDayKey: String?

    init(name: String, message: String) {
        id = UUID()
        self.name = name
        self.message = message
        condition = .rainProbability
        threshold = 60
        activityDate = .now
        reminderMinutesBefore = 30
        locationName = "Melbourne"
        latitude = -37.8136
        longitude = 144.9631
        timeZoneIdentifier = "Australia/Melbourne"
        isEnabled = true
    }
}

extension WeatherReminder {
    var location: WeatherLocation? {
        guard let latitude, let longitude, let timeZoneIdentifier else { return nil }
        return WeatherLocation(
            name: locationName,
            country: nil,
            latitude: latitude,
            longitude: longitude,
            timeZoneIdentifier: timeZoneIdentifier
        )
    }
}
