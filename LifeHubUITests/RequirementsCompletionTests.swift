import XCTest

final class RequirementsCompletionTests: XCTestCase {
    func testDashboardInsightsAndNotificationSettingsAreReachable() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
        let todayShot = XCTAttachment(screenshot: app.screenshot())
        todayShot.name = "Completed-Today"
        todayShot.lifetime = .keepAlways
        add(todayShot)
        XCTAssertTrue(app.buttons["dashboardHighPriority"].isHittable, "Summary belongs on the first screen")
        app.buttons["dashboardHighPriority"].tap()
        XCTAssertTrue(app.navigationBars["High priority"].waitForExistence(timeout: 3))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["weatherPlansLink"].tap()
        XCTAssertTrue(app.navigationBars["Weather Reminders"].waitForExistence(timeout: 3))
        app.tabBars.buttons["Life"].tap()
        XCTAssertTrue(app.buttons["insightsLink"].isHittable, "Insights must precede the long list")
        app.buttons["insightsLink"].tap()
        //C4 Range selection now uses an accessible menu.
        XCTAssertTrue(app.buttons["insightsRange"].waitForExistence(timeout: 3))
        app.buttons["insightsRange"].tap()
        app.buttons["Last week"].tap()
        //C4 The former category-only summary is replaced by meaningful deadline analysis.
        for _ in 0..<10 {
            if app.staticTexts["timelinessHeading"].isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(app.staticTexts["timelinessHeading"].isHittable)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Completed-Insights"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.openSettingsFromNotifications()
        app.buttons["Notification settings"].tap()
        XCTAssertTrue(app.navigationBars["Notifications"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["notificationPermissionStatus"].exists)
        let explanation = app.staticTexts["Notification settings do not change your saved items."]
        for _ in 0..<5 {
            if explanation.exists { break }
            app.swipeUp()
        }
        XCTAssertTrue(explanation.exists)
    }

    func testExplicitNotificationPermissionFlow() throws {
        guard ProcessInfo.processInfo.environment["LIFEHUB_NOTIFICATION_PERMISSION_UI"] == "1" else {
            throw XCTSkip("Opt-in simulator notification permission setup")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.openSettingsFromNotifications()
        app.buttons["Notification settings"].tap()
        if app.buttons["Enable notifications"].exists {
            app.buttons["Enable notifications"].tap()
            app.buttons["Continue"].tap()
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let allow = springboard.buttons["Allow"]
            if allow.waitForExistence(timeout: 5) { allow.tap() }
        }
        XCTAssertTrue(app.staticTexts["notificationPermissionStatus"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["notificationPermissionStatus"].label, "Allowed by iOS")
    }

    func testFocusedWeatherEditingPreservesDeadlineAndCanCancelActivityChange() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Life"].tap()
        app.buttons["quickAdd"].tap()
        app.buttons["addCategory.Task"].tap()
        let title = "QA Weather edit \(UUID().uuidString.prefix(6))"
        let field = app.textFields["itemTitle"]
        field.tap()
        field.typeText(title)
        let toggle = app.switches["weatherAwareToggle"]
        for _ in 0..<5 {
            if toggle.isHittable { break }
            app.swipeUp()
        }
        toggle.switches.firstMatch.tap()
        app.buttons["saveItem"].tap()
        XCTAssertTrue(app.staticTexts["detailTitle"].waitForExistence(timeout: 5))
        let due = app.descendants(matching: .any)["itemDueDate"].firstMatch.label
        let weatherEdit = app.buttons["editWeatherSettings"]
        for _ in 0..<8 {
            if weatherEdit.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(weatherEdit.isHittable)
        weatherEdit.tap()
        let note = app.textFields["weatherPreparationNote"]
        for _ in 0..<5 {
            if note.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(note.isHittable)
        note.tap()
        note.typeText("Keep an umbrella in the bag")
        app.buttons["saveWeatherPlan"].tap()
        XCTAssertTrue(app.navigationBars["Item details"].waitForExistence(timeout: 5))
        for _ in 0..<8 {
            if app.buttons["changeActivityTime"].isHittable { break }
            app.swipeUp()
        }
        app.buttons["changeActivityTime"].tap()
        XCTAssertTrue(app.navigationBars["Activity time"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
        for _ in 0..<8 {
            if app.descendants(matching: .any)["itemDueDate"].firstMatch.exists { break }
            app.swipeDown()
        }
        XCTAssertEqual(app.descendants(matching: .any)["itemDueDate"].firstMatch.label, due)
        for _ in 0..<8 {
            if app.buttons["deleteItem"].isHittable { break }
            app.swipeUp()
        }
        app.buttons["deleteItem"].tap()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.navigationBars["Life"].waitForExistence(timeout: 5))
    }

}
