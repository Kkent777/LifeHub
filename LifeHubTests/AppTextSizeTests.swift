import XCTest
import SwiftUI
@testable import LifeHub

final class AppTextSizeTests: XCTestCase {
    func testMediumFollowsEverySystemSize() {
        for size in DynamicTypeSize.allCases { XCTAssertEqual(AppTextSize.medium.resolved(relativeTo: size), size) }
    }

    func testThreeChoicesGiveDistinctSizesAtTheDefaultSystemSize() {
        XCTAssertEqual(AppTextSize.small.resolved(relativeTo: .large), .small)
        XCTAssertEqual(AppTextSize.medium.resolved(relativeTo: .large), .large)
        XCTAssertEqual(AppTextSize.large.resolved(relativeTo: .large), .xxLarge)
    }

    func testAdjustmentsRespectSystemAccessibilitySizesAndRangeLimits() {
        for size in DynamicTypeSize.allCases where size.isAccessibilitySize {
            XCTAssertTrue(AppTextSize.small.resolved(relativeTo: size).isAccessibilitySize)
            XCTAssertLessThanOrEqual(AppTextSize.small.resolved(relativeTo: size), size)
            XCTAssertGreaterThanOrEqual(AppTextSize.large.resolved(relativeTo: size), size)
        }
        XCTAssertEqual(AppTextSize.small.resolved(relativeTo: .xSmall), .xSmall)
        XCTAssertEqual(AppTextSize.large.resolved(relativeTo: .accessibility5), .accessibility5)
    }
}
