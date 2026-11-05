import Foundation

enum WeatherAdvice: Equatable {
    case attention(String)
    case belowThreshold
    case unavailable(String)
}

enum WeatherPlanning {
    // Separate refresh cadence from alert freshness so older saved forecasts can still be displayed.
    static let cacheRefreshInterval: TimeInterval = 900
    static let maximumForecastAge: TimeInterval = 3600
    static let futureTimestampTolerance: TimeInterval = 300
    // Keep this elapsed-time window separate from calendar-day grouping used by the dashboard.
    static let activityHorizon: TimeInterval = 7 * 86400

    static func advice(
        condition: WeatherCondition,
        threshold: Double,
        activityDate: Date,
        location: WeatherLocation?,
        forecast: WeatherForecast?,
        note: String,
        now: Date
    ) -> WeatherAdvice {
        guard activityDate >= now else {
            return .unavailable("This activity time has passed. Edit the plan to check a future activity.")
        }
        guard let location else { return .unavailable("Choose a matching location in Edit to check this activity.") }
        guard let forecast, forecast.location.id == location.id else {
            return .unavailable("A forecast for this activity’s location is needed.")
        }
        guard now.timeIntervalSince(forecast.fetchedAt) <= WeatherPlanning.maximumForecastAge,
            forecast.fetchedAt <= now.addingTimeInterval(WeatherPlanning.futureTimestampTolerance)
        else { return .unavailable("Refresh the weather before making a decision; the saved forecast is older.") }
        guard let hour = forecast.hour(at: activityDate) else {
            return .unavailable("The activity is outside the available forecast. Check again closer to the date.")
        }
        let measurement = condition == .rainProbability ? hour.rainProbability : hour.temperature
        guard let measurement else {
            return .unavailable("The forecast is missing the measurement needed for this plan.")
        }
        guard measurement >= threshold else { return .belowThreshold }
        let preparation = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return .attention(
            preparation.isEmpty
                ? (condition == .rainProbability
                    ? "Pack an umbrella or consider an indoor alternative."
                    : "Plan for water, shade and a cooler activity time.") : preparation
        )
    }
}
