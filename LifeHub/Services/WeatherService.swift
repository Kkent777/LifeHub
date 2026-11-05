import Foundation

struct WeatherService: Sendable {
    private let session: URLSession

    init(session: URLSession = .shared) { self.session = session }

    func searchLocations(query: String) async throws -> [WeatherLocation] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        let response: GeocodingResponse = try await fetch(
            host: "geocoding-api.open-meteo.com",
            path: "/v1/search",
            items: [
                URLQueryItem(name: "name", value: query), URLQueryItem(name: "count", value: "10"),
                URLQueryItem(name: "language", value: "en"), URLQueryItem(name: "format", value: "json")
            ]
        )
        return (response.results ?? [])
            .compactMap { place in
                // A missing timezone cannot safely schedule or display local weather.
                guard let timezone = place.timezone, TimeZone(identifier: timezone) != nil else { return nil }
                let name = [place.name, place.admin1].compactMap { $0 }
                    .reduce(into: [String]()) { names, part in if !names.contains(part) { names.append(part) } }
                    .joined(separator: ", ")
                return WeatherLocation(
                    name: name,
                    country: place.country,
                    latitude: place.latitude,
                    longitude: place.longitude,
                    timeZoneIdentifier: timezone
                )
            }
    }

    func forecast(for location: WeatherLocation) async throws -> WeatherForecast {
        let response: ForecastResponse = try await fetch(
            host: "api.open-meteo.com",
            path: "/v1/forecast",
            items: [
                URLQueryItem(name: "latitude", value: String(location.latitude)),
                URLQueryItem(name: "longitude", value: String(location.longitude)),
                URLQueryItem(name: "current", value: "temperature_2m,weather_code"),
                URLQueryItem(name: "hourly", value: "temperature_2m,precipitation_probability,weather_code"),
                URLQueryItem(
                    name: "daily",
                    value: "temperature_2m_max,temperature_2m_min,precipitation_probability_max"
                ), URLQueryItem(name: "temperature_unit", value: "celsius"),
                URLQueryItem(name: "timezone", value: "auto"), URLQueryItem(name: "timeformat", value: "unixtime"),
                URLQueryItem(name: "forecast_days", value: "7")
            ]
        )
        let hourly = response.hourly.time.enumerated()
            .map { index, timestamp in
                HourlyForecast(
                    date: Date(timeIntervalSince1970: timestamp),
                    temperature: response.hourly.temperature_2m.value(at: index),
                    rainProbability: response.hourly.precipitation_probability.value(at: index),
                    code: response.hourly.weather_code.value(at: index)
                )
            }
        return WeatherForecast(
            fetchedAt: Date(),
            location: location,
            currentTemperature: response.current?.temperature_2m,
            currentCode: response.current?.weather_code,
            high: response.daily?.temperature_2m_max.value(at: 0),
            low: response.daily?.temperature_2m_min.value(at: 0),
            rainProbability: response.daily?.precipitation_probability_max.value(at: 0),
            hourly: hourly
        )
    }

    private func fetch<Response: Decodable>(host: String, path: String, items: [URLQueryItem]) async throws -> Response
    {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        components.queryItems = items
        guard let url = components.url else { throw WeatherServiceError.invalidRequest }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: request) } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw WeatherServiceError.network(error.code)
        }
        guard let http = response as? HTTPURLResponse else { throw WeatherServiceError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw WeatherServiceError.httpStatus(http.statusCode) }
        do { return try JSONDecoder().decode(Response.self, from: data) } catch {
            throw WeatherServiceError.invalidResponse
        }
    }
}

enum WeatherServiceError: LocalizedError, Equatable {
    case invalidRequest
    case network(URLError.Code)
    case httpStatus(Int)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .invalidRequest: return "This weather request could not be created."
        case .network(.timedOut): return "The weather request timed out. Please try again."
        case .network(.notConnectedToInternet): return "You’re offline. Connect to the internet to update weather."
        case .network: return "The weather service could not be reached. Please try again."
        case .httpStatus(let code): return "The weather service returned an error (HTTP \(code)). Please try again."
        case .invalidResponse: return "The weather service returned data that could not be read. Please try again."
        }
    }
}

private struct GeocodingResponse: Decodable {
    let results: [Place]?

    struct Place: Decodable {
        let name: String
        let country: String?
        let admin1: String?
        let latitude: Double
        let longitude: Double
        let timezone: String?
    }
}

private struct ForecastResponse: Decodable {
    let current: Current?
    let daily: Daily?
    let hourly: Hourly

    struct Current: Decodable {
        let temperature_2m: Double?
        let weather_code: Int?
    }

    struct Daily: Decodable {
        let temperature_2m_max: [Double?]?
        let temperature_2m_min: [Double?]?
        let precipitation_probability_max: [Double?]?
    }

    struct Hourly: Decodable {
        let time: [Double]
        let temperature_2m: [Double?]?
        let precipitation_probability: [Double?]?
        let weather_code: [Int?]?
    }
}

private extension Optional {
    func value<Element>(at index: Int) -> Element? where Wrapped == [Element?] {
        guard let values = self, values.indices.contains(index) else { return nil }
        return values[index]
    }
}
