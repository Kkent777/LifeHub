import XCTest

final class EmeraldExperienceTests: XCTestCase {
    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Emerald-\(name)"
        shot.lifetime = .keepAlways
        add(shot)
    }

    // Explicit evidence for the retained 14 October demo, not a date-dependent general UI test.
    func testThreeTimelinePointsAndSharedGroupEvidence() throws {
        guard ProcessInfo.processInfo.environment["LIFEHUB_TIMELINE_EVIDENCE"] == "1" else {
            throw XCTSkip("Opt-in current timeline evidence capture")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "dark"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["quickAdd"].waitForExistence(timeout: 10))
        let group = app.buttons["deadlineGroup.1020"]
        let points = app.buttons
            .matching(
                NSPredicate(
                    format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                    "deadlineGroup.",
                    "deadline."
                )
            )
            .allElementsBoundByIndex
        XCTAssertEqual(points.count, 3)
        XCTAssertTrue(group.isHittable)
        let evening = app.buttons["deadline.D3E00000-0000-4000-8000-000000140001"]
        XCTAssertTrue(evening.isHittable)
        capture(app, "ThreeTimelinePoints")
        group.tap()
        let choices = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "deadlineChoice."))
            .allElementsBoundByIndex
        XCTAssertEqual(choices.count, 2)
        capture(app, "ThreeTimelineSharedMenu")
        let secondTitle = choices[1].label
        choices[1].tap()
        XCTAssertEqual(app.staticTexts["focusTitle"].label, secondTitle)
        evening.tap()
        XCTAssertEqual(app.staticTexts["focusTitle"].label, "Demo · Evening study review")
        capture(app, "ThreeTimelineEveningSelected")
        app.buttons["nextAction"].tap()
        XCTAssertTrue(app.staticTexts["detailTitle"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.staticTexts["detailTitle"].label, "Demo · Evening study review")
        capture(app, "TimelineDemoDetails")
    }

    //C4 Shared-time selection changes only the focused identity, then opens the same saved item.
    func testSharedDeadlineMenuKeepsEveryItemSelectable() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "dark"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["quickAdd"].waitForExistence(timeout: 10))
        let group = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "deadlineGroup.")).firstMatch
        guard group.waitForExistence(timeout: 3) else {
            throw XCTSkip("Retained store has no shared current-day deadline minute")
        }
        let groupID = group.identifier
        group.tap()
        let choices = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "deadlineChoice."))
            .allElementsBoundByIndex
        XCTAssertGreaterThanOrEqual(choices.count, 2)
        let selection = choices.map { ($0.identifier, $0.label) }
        capture(app, "SharedDeadlineMenu")
        choices[0].tap()
        XCTAssertEqual(app.staticTexts["focusTitle"].label, selection[0].1)
        app.buttons[groupID].tap()
        app.buttons[selection[1].0].tap()
        XCTAssertEqual(app.staticTexts["focusTitle"].label, selection[1].1)
        capture(app, "GroupedDeadline")
        app.buttons["nextAction"].tap()
        XCTAssertTrue(app.staticTexts["detailTitle"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.staticTexts["detailTitle"].label, selection[1].1)
    }

}
