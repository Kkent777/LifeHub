import XCTest

final class FeedbackExperienceTests: XCTestCase {
    func testNextActionWeatherPlanAndProgressFlow() throws {
        guard ProcessInfo.processInfo.environment["LIFEHUB_FEEDBACK_UI"] == "1" else {
            throw XCTSkip("Opt-in tutor workflow check requires prepared demo examples")
        }
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["nextAction"].exists)
        let next = app.buttons["nextAction"]
        if next.isHittable { next.tap() }
        XCTAssertTrue(app.staticTexts["detailTitle"].waitForExistence(timeout: 5))
        app.openSettingsFromNotifications()
        app.buttons["How LifeHub works"].tap()
        XCTAssertTrue(app.navigationBars["How LifeHub works"].waitForExistence(timeout: 3))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Insights"].tap()
        XCTAssertTrue(app.navigationBars["Insights"].waitForExistence(timeout: 3))
        //C4 Check the new range control instead of the original two-way segment.
        XCTAssertTrue(app.buttons["insightsRange"].exists)
        let insightShot = XCTAttachment(screenshot: app.screenshot())
        insightShot.name = "Real-progress"
        insightShot.lifetime = .keepAlways
        add(insightShot)
        app.tabBars.buttons["Life"].tap()
        app.buttons["filter.Tasks"].tap()
        let activity = app.staticTexts["Walk to campus for a study session"].firstMatch
        for _ in 0..<12 {
            if activity.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(activity.isHittable)
        activity.tap()
        let advice = app.descendants(matching: .any)["weatherAdvice"].firstMatch
        for _ in 0..<8 {
            if advice.exists { break }
            app.swipeUp()
        }
        XCTAssertTrue(advice.waitForExistence(timeout: 5))
        app.swipeUp()
        XCTAssertTrue(advice.isHittable)
        let planShot = XCTAttachment(screenshot: app.screenshot())
        planShot.name = "Activity-weather-decision"
        planShot.lifetime = .keepAlways
        add(planShot)
        app.tabBars.buttons["Today"].tap()
        if app.navigationBars["Item details"].exists { app.navigationBars.buttons.firstMatch.tap() }
        let todayShot = XCTAttachment(screenshot: app.screenshot())
        todayShot.name = "Today-planning-flow"
        todayShot.lifetime = .keepAlways
        add(todayShot)
    }
}
