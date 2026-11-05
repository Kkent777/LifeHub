import XCTest
@testable import LifeHub

final class WeatherServiceTests: XCTestCase {
    private var session: URLSession!
    private var stubID: String!

    override func tearDown() {
        session?.invalidateAndCancel()
        if let stubID { WeatherURLProtocol.remove(stubID) }
        super.tearDown()
    }

    private func service(_ handler: @escaping (URLRequest) throws -> (Int, String)) -> WeatherService {
        stubID = UUID().uuidString
        WeatherURLProtocol.register(stubID, handler: handler)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [WeatherURLProtocol.self]
        configuration.httpAdditionalHeaders = ["X-Weather-Test": stubID!]
        session = URLSession(configuration: configuration)
        return WeatherService(session: session)
    }

    func testForecastRequestAndNullableUnequalArrays() async throws {
        let service = service { request in
            let url = try XCTUnwrap(request.url)
            XCTAssertEqual(url.host, "api.open-meteo.com")
            let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
            let query = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
            XCTAssertEqual(query["latitude"], "-37.814")
            XCTAssertEqual(query["longitude"], "144.9633")
            XCTAssertEqual(query["forecast_days"], "7")
            XCTAssertEqual(query["timeformat"], "unixtime")
            XCTAssertEqual(query["timezone"], "auto")
            XCTAssertEqual(query["hourly"], "temperature_2m,precipitation_probability,weather_code")
            XCTAssertNil(query["name"])
            XCTAssertNil(request.httpBody)
            XCTAssertEqual(request.timeoutInterval, 20)
            return (
                200,
                #"{"current":{"temperature_2m":null,"weather_code":3},"daily":{"temperature_2m_max":[22.4],"temperature_2m_min":[null],"precipitation_probability_max":[75]},"hourly":{"time":[1720000000,1720003600,1720007200],"temperature_2m":[20,null],"precipitation_probability":[null,40],"weather_code":[3,61,null]}}"#
            )
        }
        let forecast = try await service.forecast(for: .melbourne)
        XCTAssertNil(forecast.currentTemperature)
        XCTAssertEqual(forecast.currentCode, 3)
        XCTAssertEqual(forecast.high, 22.4)
        XCTAssertNil(forecast.low)
        XCTAssertEqual(forecast.rainProbability, 75)
        XCTAssertEqual(forecast.hourly.count, 3)
        XCTAssertEqual(forecast.hourly[0].temperature, 20)
        XCTAssertNil(forecast.hourly[0].rainProbability)
        XCTAssertNil(forecast.hourly[1].temperature)
        XCTAssertNil(forecast.hourly[2].temperature)
        XCTAssertNil(forecast.hourly[2].rainProbability)
        XCTAssertEqual(forecast.hourly[0].date.timeIntervalSince1970, 1720000000)
    }

    func testMissingMeasurementsRemainUnavailable() async throws {
        let service = service { _ in (200, #"{"hourly":{"time":[1720000000]}}"#) }
        let forecast = try await service.forecast(for: .melbourne)
        XCTAssertNil(forecast.currentCode)
        XCTAssertNil(forecast.high)
        XCTAssertNil(forecast.hourly[0].temperature)
        XCTAssertNil(forecast.hourly[0].code)
        XCTAssertNil(forecast.hourly[0].rainProbability)
    }

    func testHourLookupRejectsOutsideHorizonAndGaps() {
        let start = Date(timeIntervalSince1970: 1720000000)
        let forecast = WeatherForecast(
            fetchedAt: start,
            location: .melbourne,
            currentTemperature: nil,
            currentCode: nil,
            high: nil,
            low: nil,
            rainProbability: nil,
            hourly: [
                HourlyForecast(date: start, temperature: 12, rainProbability: 50, code: 61),
                HourlyForecast(date: start.addingTimeInterval(7200), temperature: 14, rainProbability: 20, code: 3)
            ]
        )
        XCTAssertEqual(forecast.hour(at: start)?.temperature, 12)
        XCTAssertEqual(forecast.hour(at: start.addingTimeInterval(3599))?.temperature, 12)
        XCTAssertNil(forecast.hour(at: start.addingTimeInterval(-1)))
        XCTAssertNil(forecast.hour(at: start.addingTimeInterval(3600)))
        XCTAssertNil(forecast.hour(at: start.addingTimeInterval(10800)))
        XCTAssertNil(forecast.hour(at: start.addingTimeInterval(30 * 86400)))
    }

    func testCitySearchEscapesTextAndDisambiguatesRegions() async throws {
        let service = service { request in
            let url = try XCTUnwrap(request.url)
            XCTAssertEqual(url.host, "geocoding-api.open-meteo.com")
            let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
            XCTAssertEqual(items.first(where: { $0.name == "name" })?.value, "Springfield & region")
            XCTAssertFalse(items.contains(where: { $0.name == "latitude" || $0.name == "longitude" }))
            return (
                200,
                #"{"results":[{"name":"Springfield","admin1":"Illinois","country":"United States","latitude":39.8,"longitude":-89.6,"timezone":"America/Chicago"},{"name":"Springfield","admin1":"Massachusetts","country":"United States","latitude":42.1,"longitude":-72.5,"timezone":"America/New_York"}]}"#
            )
        }
        let locations = try await service.searchLocations(query: "  Springfield & region\n")
        XCTAssertEqual(locations.map(\.name), ["Springfield, Illinois", "Springfield, Massachusetts"])
        XCTAssertNotEqual(locations[0].id, locations[1].id)
        XCTAssertEqual(locations[1].timeZoneIdentifier, "America/New_York")
    }

    func testEmptySearchDoesNotSendRequest() async throws {
        let service = service { _ in
            XCTFail("Empty city text must not be sent")
            return (500, "")
        }
        let result = try await service.searchLocations(query: " \n")
        XCTAssertTrue(result.isEmpty)
    }

    func testGeocoderNoMatches() async throws {
        let service = service { _ in (200, #"{"generationtime_ms":0.2}"#) }
        let result = try await service.searchLocations(query: "nomatchingcity")
        XCTAssertTrue(result.isEmpty)
    }

    func testHTTPErrorPreservesStatus() async {
        let service = service { _ in (429, "rate limited") }
        do {
            _ = try await service.forecast(for: .melbourne)
            XCTFail("Expected HTTP failure")
        } catch { XCTAssertEqual(error as? WeatherServiceError, .httpStatus(429)) }
    }

    func testNonJSONIsNotReportedAsSuccess() async {
        let service = service { _ in (200, "<html>unavailable</html>") }
        do {
            _ = try await service.forecast(for: .melbourne)
            XCTFail("Expected decode failure")
        } catch { XCTAssertEqual(error as? WeatherServiceError, .invalidResponse) }
    }

    func testTimeoutPreservesCause() async {
        let service = service { _ in throw URLError(.timedOut) }
        do {
            _ = try await service.forecast(for: .melbourne)
            XCTFail("Expected timeout")
        } catch { XCTAssertEqual(error as? WeatherServiceError, .network(.timedOut)) }
    }
}

private final class WeatherURLProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var handlers: [String: (URLRequest) throws -> (Int, String)] = [:]

    static func register(_ id: String, handler: @escaping (URLRequest) throws -> (Int, String)) {
        lock.lock()
        defer { lock.unlock() }
        handlers[id] = handler
    }

    static func remove(_ id: String) {
        lock.lock()
        defer { lock.unlock() }
        handlers.removeValue(forKey: id)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        let handler = Self.handlers[request.value(forHTTPHeaderField: "X-Weather-Test") ?? ""]
        Self.lock.unlock()
        do {
            guard let handler else { throw URLError(.badServerResponse) }
            let (status, body) = try handler(request)
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }

    override func stopLoading() {}
}

final class WeatherCenterTests: XCTestCase {
    @MainActor func testOfflineCacheSurvivesRestartAndLocationPersists() async throws {
        let name = "LifeHubWeatherTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let old = WeatherForecast(
            fetchedAt: .now.addingTimeInterval(-7200),
            location: .melbourne,
            currentTemperature: 18,
            currentCode: 0,
            high: 20,
            low: 10,
            rainProbability: 0,
            hourly: []
        )
        defaults.set(try JSONEncoder().encode([WeatherLocation.melbourne.id: old]), forKey: "weatherCache")
        let id = UUID().uuidString
        WeatherURLProtocol.register(id) { _ in throw URLError(.notConnectedToInternet) }
        defer { WeatherURLProtocol.remove(id) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [WeatherURLProtocol.self]
        config.httpAdditionalHeaders = ["X-Weather-Test": id]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let center = WeatherCenter(service: WeatherService(session: session), defaults: defaults)
        await center.refresh(.melbourne)
        XCTAssertEqual(center.forecasts[WeatherLocation.melbourne.id]?.fetchedAt, old.fetchedAt)
        XCTAssertNotNil(center.errors[WeatherLocation.melbourne.id])
        XCTAssertTrue(center.loading.isEmpty)
        let paris = WeatherLocation(
            name: "Paris",
            country: "France",
            latitude: 48.85,
            longitude: 2.35,
            timeZoneIdentifier: "Europe/Paris"
        )
        center.select(paris)
        let reopened = WeatherCenter(defaults: defaults)
        XCTAssertEqual(reopened.location, paris)
        XCTAssertEqual(reopened.forecasts[WeatherLocation.melbourne.id]?.currentTemperature, 18)
    }

    @MainActor func testConcurrentRefreshSharesRequestAndFreshCacheSkipsNetwork() async throws {
        let name = "LifeHubWeatherTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let id = UUID().uuidString
        let requests = expectation(description: "one request")
        requests.assertForOverFulfill = true
        WeatherURLProtocol.register(id) { _ in
            requests.fulfill()
            return (200, #"{"current":{"temperature_2m":18,"weather_code":0},"hourly":{"time":[]}}"#)
        }
        defer { WeatherURLProtocol.remove(id) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [WeatherURLProtocol.self]
        config.httpAdditionalHeaders = ["X-Weather-Test": id]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let center = WeatherCenter(service: WeatherService(session: session), defaults: defaults)
        async let first: Void = center.refresh(.melbourne)
        async let second: Void = center.refresh(.melbourne)
        _ = await (first, second)
        await center.refresh(.melbourne)
        await fulfillment(of: [requests], timeout: 2)
        XCTAssertEqual(center.forecasts[WeatherLocation.melbourne.id]?.currentTemperature, 18)
        XCTAssertTrue(center.loading.isEmpty)
    }
}
