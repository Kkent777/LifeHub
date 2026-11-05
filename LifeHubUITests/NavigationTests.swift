import XCTest

final class NavigationTests: XCTestCase {
    //C4 Done must dismiss keyboards in embedded weather fields and preserve the unsaved draft.
    func testWeatherPreparationKeyboardDonePreservesDraft() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["quickAdd"].waitForExistence(timeout: 10))
        app.buttons["quickAdd"].tap()
        app.buttons["addCategory.Task"].tap()
        let toggle = app.switches["weatherAwareToggle"]
        for _ in 0..<5 {
            if toggle.isHittable { break }
            app.swipeUp()
        }
        toggle.switches.firstMatch.tap()
        let note = app.textFields["weatherPreparationNote"]
        for _ in 0..<5 {
            if note.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(note.isHittable)
        note.tap()
        note.typeText("Bring a jacket")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        XCTAssertTrue(app.buttons["dismissKeyboard"].waitForExistence(timeout: 3))
        app.buttons["dismissKeyboard"].tap()
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1))
        // Dismissing the keyboard can return a lazy Form to an earlier scroll position.
        for _ in 0..<6 {
            if note.isHittable { break }
            app.swipeUp()
        }
        XCTAssertEqual(note.value as? String, "Bring a jacket")
        app.buttons["Cancel"].tap()
        app.buttons["Discard changes"].tap()
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 3))
    }

    //C4 Adding from a category should keep that context and cancellation must not create a record.
    func testFilteredAddStartsInSelectedCategory() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Life"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Life"].tap()
        app.buttons["filter.Bills"].tap()
        app.buttons["quickAdd"].tap()
        XCTAssertTrue(
            app.navigationBars["Add Bill"].waitForExistence(timeout: 3),
            "Add from Bills should skip choosing the category again"
        )
        XCTAssertTrue(app.textFields["billAmount"].exists)
        XCTAssertFalse(app.buttons["saveItem"].isEnabled)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Life"].waitForExistence(timeout: 3))
        app.buttons["filter.All"].tap()
        app.buttons["quickAdd"].tap()
        XCTAssertTrue(app.navigationBars["Quick Add"].waitForExistence(timeout: 3), "All still offers every category")
        app.buttons["Cancel"].tap()
    }

    func testNotificationsKeepsSecondaryFeaturesReachable() {
        let app = XCUIApplication()
        app.launch()
        app.openSettingsFromNotifications()
        XCTAssertEqual(app.tabBars.buttons.count, 4)
        XCTAssertTrue(app.tabBars.buttons["AI Planner"].exists)
        for (identifier, title) in [("settingsWeather", "Weather Reminders"), ("settingsInsights", "Insights")] {
            let link = app.buttons[identifier]
            for _ in 0..<6 {
                if link.isHittable { break }
                app.swipeUp()
            }
            for _ in 0..<12 {
                if link.isHittable { break }
                app.swipeDown()
            }
            link.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 3))
            app.navigationBars[title].buttons.firstMatch.tap()
        }
        app.tabBars.buttons["Life"].tap()
        XCTAssertTrue(app.navigationBars["Life"].waitForExistence(timeout: 3))
    }

    func testSettingsDestinationsRemainReachableWithLargeText() {
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
        app.launch()
        app.openSettingsFromNotifications()
        for identifier in ["settingsInsights", "settingsHelp", "settingsWeather"] {
            let link = app.buttons[identifier]
            for _ in 0..<6 {
                if link.isHittable { break }
                app.swipeUp()
            }
            XCTAssertTrue(link.isHittable)
        }
    }

    func testTabsAndAllQuickAddCategories() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Life"].tap()
        XCTAssertTrue(app.navigationBars["Life"].exists)
        XCTAssertTrue(app.navigationBars["Life"].buttons["quickAdd"].exists)
        let lifeScreenshot = XCTAttachment(screenshot: app.screenshot())
        lifeScreenshot.name = "Life-add-toolbar"
        lifeScreenshot.lifetime = .keepAlways
        add(lifeScreenshot)
        let insights = app.buttons["insightsLink"]
        for _ in 0..<10 {
            if insights.isHittable { break }
            app.swipeUp()
        }
        insights.tap()
        XCTAssertTrue(app.navigationBars["Insights"].waitForExistence(timeout: 3))
        app.openSettingsFromNotifications()
        XCTAssertTrue(app.navigationBars["Settings"].exists)
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.navigationBars["Today"].buttons["quickAdd"].exists)
        let todayScreenshot = XCTAttachment(screenshot: app.screenshot())
        todayScreenshot.name = "Today-add-toolbar"
        todayScreenshot.lifetime = .keepAlways
        add(todayScreenshot)
        for category in ["Task", "Bill", "Expiry", "Routine"] {
            app.buttons["quickAdd"].tap()
            app.buttons["addCategory.\(category)"].tap()
            XCTAssertTrue(app.navigationBars["Add \(category)"].waitForExistence(timeout: 3))
            XCTAssertTrue(app.textFields["itemTitle"].exists)
            if category == "Task" || category == "Routine" {
                let toggle = app.switches["weatherAwareToggle"]
                for _ in 0..<3 {
                    if toggle.isHittable { break }
                    app.swipeUp()
                }
                XCTAssertTrue(toggle.exists)
                // SwiftUI exposes a labelled row and a nested native switch.
                toggle.switches.firstMatch.tap()
                XCTAssertEqual(toggle.value as? String, "1")
                let activity = app.descendants(matching: .any)["activityTime"].firstMatch
                for _ in 0..<3 {
                    if activity.exists { break }
                    app.swipeUp()
                }
                XCTAssertTrue(activity.waitForExistence(timeout: 3))
            } else {
                XCTAssertFalse(app.switches["weatherAwareToggle"].exists)
            }
            app.buttons["Cancel"].tap()
            if app.buttons["Discard changes"].waitForExistence(timeout: 1) { app.buttons["Discard changes"].tap() }
            XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 3))
        }
    }
}
