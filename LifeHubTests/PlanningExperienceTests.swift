import XCTest
@testable import LifeHub

final class PlanningExperienceTests: XCTestCase {
    func testWeatherThresholdBoundaryFreshnessLocationAndActivityHour() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let activity = now.addingTimeInterval(7200)

        func forecast(age: Double = 0, rain: Double? = 60, location: WeatherLocation = .melbourne) -> WeatherForecast {
            WeatherForecast(
                fetchedAt: now.addingTimeInterval(-age),
                location: location,
                currentTemperature: 10,
                currentCode: 0,
                high: 20,
                low: 5,
                rainProbability: 0,
                hourly: [HourlyForecast(date: activity, temperature: 30, rainProbability: rain, code: 61)]
            )
        }

        func advice(_ forecast: WeatherForecast?, date: Date? = nil, condition: WeatherCondition = .rainProbability)
            -> WeatherAdvice
        {
            WeatherPlanning.advice(
                condition: condition,
                threshold: condition == .rainProbability ? 60 : 30,
                activityDate: date ?? activity,
                location: .melbourne,
                forecast: forecast,
                note: "Bring umbrella",
                now: now
            )
        }
        XCTAssertEqual(advice(forecast()), .attention("Bring umbrella"))
        XCTAssertEqual(advice(forecast(rain: 59)), .belowThreshold)
        XCTAssertEqual(advice(forecast(), condition: .highTemperature), .attention("Bring umbrella"))
        if case .unavailable = advice(forecast(age: 3601)) {} else { XCTFail("Stale forecasts must not decide") }
        if case .unavailable = advice(forecast(rain: nil)) {} else { XCTFail("Missing rain must not become zero") }
        if case .unavailable = advice(forecast(), date: activity.addingTimeInterval(3600)) {
        } else {
            XCTFail("Do not substitute another hour")
        }
        if case .unavailable = advice(forecast(), date: now.addingTimeInterval(-1)) {
        } else {
            XCTFail("Past activity must be explicit")
        }
        let other = WeatherLocation(name: "Other", country: nil, latitude: 1, longitude: 2, timeZoneIdentifier: "UTC")
        if case .unavailable = advice(forecast(location: other)) {
        } else {
            XCTFail("Do not use default-place weather for another place")
        }
    }
}
