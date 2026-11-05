import XCTest

/// Run against a separate simulator. Draft-only checks never change saved items.
final class D3AccessibilityTests: XCTestCase {
    private func launch(maximumText: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "dark"]
        if maximumText {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ]
        }
        app.launch()
        XCTAssertTrue(app.buttons["quickAdd"].waitForExistence(timeout: 10))
        return app
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<12 {
            if element.exists && element.isHittable && element.frame.midY < app.frame.maxY - 80 { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "D3-\(name)"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testEmptyTitleExplainsDisabledSaveAndClearsWhenCorrected() {
        let app = launch()
        defer { app.terminate() }
        app.buttons["quickAdd"].tap()
        app.buttons["addCategory.Task"].tap()
        XCTAssertFalse(app.buttons["saveItem"].isEnabled)
        let explanation = app.staticTexts["Enter a title."]
        XCTAssertTrue(explanation.waitForExistence(timeout: 3), "Explain why Save is unavailable next to the title")
        XCTAssertTrue(explanation.isHittable)
        capture(app, "Title-required")
        app.textFields["itemTitle"].tap()
        app.textFields["itemTitle"].typeText("D3 accessible draft")
        XCTAssertFalse(explanation.exists)
        XCTAssertTrue(app.buttons["saveItem"].isEnabled)
    }

    func testRainThresholdSpeaksActualPercentAtBothEndsAndMiddle() {
        let app = launch()
        defer { app.terminate() }
        app.buttons["quickAdd"].tap()
        app.buttons["addCategory.Task"].tap()
        let weather = app.switches["weatherAwareToggle"]
        reveal(weather, in: app)
        capture(app, "Weather-before-toggle")
        weather.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        capture(app, "Weather-after-toggle")
        XCTAssertEqual(weather.value as? String, "1")
        let slider = app.sliders.firstMatch
        reveal(slider, in: app)
        XCTAssertTrue(slider.exists)
        slider.adjust(toNormalizedSliderPosition: 0)
        XCTAssertEqual(
            slider.value as? String,
            "10 percent",
            "Read the business threshold, not the normalized thumb position"
        )
        slider.adjust(toNormalizedSliderPosition: 0.5)
        let middle = slider.value as? String ?? ""
        let threshold = Int(middle.split(separator: " ").first ?? "") ?? -1
        // XCTest's slider drag is best effort; verify units, step and agreement with visible content.
        XCTAssertTrue(middle.hasSuffix(" percent"))
        XCTAssertTrue((45...65).contains(threshold))
        XCTAssertEqual(threshold % 5, 0)
        XCTAssertTrue(app.staticTexts["Rain probability ≥ \(threshold)%"].exists)
        slider.adjust(toNormalizedSliderPosition: 1)
        XCTAssertEqual(slider.value as? String, "100 percent")
        capture(app, "Rain-percentage")
    }

    func testInvalidBillExplainsDisabledSaveAfterKeyboardDismissal() {
        let app = launch()
        defer { app.terminate() }
        app.buttons["quickAdd"].tap()
        app.buttons["addCategory.Bill"].tap()
        app.textFields["itemTitle"].tap()
        app.textFields["itemTitle"].typeText("D3 bill draft")
        app.buttons["dismissKeyboard"].tap()
        let amount = app.textFields["billAmount"]
        reveal(amount, in: app)
        amount.tap()
        amount.typeText("12.345")
        app.buttons["dismissKeyboard"].tap()
        XCTAssertFalse(app.buttons["saveItem"].isEnabled)
        let reason = app.staticTexts["formValidation"]
        XCTAssertTrue(reason.waitForExistence(timeout: 3))
        XCTAssertTrue(reason.isHittable, "Bring the validation explanation into view when editing ends")
        capture(app, "Invalid-bill")
    }

    func testMaximumTextSizeChoicesStayOnOneLineAndCanBeSelected() {
        let app = launch(maximumText: true)
        defer { app.terminate() }
        capture(app, "Today-MaxAX")
        app.openSettingsFromNotifications()
        let small = app.buttons["textSize.Small"]
        let medium = app.buttons["textSize.Medium"]
        let large = app.buttons["textSize.Large"]
        reveal(small, in: app)
        let oneLineHeight = small.frame.height
        XCTAssertLessThanOrEqual(
            medium.frame.height,
            oneLineHeight * 1.25,
            "Medium must not break in the middle of its word"
        )
        XCTAssertLessThanOrEqual(
            large.frame.height,
            oneLineHeight * 1.25,
            "Large must not break in the middle of its word"
        )
        reveal(large, in: app)
        large.tap()
        XCTAssertTrue(large.isSelected)
        capture(app, "Settings-MaxAX")
        reveal(medium, in: app)
        medium.tap()
    }

    func testDescriptionsTraitsAndTouchTargetsAcrossMainScreens() throws {
        let app = launch()
        continueAfterFailure = true
        defer { app.terminate() }
        func audit(_ name: String) throws {
            capture(app, name)
            do {
                try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait, .hitRegion, .textClipped]
                ) {
                    issue in
                    let details = XCTAttachment(
                        string:
                            "\(name): \(issue.compactDescription)\n\(issue.detailedDescription)\n\(issue.element?.debugDescription ?? "No element")"
                    )
                    details.name = "D3-audit-issue-\(name)"
                    details.lifetime = .keepAlways
                    self.add(details)
                    return false
                }
            } catch {
                XCTFail("\(name) accessibility audit failed: \(error)")
            }
        }
        try audit("Today-audit")
        app.tabBars.buttons["Life"].tap()
        try audit("Life-audit")
        app.openSettingsFromNotifications()
        try audit("Settings-audit")
        for (identifier, title) in [
            ("settingsWeather", "Weather Reminders"),
            ("settingsInsights", "Insights"), ("settingsNotifications", "Notifications"),
            ("settingsHelp", "How LifeHub works")
        ] {
            let link = app.buttons[identifier]
            reveal(link, in: app)
            link.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
            try audit("\(title)-audit")
            app.navigationBars[title].buttons.firstMatch.tap()
        }
        app.tabBars.buttons["Today"].tap()
        for category in ["Task", "Bill", "Expiry", "Routine"] {
            app.buttons["quickAdd"].tap()
            if category == "Task" { try audit("QuickAdd-audit") }
            let card = app.buttons["addCategory.\(category)"]
            reveal(card, in: app)
            card.tap()
            try audit("\(category)-form-audit")
            app.buttons["cancelItem"].tap()
            XCTAssertFalse(app.buttons["Discard changes"].exists, "Auditing an untouched draft must not make it dirty")
            XCTAssertTrue(app.buttons["quickAdd"].isHittable)
        }
    }

    func testSavedWeatherPlanCompletionAndChartRecordCanBeExploredWithoutChartGestures() throws {
        let app = launch()
        defer { app.terminate() }
        let title = "QA D3 \(UUID().uuidString.prefix(6))"
        app.buttons["quickAdd"].tap()
        app.buttons["addCategory.Task"].tap()
        app.textFields["itemTitle"].tap()
        app.textFields["itemTitle"].typeText(title)
        app.buttons["dismissKeyboard"].tap()
        let weather = app.switches["weatherAwareToggle"]
        reveal(weather, in: app)
        weather.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        let slider = app.sliders.firstMatch
        reveal(slider, in: app)
        slider.adjust(toNormalizedSliderPosition: 0)
        XCTAssertTrue(app.buttons["saveItem"].isEnabled)
        app.buttons["saveItem"].tap()
        XCTAssertTrue(app.staticTexts["detailTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["detailTitle"].label, title)
        reveal(app.staticTexts["Rain probability ≥ 10%"], in: app)
        XCTAssertTrue(app.staticTexts["Rain probability ≥ 10%"].exists, "Persist the actual weather threshold")
        capture(app, "Saved-weather-plan")
        // Exercise a populated plan independently of any data left by other tests.
        app.openSettingsFromNotifications()
        reveal(app.buttons["settingsWeather"], in: app)
        app.buttons["settingsWeather"].tap()
        let planRow = app.cells.containing(.staticText, identifier: title).firstMatch
        let details = planRow.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "weatherPlanDetails."))
            .firstMatch
        reveal(details, in: app)
        XCTAssertEqual(details.value as? String, "Collapsed")
        XCTAssertGreaterThanOrEqual(details.frame.height, 44)
        capture(app, "Populated-weather-collapsed")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait, .hitRegion, .textClipped])
        details.tap()
        XCTAssertEqual(details.value as? String, "Expanded")
        reveal(planRow.staticTexts.element(boundBy: planRow.staticTexts.count - 1), in: app)
        capture(app, "Populated-weather-expanded")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait, .hitRegion, .textClipped])
        details.tap()
        app.navigationBars["Weather Reminders"].buttons.firstMatch.tap()
        app.tabBars.buttons["Today"].tap()
        XCTAssertEqual(app.staticTexts["detailTitle"].label, title)
        reveal(app.buttons["completeItem"], in: app)
        app.buttons["completeItem"].tap()
        XCTAssertFalse(app.buttons["completeItem"].exists)
        app.openSettingsFromNotifications()
        reveal(app.buttons["settingsInsights"], in: app)
        app.buttons["settingsInsights"].tap()
        app.buttons["insightsRange"].tap()
        app.buttons["7 days"].tap()
        let total = Int(app.staticTexts["insightsTotal"].label.split(separator: " ").first ?? "0") ?? 0
        XCTAssertGreaterThan(total, 0)
        let chart = app.descendants(matching: .any)["completionChart"].firstMatch
        reveal(chart, in: app)
        XCTAssertTrue((chart.value as? String ?? "").contains("\(total) completed items"))
        capture(app, "Populated-chart")
        // Day selection and records are the accessible equivalent of tapping a bar.
        for _ in 0..<12 {
            if app.buttons["insightsDay"].isHittable { break }
            app.swipeDown()
        }
        app.buttons["insightsDay"].tap()
        app.buttons["insightsChooseToday"].tap()
        let record = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        reveal(record, in: app)
        XCTAssertTrue(record.isHittable)
        capture(app, "Completion-record")
        record.tap()
        XCTAssertEqual(app.staticTexts["detailTitle"].label, title)
        reveal(app.buttons["deleteItem"], in: app)
        app.buttons["deleteItem"].tap()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.navigationBars["Insights"].waitForExistence(timeout: 5))
        XCTAssertFalse(record.exists)
    }
}
