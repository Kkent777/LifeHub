import XCTest

//C4 Regression evidence for the tutor's 15 October feedback. Never saves or deletes items.
final class TeacherFeedbackTests: XCTestCase {
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "Feedback-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["quickAdd"].waitForExistence(timeout: 15))
        return app
    }

    private func settings(_ app: XCUIApplication) {
        app.openSettingsFromNotifications()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    func testFindIsVisibleAndDoneTravelsWithFilters() {
        let app = launch()
        app.tabBars.buttons["Life"].tap()
        let search = app.textFields["lifeSearch"]
        for _ in 0..<6 {
            if search.exists && search.isHittable { break }
            app.swipeDown()
        }
        XCTAssertTrue(search.waitForExistence(timeout: 5), "Find needs a visible search field")
        XCTAssertTrue(search.isHittable)
        let all = app.buttons["filter.All"]
        let done = app.buttons["filter.Done"]
        let tasks = app.buttons["filter.Tasks"]
        XCTAssertLessThan(all.frame.minX, done.frame.minX)
        XCTAssertLessThan(done.frame.minX, tasks.frame.minX, "Done belongs immediately after All")
        capture("01-life-find-filters")
        done.tap()
        XCTAssertTrue(done.isSelected)
        capture("02-done")
        all.tap()
        search.tap()
        search.typeText("zzzz-no-matching-responsibility")
        XCTAssertTrue(app.staticTexts["No matching items"].waitForExistence(timeout: 5))
        app.terminate()
    }

    func testSearchKeyboardCanReopenClearAndDismiss() {
        let app = launch()
        defer {
            XCUIDevice.shared.orientation = .portrait
            app.terminate()
        }
        app.tabBars.buttons["Life"].tap()
        let search = app.textFields["lifeSearch"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        capture("search-before-keyboard")

        for cycle in 0..<2 {
            if cycle == 1 { XCUIDevice.shared.orientation = .landscapeLeft }
            search.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
            search.typeText("zzzz-no-matching-responsibility")
            XCTAssertTrue(app.staticTexts["No matching items"].waitForExistence(timeout: 3))
            capture("search-keyboard-\(cycle)")
            let dismiss = app.buttons
                .matching(
                    NSPredicate(format: "label == %@ AND identifier != %@", "Done", "filter.Done")
                )
                .firstMatch
            XCTAssertTrue(dismiss.isHittable)
            dismiss.tap()
            XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1))
            XCTAssertEqual(search.value as? String, "zzzz-no-matching-responsibility")
            app.buttons["Clear search"].tap()
            XCTAssertFalse(app.staticTexts["No matching items"].exists)
            XCTAssertTrue(app.buttons["filter.All"].isSelected)
        }
        XCUIDevice.shared.orientation = .portrait
        capture("search-after-keyboard")
    }

    func testSystemThemeAndCitySelectionAreAvailable() {
        let app = launch()
        settings(app)
        let picker = app.segmentedControls["appearancePicker"]
        let original = ["Dark", "Light", "System"].first { picker.buttons[$0].isSelected } ?? "Dark"
        defer {
            app.activate()
            picker.buttons[original].tap()
            app.terminate()
        }
        XCTAssertTrue(picker.buttons["System"].exists, "System must be available beside Dark and Light")
        picker.buttons["System"].tap()
        XCTAssertTrue(picker.buttons["System"].isSelected)
        capture("03-settings-system")
        app.terminate()
        app.launch()
        settings(app)
        XCTAssertTrue(picker.buttons["System"].isSelected, "The selected theme must survive relaunch")
        picker.buttons["Dark"].tap()
        let city = app.buttons["defaultLocation"]
        for _ in 0..<5 {
            if city.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(city.isHittable)
        capture("04-city-control")
        city.tap()
        XCTAssertTrue(app.navigationBars["Choose location"].waitForExistence(timeout: 5))
        capture("05-location-picker")
        app.buttons["Cancel"].tap()
        for _ in 0..<5 {
            if picker.isHittable { break }
            app.swipeDown()
        }
    }

    func testReadableScrollingWeatherDetailsAndInsightsControls() throws {
        let app = launch()
        capture("06-today-top")
        XCTAssertTrue(app.staticTexts["Today’s deadlines"].waitForExistence(timeout: 8))
        app.swipeUp()
        app.swipeUp()
        capture("07-today-scrolled-solid")
        app.openSettingsFromNotifications()
        app.buttons["settingsWeather"].tap()
        XCTAssertTrue(app.navigationBars["Weather Reminders"].waitForExistence(timeout: 5))
        app.swipeUp()
        let details = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "weatherPlanDetails."))
            .firstMatch
        for _ in 0..<4 {
            if details.isHittable { break }
            app.swipeUp()
        }
        capture("08-weather-summary")
        guard details.exists else {
            throw XCTSkip("Weather expansion evidence requires an existing enabled plan; no user data is seeded")
        }
        XCTAssertTrue(details.isHittable)
        details.tap()
        XCTAssertTrue(app.navigationBars["Weather Reminders"].exists, "Expanding Details must not open the item")
        XCTAssertTrue(
            app.staticTexts
                .matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", "Rain ≥", "Temperature ≥"))
                .firstMatch.exists
        )
        capture("09-weather-expanded")
        app.navigationBars["Weather Reminders"].buttons.firstMatch.tap()
        app.buttons["settingsInsights"].tap()
        XCTAssertTrue(app.navigationBars["Insights"].waitForExistence(timeout: 5))
        let range = app.buttons["insightsRange"]
        XCTAssertTrue(range.isHittable)
        XCTAssertTrue(app.buttons["insightsEarlier"].isHittable)
        XCTAssertFalse(app.buttons["insightsLater"].isEnabled)
        capture("10-insights-capsules")
        app.buttons["insightsEarlier"].tap()
        XCTAssertTrue(app.buttons["insightsLater"].isEnabled)
        capture("11-insights-earlier")
        app.terminate()
    }

    func testNotificationSettingsOpensRelevantSystemPage() {
        let app = launch()
        app.openSettingsFromNotifications()
        let notifications = app.buttons["settingsNotifications"]
        for _ in 0..<4 {
            if notifications.isHittable { break }
            app.swipeUp()
        }
        notifications.tap()
        XCTAssertTrue(app.navigationBars["Notifications"].waitForExistence(timeout: 5))
        capture("12-notifications")
        let firstRequest = app.staticTexts["notificationPermissionStatus"].label == "Permission has not been requested"
        app.buttons["openNotificationSettings"].tap()
        capture("14-after-settings-tap")
        if firstRequest {
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let appPermission = app.alerts.firstMatch
            let systemPermission = springboard.alerts.firstMatch
            let alert = appPermission.waitForExistence(timeout: 3) ? appPermission : systemPermission
            if alert.waitForExistence(timeout: 3), alert.buttons["Allow"].exists {
                capture("15-first-notification-permission")
                alert.buttons["Allow"].tap()
            }
        }
        let settingsApp = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(settingsApp.wait(for: .runningForeground, timeout: 10))
        let allowSwitch = settingsApp.switches.matching(NSPredicate(format: "label CONTAINS[c] %@", "allow")).firstMatch
        _ = allowSwitch.waitForExistence(timeout: 8)
        capture("13-system-notifications-direct")
        let hierarchy = XCTAttachment(string: settingsApp.debugDescription)
        hierarchy.name = "SystemNotificationSettingsHierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        XCTAssertTrue(settingsApp.navigationBars["LifeHub"].exists, "Must open this app’s notification page")
        XCTAssertTrue(allowSwitch.exists)
        app.activate()
        XCTAssertTrue(app.staticTexts["notificationPermissionStatus"].waitForExistence(timeout: 5))
        app.terminate()
    }
}
