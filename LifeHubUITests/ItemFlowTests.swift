import XCTest

final class ItemFlowTests: XCTestCase {
    func testCreateEditDiscardCompleteReopenDeleteAllCategories() {
        let app = XCUIApplication()
        continueAfterFailure = false
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Life"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Life"].tap()
        // Only an explicitly named disposable record from an interrupted verification run.
        if let exact = ProcessInfo.processInfo.environment["LIFEHUB_CLEANUP_QA_TITLE"], exact.hasPrefix("QA ") {
            //C4 Only the exact disposable title explicitly supplied for this interrupted run.
            app.buttons[exact.hasPrefix("QA Routine ") ? "filter.Routines" : "filter.Done"].tap()
            let leftover = app.staticTexts[exact].firstMatch
            for _ in 0..<10 {
                if leftover.isHittable { break }
                app.swipeUp()
            }
            if leftover.isHittable {
                leftover.tap()
                reveal(app.buttons["deleteItem"], app: app)
                app.buttons["deleteItem"].tap()
                app.buttons["Delete"].tap()
            }
            for _ in 0..<10 {
                if app.buttons["filter.All"].isHittable { break }
                app.swipeDown()
            }
            if !app.buttons["filter.All"].isHittable { app.scrollViews["lifeFilters"].swipeRight() }
            app.buttons["filter.All"].tap()
        }
        for category in ["Task", "Bill", "Expiry", "Routine"] {
            let title = "QA \(category) \(UUID().uuidString.prefix(6))"
            app.buttons["quickAdd"].tap()
            app.buttons["addCategory.\(category)"].tap()
            let field = app.textFields["itemTitle"]
            XCTAssertTrue(field.waitForExistence(timeout: 3))
            field.tap()
            field.typeText(title)
            if category == "Bill" {
                let amount = app.textFields["billAmount"]
                amount.tap()
                amount.typeText("12.34")
            }
            app.buttons["saveItem"].tap()
            XCTAssertTrue(app.buttons["editItem"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["detailTitle"].label, title)
            app.buttons["editItem"].tap()
            let edit = app.textFields["itemTitle"]
            XCTAssertTrue(edit.waitForExistence(timeout: 3))
            edit.tap()
            edit.typeText(" unsaved")
            app.buttons["Cancel"].tap()
            app.buttons["Discard changes"].tap()
            XCTAssertEqual(app.staticTexts["detailTitle"].label, title)
            // The underlying detail exists during dismissal; wait for its action to accept input.
            let formClosed = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == false"),
                object: app.buttons["cancelItem"]
            )
            XCTAssertEqual(XCTWaiter.wait(for: [formClosed], timeout: 5), .completed)
            let editReady = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "hittable == true"),
                object: app.buttons["editItem"]
            )
            let readiness = XCTWaiter.wait(for: [editReady], timeout: 5)
            if readiness != .completed {
                let screenshot = XCTAttachment(screenshot: app.screenshot())
                screenshot.name = "Edit-after-discard-not-hittable"
                screenshot.lifetime = .keepAlways
                add(screenshot)
                let hierarchy = XCTAttachment(string: app.debugDescription)
                hierarchy.name = "Edit-after-discard-hierarchy"
                hierarchy.lifetime = .keepAlways
                add(hierarchy)
            }
            XCTAssertEqual(readiness, .completed)
            app.buttons["editItem"].tap()
            let edited = app.textFields["itemTitle"]
            XCTAssertTrue(edited.waitForExistence(timeout: 3))
            edited.tap()
            edited.typeText(" edited")
            app.buttons["saveItem"].tap()
            XCTAssertTrue(app.buttons["completeItem"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["detailTitle"].label, title + " edited")
            reveal(app.buttons["completeItem"], app: app)
            app.buttons["completeItem"].tap()
            XCTAssertFalse(app.buttons["completeItem"].exists)
            app.terminate()
            app.launch()
            app.tabBars.buttons["Life"].tap()
            let done = app.buttons["filter.Done"]
            if !done.isHittable { app.scrollViews["lifeFilters"].swipeLeft() }
            done.tap()
            let row = app.buttons.containing(.staticText, identifier: title + " edited").firstMatch
            // NavigationLink's accessibility label includes all its visible children.
            let text = app.staticTexts[title + " edited"].firstMatch
            XCTAssertTrue(text.waitForExistence(timeout: 5))
            if row.exists { row.tap() } else { text.tap() }
            reveal(app.buttons["deleteItem"], app: app)
            app.buttons["deleteItem"].tap()
            app.buttons["Delete"].tap()
            XCTAssertTrue(app.navigationBars["Life"].waitForExistence(timeout: 5))
            if !app.buttons["filter.All"].isHittable { app.scrollViews["lifeFilters"].swipeRight() }
            app.buttons["filter.All"].tap()
            if category == "Routine" {
                app.buttons["filter.Routines"].tap()
                let next = app.staticTexts[title + " edited"].firstMatch
                reveal(next, app: app)
                next.tap()
                reveal(app.buttons["deleteItem"], app: app)
                app.buttons["deleteItem"].tap()
                app.buttons["Delete"].tap()
            }
        }
    }

    private func reveal(_ element: XCUIElement, app: XCUIApplication) {
        for _ in 0..<5 {
            if element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }
}
