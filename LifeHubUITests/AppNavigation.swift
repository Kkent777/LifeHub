import XCTest

extension XCUIApplication {
    // Secondary destinations now live in Settings, reached from Notifications.
    func openSettingsFromNotifications(file: StaticString = #filePath, line: UInt = #line) {
        let notifications = tabBars.buttons["Notifications"]
        XCTAssertTrue(notifications.waitForExistence(timeout: 10), file: file, line: line)
        notifications.tap()
        for _ in 0..<6 {
            if navigationBars["Settings"].exists { return }
            let settings = buttons["openAppSettings"]
            if settings.exists {
                settings.tap()
            } else {
                let back = navigationBars.buttons.firstMatch
                guard back.exists else { break }
                back.tap()
            }
        }
        XCTAssertTrue(navigationBars["Settings"].waitForExistence(timeout: 3), file: file, line: line)
    }
}
