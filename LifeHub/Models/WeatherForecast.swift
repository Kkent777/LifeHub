import Foundation

struct WeatherLocation: Codable, Hashable, Identifiable, Sendable {
    var id: String { "\(latitude),\(longitude)" }
    let name: String
    let country: String?
    let latitude: Double
    let longitude: Double
    let timeZoneIdentifier: String

    static let melbourne = WeatherLocation(
        name: "Melbourne",
        country: "Australia",
        latitude: -37.814,
        longitude: 144.9633,
        timeZoneIdentifier: "Australia/Melbourne"
    )
}

struct HourlyForecast: Codable, Sendable {
    let date: Date
    let temperature: Double?
    let rainProbability: Double?
    let code: Int?
}

struct WeatherForecast: Codable, Sendable {
    let fetchedAt: Date
    let location: WeatherLocation
    let currentTemperature: Double?
    let currentCode: Int?
    let high: Double?
    let low: Double?
    let rainProbability: Double?
    let hourly: [HourlyForecast]

    /// Never substitutes a distant hour when a requested date is outside the forecast.
    func hour(at date: Date) -> HourlyForecast? {
        hourly.first { date >= $0.date && date < $0.date.addingTimeInterval(3600) }
    }
}

/// WMO weather interpretation codes returned by Open-Meteo.
enum WeatherDescription {
    static func text(for code: Int?) -> String {
        switch code {
        case 0: return "Clear sky"
        case 1: return "Mainly clear"
        case 2: return "Partly cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Fog"
        case 51, 53, 55: return "Drizzle"
        case 56, 57: return "Freezing drizzle"
        case 61, 63, 65: return "Rain"
        case 66, 67: return "Freezing rain"
        case 71, 73, 75, 77: return "Snow"
        case 80, 81, 82: return "Rain showers"
        case 85, 86: return "Snow showers"
        case 95: return "Thunderstorm"
        case 96, 99: return "Thunderstorm with hail"
        default: return "Weather unavailable"
        }
    }

    static func symbol(for code: Int?) -> String {
        switch code {
        case 0, 1: return "sun.max.fill"
        case 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51, 53, 55: return "cloud.drizzle.fill"
        case 56, 57, 66, 67: return "cloud.sleet.fill"
        case 61, 63, 65, 80, 81, 82: return "cloud.rain.fill"
        case 71, 73, 75, 77, 85, 86: return "cloud.snow.fill"
        case 95, 96, 99: return "cloud.bolt.rain.fill"
        default: return "questionmark.circle"
        }
    }
}
