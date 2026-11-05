import XCTest

final class AIPlannerUITests: XCTestCase {
    /// Explicit walkthrough of the refreshed persistent samples and a real Gemini response.
    func testPresentationWalkthrough() throws {
        guard ProcessInfo.processInfo.environment["LIFEHUB_PRESENTATION_UI"] == "1" else {
            throw XCTSkip("Opt-in current presentation evidence only")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["focusTitle"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.staticTexts["focusTitle"].label, "Review FIT3178 presentation notes")
        capture(app, "Presentation-Today-Three-Timeline-Points")
        let points = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'deadline.' OR identifier BEGINSWITH 'deadlineGroup.'"))
        XCTAssertEqual(points.count, 3)
        let shared = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'deadlineGroup.'")).firstMatch
        shared.tap()
        XCTAssertTrue(app.buttons["Plan tomorrow's study priorities"].waitForExistence(timeout: 5))
        capture(app, "Presentation-Shared-Deadline")
        app.buttons["Plan tomorrow's study priorities"].tap()
        XCTAssertEqual(app.staticTexts["focusTitle"].label, "Plan tomorrow's study priorities")

        app.tabBars.buttons["Life"].tap()
        XCTAssertTrue(app.buttons["insightsLink"].waitForExistence(timeout: 5))
        app.buttons["insightsLink"].tap()
        XCTAssertTrue(app.staticTexts["insightsTotal"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["insightsTotal"].label, "5 completed")
        capture(app, "Presentation-Insights-This-Week")
        app.buttons["insightsRange"].tap()
        app.buttons["7 days"].tap()
        XCTAssertEqual(app.staticTexts["insightsTotal"].label, "18 completed")
        capture(app, "Presentation-Insights-Seven-Days")
        for _ in 0..<6 {
            if app.staticTexts["timelinessHeading"].isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(app.staticTexts["timelinessHeading"].isHittable)
        capture(app, "Presentation-Insights-Deadline-Analysis")
        for _ in 0..<8 {
            if app.buttons["insightsRange"].isHittable { break }
            app.swipeDown()
        }
        app.buttons["insightsRange"].tap()
        app.buttons["30 days"].tap()
        XCTAssertEqual(app.staticTexts["insightsTotal"].label, "40 completed")
        capture(app, "Presentation-Insights-Thirty-Days")

        app.tabBars.buttons["AI Planner"].tap()
        let input = app.textViews["plannerPrompt"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Plan exactly three tasks for a fictional mobile app presentation on 6 November 2026 at 17:00 in Melbourne: review the walkthrough on 4 November at 18:00, rehearse on 5 November at 18:00, and final checks on 6 November at 15:00. Remind me one hour before each task.")
        app.buttons["plannerKeyboardDone"].tap()
        for _ in 0..<5 {
            if app.buttons["generatePlan"].isHittable { break }
            app.swipeUp()
        }
        XCTAssertEqual(app.buttons["generatePlan"].label, "Generate plan", "Connect a personal Gemini key on this simulator to demonstrate real generation.")
        app.buttons["generatePlan"].tap()
        let finished = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.buttons["saveAIPlan"].exists || app.staticTexts["plannerError"].exists
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 75), .completed)
        capture(app, "Presentation-AI-Live-Response")
        XCTAssertFalse(app.staticTexts["plannerError"].exists, app.staticTexts["plannerError"].label)
        XCTAssertTrue(app.buttons["saveAIPlan"].isEnabled)
        XCTAssertEqual(app.buttons["saveAIPlan"].label, "Add 3 tasks to Life")
        for _ in 0..<4 {
            if app.staticTexts["Review your plan"].isHittable { break }
            app.swipeUp()
        }
        capture(app, "Presentation-AI-Editable-Drafts")
        // Leave genuine drafts unsaved for the user to review and demonstrate.
        app.tabBars.buttons["Today"].tap()
        capture(app, "Presentation-Ready-Today")
        print("PRESENTATION_UI_VERIFIED: three timeline points, shared deadline selection, 18/40 completion totals, live editable AI plan with three tasks; drafts not saved")
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testExamplePromptHasMinimumTouchAreaAndAcceptsEdgeTap() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["AI Planner"].waitForExistence(timeout: 10))
        app.tabBars.buttons["AI Planner"].tap()
        let example = app.buttons["Try: Prepare an assignment for next Friday"]
        for _ in 0..<6 {
            if example.exists && example.isHittable && example.frame.maxY < app.frame.maxY - 100 { break }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.72))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.28)))
        }
        XCTAssertTrue(example.isHittable)
        XCTAssertGreaterThanOrEqual(example.frame.height, 44)
        XCTAssertGreaterThanOrEqual(example.frame.width, 44)
        // A tap in the padded area must perform the same action as a tap on the text.
        example.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap()
        XCTAssertTrue((app.textViews["plannerPrompt"].value as? String ?? "").contains("Start three days before"))
        capture(app, "AIPlanner-Example-Edge-Tap")
    }

    func testFourTabsAndRetainedSecondaryDestinations() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["AI Planner"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.tabBars.buttons.count, 4)
        XCTAssertFalse(app.tabBars.buttons["More"].exists)
        app.tabBars.buttons["Notifications"].tap()
        XCTAssertTrue(app.staticTexts["notificationPermissionStatus"].waitForExistence(timeout: 5))
        capture(app, "AIPlanner-Notifications")
        app.buttons["openAppSettings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        for (id, title) in [
            ("settingsInsights", "Insights"), ("settingsWeather", "Weather Reminders"),
            ("settingsHelp", "How LifeHub works")
        ] {
            let link = app.buttons[id]
            for _ in 0..<5 {
                if link.isHittable { break }
                app.swipeUp()
            }
            for _ in 0..<10 {
                if link.isHittable { break }
                app.swipeDown()
            }
            XCTAssertTrue(link.isHittable)
            link.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
            app.navigationBars[title].buttons.firstMatch.tap()
        }
    }

    func testPlannerConnectionAndInputSurviveTabSwitch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["AI Planner"].tap()
        XCTAssertTrue(app.navigationBars["AI Planner"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["getGeminiKey"].firstMatch.exists)
        capture(app, "AIPlanner-Input-Dark")
        let input = app.textViews["plannerPrompt"]
        input.tap()
        input.typeText("Prepare my assignment by next Friday")
        app.buttons["plannerKeyboardDone"].tap()
        app.tabBars.buttons["Life"].tap()
        app.tabBars.buttons["AI Planner"].tap()
        XCTAssertTrue((input.value as? String ?? "").contains("assignment"))
        app.buttons["plannerConnection"].tap()
        XCTAssertTrue(app.secureTextFields["plannerAPIKey"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["savePlannerConnection"].exists)
        capture(app, "AIPlanner-Connection")
        app.buttons["Cancel"].tap()
        XCTAssertTrue((input.value as? String ?? "").contains("assignment"))
    }

    func testPlannerLightAndLargeText() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-appearance", "light", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"
        ]
        app.launch()
        app.tabBars.buttons["AI Planner"].tap()
        XCTAssertTrue(app.textViews["plannerPrompt"].waitForExistence(timeout: 5))
        capture(app, "AIPlanner-Input-Light-Large")
        let connection = app.buttons["plannerConnection"]
        XCTAssertTrue(connection.isHittable)
        connection.tap()
        XCTAssertTrue(app.secureTextFields["plannerAPIKey"].waitForExistence(timeout: 5))
    }
}
