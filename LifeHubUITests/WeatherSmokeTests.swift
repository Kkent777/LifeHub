import XCTest

/// Explicit live-service smoke check; run separately from the offline regression suite.
final class WeatherSmokeTests: XCTestCase {
    func testLiveLocationSearchAndLargeTextLayout() throws {
        guard ProcessInfo.processInfo.environment["LIFEHUB_LIVE_SMOKE"] == "1" else {
            throw XCTSkip("Opt-in live weather UI check: set LIFEHUB_LIVE_SMOKE=1 on the test runner.")
        }
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Notifications"].waitForExistence(timeout: 10))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Today-large-text"
        shot.lifetime = .keepAlways
        add(shot)
        app.openSettingsFromNotifications()
        app.buttons["defaultLocation"].tap()
        let search = app.textFields["locationSearch"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Melbourne")
        let result = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Melbourne, Victoria")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 25))
        let results = XCTAttachment(screenshot: app.screenshot())
        results.name = "Live-city-results"
        results.lifetime = .keepAlways
        add(results)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 3))
    }
}
