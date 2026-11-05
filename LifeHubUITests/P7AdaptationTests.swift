import XCTest
import UIKit

/// Read-only P7 evidence. Drafts are discarded; no saved items are edited.
final class P7AdaptationTests: XCTestCase {
    private func capture(_ app: XCUIApplication, _ name: String) {
        // A device capture includes the full display in both landscape directions.
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "P7-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        for _ in 0..<12 {
            let frame = element.frame
            let nav = app.navigationBars.firstMatch
            let tabs = app.tabBars.firstMatch
            let top = nav.exists ? nav.frame.maxY : app.frame.minY
            let bottom = tabs.exists ? tabs.frame.minY : app.frame.maxY
            // A partly visible row can be "hittable" while its tap centre is behind the tab bar.
            if element.isHittable && frame.midY > top + 4 && frame.midY < bottom - 4 { return }
            let scroll = app.scrollViews.firstMatch
            if scroll.exists {
                if !frame.isEmpty && frame.midY < top + 4 { scroll.swipeDown() } else { scroll.swipeUp() }
            } else {
                app.swipeUp()
            }
        }
        if !element.isHittable { capture(app, "Unreachable-\(element.identifier)") }
        XCTAssertTrue(element.isHittable, "Control must be reachable by scrolling: \(element.identifier)")
    }

    private func openMoreDestination(_ id: String, title: String, in app: XCUIApplication) {
        app.openSettingsFromNotifications()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        if id == "moreSettings" { return }
        let link = app.buttons[id]
        reveal(link, in: app)
        link.tap()
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
    }

    private func back(_ title: String, in app: XCUIApplication) {
        let button = app.navigationBars[title].buttons.firstMatch
        XCTAssertTrue(button.isHittable)
        button.tap()
    }

    private func rotate(_ orientation: UIDeviceOrientation, in app: XCUIApplication) {
        XCUIDevice.shared.orientation = orientation
        let landscape = orientation == .landscapeLeft || orientation == .landscapeRight
        let layout = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in (app.frame.width > app.frame.height) == landscape },
            object: app
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [layout], timeout: 5),
            .completed,
            "Wait for the actual window layout after a device rotation"
        )
    }

    func testTextSizeSliderUpdatesTodayImmediatelyAndPersists() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        defer { app.terminate() }
        openMoreDestination("moreSettings", title: "Settings", in: app)
        let slider = app.sliders["textSizeSlider"]
        XCTAssertTrue(
            slider.waitForExistence(timeout: 5),
            "Settings needs the requested three-position text-size slider"
        )
        let original = slider.value as? String ?? "Medium"
        let positions: [(String, CGFloat)] = [("Small", 0), ("Medium", 0.5), ("Large", 1)]
        var heights: [String: CGFloat] = [:]
        for (name, position) in positions {
            reveal(slider, in: app)
            slider.adjust(toNormalizedSliderPosition: position)
            let selected = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in slider.value as? String == name },
                object: slider
            )
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
            capture(app, "TextSize-Settings-\(name)")
            back("Settings", in: app)
            app.tabBars.buttons["Today"].tap()
            let caption = app.staticTexts["Today’s deadlines"]
            XCTAssertTrue(caption.waitForExistence(timeout: 5))
            heights[name] = caption.frame.height
            capture(app, "TextSize-Today-\(name)")
            openMoreDestination("moreSettings", title: "Settings", in: app)
        }
        XCTAssertGreaterThan(heights["Medium"]!, heights["Small"]!)
        XCTAssertGreaterThan(heights["Large"]!, heights["Medium"]!)
        app.terminate()
        app.launch()
        openMoreDestination("moreSettings", title: "Settings", in: app)
        XCTAssertEqual(slider.value as? String, "Large", "The chosen size must survive an ordinary app relaunch")
        // Restore the preference that existed before this read-only evidence run.
        let originalPosition = positions.first { $0.0 == original }?.1 ?? 0.5
        slider.adjust(toNormalizedSliderPosition: originalPosition)
        XCTAssertEqual(slider.value as? String, original)
        back("Settings", in: app)
        app.tabBars.buttons["Today"].tap()
    }

    func testThemeControlChangesTodayWithoutRestart() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        defer { app.terminate() }
        app.tabBars.buttons["Today"].tap()
        openMoreDestination("moreSettings", title: "Settings", in: app)
        let themes = app.segmentedControls["appearancePicker"]
        XCTAssertTrue(themes.waitForExistence(timeout: 5))
        let original = ["Dark", "Light", "System"].first { themes.buttons[$0].isSelected } ?? "Dark"
        var brightness: [String: Double] = [:]
        for name in ["Light", "Dark"] {
            themes.buttons[name].tap()
            XCTAssertTrue(themes.buttons[name].isSelected)
            capture(app, "ManualSettings-\(name)")
            back("Settings", in: app)
            app.tabBars.buttons["Today"].tap()
            XCTAssertTrue(app.staticTexts["Today’s deadlines"].exists)
            capture(app, "ManualToday-\(name)")
            brightness[name] = meanBrightness(XCUIScreen.main.screenshot())
            openMoreDestination("moreSettings", title: "Settings", in: app)
        }
        themes.buttons[original].tap()
        XCTAssertTrue(themes.buttons[original].isSelected)
        back("Settings", in: app)
        app.tabBars.buttons["Today"].tap()
        XCTAssertGreaterThan(
            brightness["Light"]!,
            brightness["Dark"]! + 0.25,
            "Changing the app control must update the actual page without relaunching"
        )
    }

    private func meanBrightness(_ screenshot: XCUIScreenshot) -> Double {
        guard let image = screenshot.image.cgImage else {
            XCTFail("Screenshot must have pixels")
            return 0
        }
        let width = image.width
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            )!
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var total = 0.0
        var count = 0
        for y in stride(from: 0, to: height, by: 16) {
            for x in stride(from: 0, to: width, by: 16) {
                let i = (y * width + x) * 4
                total += (Double(bytes[i]) + Double(bytes[i + 1]) + Double(bytes[i + 2])) / 765
                count += 1
            }
        }
        return total / Double(count)
    }

    func testBothAppearancesKeepMainDestinationsAndFormsUsable() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }
        for appearance in ["light", "dark"] {
            app.launchArguments = ["-appearance", appearance]
            app.launch()
            XCTAssertTrue(app.buttons["quickAdd"].waitForExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts["Today’s deadlines"].exists)
            capture(app, "Today-\(appearance)")
            //C4 Retain the detail check from the former Emerald screen sweep.
            XCTAssertTrue(app.buttons["dashboardHighPriority"].isHittable)
            if app.buttons["nextAction"].exists {
                app.buttons["nextAction"].tap()
                XCTAssertTrue(app.staticTexts["detailTitle"].waitForExistence(timeout: 5))
                capture(app, "Detail-\(appearance)")
                back("Item details", in: app)
            }
            app.buttons["quickAdd"].tap()
            XCTAssertTrue(app.buttons["addCategory.Task"].isHittable)
            capture(app, "QuickAdd-\(appearance)")
            app.buttons["addCategory.Bill"].tap()
            XCTAssertTrue(app.textFields["billAmount"].isHittable)
            XCTAssertFalse(app.buttons["saveItem"].isEnabled)
            capture(app, "BillForm-\(appearance)")
            app.buttons["Cancel"].firstMatch.tap()
            app.tabBars.buttons["Life"].tap()
            XCTAssertTrue(app.navigationBars["Life"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["filter.All"].isHittable)
            capture(app, "Life-\(appearance)")
            for (id, title) in [
                ("settingsWeather", "Weather Reminders"), ("settingsInsights", "Insights"), ("moreSettings", "Settings"),
                ("settingsNotifications", "Notifications"), ("settingsHelp", "How LifeHub works")
            ] {
                openMoreDestination(id, title: title, in: app)
                if title == "Settings" {
                    let themes = app.segmentedControls["appearancePicker"]
                    XCTAssertTrue(themes.exists, "Theme should offer Dark, Light and System")
                    XCTAssertEqual(themes.buttons.count, 3)
                    XCTAssertTrue(themes.buttons["Dark"].exists)
                    XCTAssertTrue(themes.buttons["Light"].exists)
                    XCTAssertTrue(themes.buttons["System"].exists)
                }
                capture(app, "\(id)-\(appearance)")
                back(title, in: app)
            }
            app.terminate()
        }
    }

    func testMaximumAccessibleTextKeepsCategoriesDetailsAndSecondaryFlowsReachable() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = [
            "-appearance", "dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["quickAdd"].waitForExistence(timeout: 10))
        capture(app, "Today-MaxAX")
        if app.buttons["nextAction"].exists {
            reveal(app.buttons["nextAction"], in: app)
            app.buttons["nextAction"].tap()
            XCTAssertTrue(app.staticTexts["detailTitle"].waitForExistence(timeout: 5))
            capture(app, "Detail-MaxAX")
            back("Item details", in: app)
        }
        for category in ["Task", "Bill", "Expiry", "Routine"] {
            app.buttons["quickAdd"].tap()
            let card = app.buttons["addCategory.\(category)"]
            reveal(card, in: app)
            if category == "Task" { capture(app, "QuickAdd-MaxAX") }
            card.tap()
            XCTAssertTrue(app.textFields["itemTitle"].isHittable)
            XCTAssertFalse(app.buttons["saveItem"].isEnabled)
            capture(app, "\(category)Form-MaxAX")
            app.buttons["Cancel"].firstMatch.tap()
        }
        app.tabBars.buttons["Life"].tap()
        XCTAssertTrue(app.navigationBars["Life"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["filter.All"].isHittable)
        capture(app, "Life-MaxAX")
        for (id, title) in [
            ("settingsWeather", "Weather Reminders"), ("settingsInsights", "Insights"), ("moreSettings", "Settings"),
            ("settingsNotifications", "Notifications"), ("settingsHelp", "How LifeHub works")
        ] {
            openMoreDestination(id, title: title, in: app)
            if id == "settingsInsights" {
                XCTAssertTrue(app.buttons["insightsRange"].isHittable)
                XCTAssertTrue(app.buttons["insightsCategory"].isHittable)
                reveal(app.buttons["insightsDay"], in: app)
                app.buttons["insightsDay"].tap()
                XCTAssertTrue(app.buttons["All days"].waitForExistence(timeout: 3))
                app.buttons["All days"].tap()
            }
            capture(app, "\(id)-MaxAX")
            back(title, in: app)
        }
    }

    func testRotationPreservesDraftAndKeepsBothLandscapeDirectionsUsable() {
        continueAfterFailure = false
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-appearance", "dark"]
        app.launch()
        defer {
            XCUIDevice.shared.orientation = .portrait
            app.terminate()
        }
        XCTAssertTrue(app.buttons["quickAdd"].waitForExistence(timeout: 10))
        capture(app, "Today-Portrait")
        app.buttons["quickAdd"].tap()
        app.buttons["addCategory.Task"].tap()
        let title = app.textFields["itemTitle"]
        title.tap()
        title.typeText("P7 unsaved orientation check")
        app.buttons["Done"].tap()
        for orientation in [UIDeviceOrientation.landscapeLeft, .landscapeRight, .portrait] {
            rotate(orientation, in: app)
            XCTAssertEqual(title.value as? String, "P7 unsaved orientation check")
            XCTAssertTrue(app.buttons["saveItem"].isHittable)
            XCTAssertTrue(app.buttons["Cancel"].isHittable)
            let isLandscape = orientation != .portrait
            XCTAssertEqual(app.frame.width > app.frame.height, isLandscape)
            capture(app, isLandscape ? "Draft-\(orientation == .landscapeLeft ? "Left" : "Right")" : "Draft-Portrait")
        }
        app.buttons["Cancel"].firstMatch.tap()
        app.buttons["Discard changes"].tap()
        for orientation in [UIDeviceOrientation.landscapeLeft, .landscapeRight] {
            rotate(orientation, in: app)
            XCTAssertTrue(app.buttons["quickAdd"].isHittable)
            XCTAssertGreaterThan(app.frame.width, app.frame.height)
            capture(app, "Today-\(orientation == .landscapeLeft ? "LandscapeLeft" : "LandscapeRight")")
            app.buttons["quickAdd"].tap()
            XCTAssertTrue(app.buttons["addCategory.Task"].isHittable)
            capture(app, "QuickAdd-Landscape")
            app.buttons["Cancel"].firstMatch.tap()
            app.tabBars.buttons["Life"].tap()
            XCTAssertTrue(app.navigationBars["Life"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["filter.All"].isHittable)
            capture(app, "Life-Landscape")
            for (id, destination) in [
                ("settingsWeather", "Weather Reminders"), ("settingsInsights", "Insights")
            ] {
                openMoreDestination(id, title: destination, in: app)
                if id == "settingsInsights" { XCTAssertTrue(app.buttons["insightsRange"].isHittable) }
                capture(app, "\(id)-Landscape")
                back(destination, in: app)
            }
            app.tabBars.buttons["Today"].tap()
        }
    }
}
