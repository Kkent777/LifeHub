//C4 Exercises extension navigation and real completion drilldown without resetting saved data.
import XCTest

final class C4InsightsUITests: XCTestCase {
    //C4 Range, category and day controls remain available without relying on chart gestures.
    func testInsightsControlsAtLargeTextSize() {
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
        app.launch()
        app.openSettingsFromNotifications()
        app.buttons["settingsInsights"].tap()
        XCTAssertTrue(app.buttons["insightsRange"].waitForExistence(timeout: 5))
        app.buttons["insightsRange"].tap()
        app.buttons["30 days"].tap()
        XCTAssertTrue(app.buttons["insightsCategory"].isHittable)
        XCTAssertTrue(app.buttons["insightsEarlier"].isHittable)
        XCTAssertTrue(app.buttons["insightsDay"].isHittable)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "C4-large-text"
        shot.lifetime = .keepAlways
        add(shot)
    }

    //C4 Maximum text size and dark appearance must keep meaningful analysis operable.
    func testMeaningfulInsightsAndStatusFilterAtAccessibilitySizeInDarkMode() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "-appearance", "dark"
        ]
        app.launch()
        app.openSettingsFromNotifications()
        app.buttons["settingsInsights"].tap()
        XCTAssertTrue(app.buttons["insightsRange"].waitForExistence(timeout: 5))
        app.buttons["insightsRange"].tap()
        app.buttons["7 days"].tap()
        for _ in 0..<12 {
            if app.staticTexts["insightsSample"].isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(app.staticTexts["insightsSample"].exists)
        for _ in 0..<15 {
            if app.buttons["statusFilter.Unknown deadline"].isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(app.buttons["statusFilter.Unknown deadline"].isHittable)
        app.buttons["statusFilter.Unknown deadline"].tap()
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "C4-deadline-dark-accessibility"
        shot.lifetime = .keepAlways
        add(shot)
        for _ in 0..<15 {
            if app.buttons["insightsStatus"].isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(app.buttons["insightsStatus"].isHittable)
        XCTAssertTrue(app.buttons["insightsStatus"].label.contains("Unknown deadline"))
        app.buttons["insightsStatus"].tap()
        app.buttons["All completion statuses"].tap()
        XCTAssertTrue(app.buttons["insightsStatus"].label.contains("All completion statuses"))
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.buttons["dashboardHighPriority"].exists)
        attach(app, name: "C4-today-accessibility")
        app.buttons["quickAdd"].tap()
        XCTAssertTrue(app.buttons["addCategory.Task"].waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(app.buttons["addCategory.Task"].frame.height, 44)
        attach(app, name: "C4-quick-add-accessibility")
    }

    //C4 Audit actual chart/control hit regions and visible text using the iOS accessibility engine.
    func testInsightsAccessibilityAudit() throws {
        let app = XCUIApplication()
        app.launch()
        app.openSettingsFromNotifications()
        app.buttons["settingsInsights"].tap()
        XCTAssertTrue(app.buttons["insightsRange"].waitForExistence(timeout: 5))
        try app.performAccessibilityAudit(for: [.hitRegion, .textClipped])
        let chart = app.descendants(matching: .any)["completionChart"].firstMatch
        for _ in 0..<8 {
            if chart.isHittable { break }
            app.swipeUp()
        }
        try app.performAccessibilityAudit(for: [.textClipped])
    }

    //C4 Opt-in evidence from the separate seeded tutor simulator, never a normal test requirement.
    func testTutorDemoAnalysisEvidence() throws {
        guard ProcessInfo.processInfo.environment["LIFEHUB_C4_DEMO_UI"] == "1" else {
            throw XCTSkip("Separate demo evidence only")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "light"]
        app.launch()
        app.openSettingsFromNotifications()
        app.buttons["settingsInsights"].tap()
        app.buttons["insightsRange"].tap()
        app.buttons["7 days"].tap()
        for _ in 0..<8 {
            if app.staticTexts["insightsSample"].isHittable { break }
            app.swipeUp()
        }
        attach(app, name: "C4-refined-overview")
        let chart = app.descendants(matching: .any)["completionChart"].firstMatch
        for _ in 0..<8 {
            if chart.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(chart.isHittable)
        revealNearTop(app.staticTexts["Completions over time"], app: app)
        attach(app, name: "C4-refined-trend")
        for _ in 0..<8 {
            if app.buttons["statusFilter.Late"].isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(app.buttons["statusFilter.Late"].isHittable)
        revealNearTop(app.staticTexts["timelinessHeading"], app: app)
        attach(app, name: "C4-refined-deadline")
        app.buttons["statusFilter.Late"].tap()
        let records = app.buttons["insightsStatus"]
        for _ in 0..<10 {
            if records.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(records.label.contains("Late"))
        attach(app, name: "C4-refined-records")
        //C4 The analysis can lead to a current editable item instead of rescheduling a done record.
        for _ in 0..<10 {
            if app.buttons["insightsReviewOverdue"].isHittable { break }
            app.swipeUp()
        }
        app.buttons["insightsReviewOverdue"].tap()
        XCTAssertTrue(app.navigationBars["Overdue"].waitForExistence(timeout: 5))
        let active = app.staticTexts["Demo overdue responsibility"]
        //C4 Saved older items can push this row below the lazy List's visible region.
        //C4 Scroll until the real row is tappable; still fail if it is missing or unreachable.
        for _ in 0..<12 {
            if active.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(active.isHittable, "The seeded overdue item must be reachable among existing records")
        active.tap()
        XCTAssertTrue(app.buttons["editItem"].waitForExistence(timeout: 5))
        app.buttons["editItem"].tap()
        XCTAssertTrue(app.textFields["itemTitle"].waitForExistence(timeout: 5))
        attach(app, name: "C4-refined-reminder-action")
        app.buttons["Cancel"].tap()
    }

    //C4 Frame evidence around its heading so chart titles and legends are visible together.
    private func revealNearTop(_ element: XCUIElement, app: XCUIApplication) {
        for _ in 0..<12 {
            let top = element.frame.minY
            if top >= 110 && top <= 230 { return }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: top < 110 ? 0.55 : 0.7))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: top < 110 ? 0.7 : 0.55))
            from.press(forDuration: 0.1, thenDragTo: to)
        }
    }

    //C4 Screenshots are retained in xcresult instead of hidden app-side test hooks.
    private func attach(_ app: XCUIApplication, name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testInteractiveInsightsRangesFiltersHistoryAndRecordNavigation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.openSettingsFromNotifications()
        app.buttons["settingsInsights"].tap()
        XCTAssertTrue(app.buttons["insightsRange"].waitForExistence(timeout: 5))
        app.buttons["insightsRange"].tap()
        app.buttons["30 days"].tap()
        XCTAssertTrue(app.buttons["insightsCategory"].exists)
        app.buttons["insightsCategory"].tap()
        app.buttons["Bill"].tap()
        XCTAssertTrue(app.buttons["insightsEarlier"].exists)
        app.buttons["insightsEarlier"].tap()
        XCTAssertTrue(app.buttons["insightsLater"].isEnabled)
        app.buttons["insightsLater"].tap()
        XCTAssertFalse(app.buttons["insightsLater"].isEnabled)
        app.buttons["insightsCategory"].tap()
        app.buttons["All categories"].tap()
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "C4-interactive-insights"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        //C4 Verify the real chart gesture updates selected-day state, independently of the menu.
        let chart = app.descendants(matching: .any)["completionChart"].firstMatch
        for _ in 0..<6 {
            if chart.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(chart.isHittable)
        let beforeScroll = chart.value as? String
        chart.swipeRight()  //C4 Scroll the thirty-day chart towards earlier days.
        XCTAssertNotEqual(chart.value as? String, beforeScroll)
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()  //C4 Persistent chart selection.
        let clear = app.buttons["insightsClearDay"]
        for _ in 0..<8 {
            if clear.isHittable { break }
            app.swipeDown()
        }
        XCTAssertTrue(clear.waitForExistence(timeout: 3))
        let selectedShot = XCTAttachment(screenshot: app.screenshot())
        selectedShot.name = "C4-selected-date"
        selectedShot.lifetime = .keepAlways
        add(selectedShot)
        clear.tap()
        //C4 Create and clean up a unique real record, proving saved completions feed the drilldown.
        app.tabBars.buttons["Life"].tap()
        app.buttons["quickAdd"].tap()
        app.buttons["addCategory.Task"].tap()
        let title = "QA C4 \(UUID().uuidString.prefix(6))"
        app.textFields["itemTitle"].tap()
        app.textFields["itemTitle"].typeText(title)
        app.buttons["saveItem"].tap()
        let complete = app.buttons["completeItem"]
        for _ in 0..<6 {
            if complete.isHittable { break }
            app.swipeUp()
        }
        complete.tap()
        app.openSettingsFromNotifications()
        app.buttons["settingsInsights"].tap()
        //C4 Pick the latest local date through the accessible equivalent of chart selection.
        let dayMenu = app.buttons["insightsDay"]
        for _ in 0..<8 {
            if dayMenu.isHittable { break }
            app.swipeDown()
        }
        app.buttons["insightsRange"].tap()
        app.buttons["This week"].tap()
        dayMenu.tap()
        app.buttons["insightsChooseToday"].tap()
        let record = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        for _ in 0..<12 {
            if record.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(record.isHittable)
        let drilldown = XCTAttachment(screenshot: app.screenshot())
        drilldown.name = "C4-completion-drilldown"
        drilldown.lifetime = .keepAlways
        add(drilldown)
        record.tap()
        XCTAssertTrue(app.staticTexts["detailTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["detailTitle"].label, title)
        for _ in 0..<8 {
            if app.buttons["deleteItem"].isHittable { break }
            app.swipeUp()
        }
        app.buttons["deleteItem"].tap()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.navigationBars["Insights"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts[title].exists)
        //C4 The empty or reduced drilldown reflects the deletion without restarting the app.
        XCTAssertTrue(app.navigationBars["Insights"].exists)
    }
}
