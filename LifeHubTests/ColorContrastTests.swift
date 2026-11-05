import XCTest
import UIKit
@testable import LifeHub

@MainActor final class ColorContrastTests: XCTestCase {
    //C4 The new atmosphere never supplies the only readable surface for native controls.
    func testPrimarySecondaryUrgencyAndActionLabelsHaveAAContrast() {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            for backdrop in [Theme.background, Theme.surface] {
                for foreground in [Theme.ink, Theme.secondary, Theme.danger] {
                    XCTAssertGreaterThanOrEqual(
                        contrast(
                            UIColor(foreground).resolvedColor(with: traits),
                            UIColor(backdrop).resolvedColor(with: traits)
                        ),
                        4.5
                    )
                }
            }
            XCTAssertGreaterThanOrEqual(
                contrast(
                    UIColor(Theme.onAccent).resolvedColor(with: traits),
                    UIColor(Theme.accent).resolvedColor(with: traits)
                ),
                4.5
            )
        }
    }

    func testCategoryTextRemainsReadableInLightAndDarkAppearance() {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let background = UIColor(Theme.surface).resolvedColor(with: traits)
            for category in LifeCategory.allCases {
                let foreground = UIColor(category.color).resolvedColor(with: traits)
                //C4 Validate the actual new surfaces, including coloured quick-add cards.
                for backdrop in [background, UIColor(category.wash).resolvedColor(with: traits)] {
                    XCTAssertGreaterThanOrEqual(
                        contrast(foreground, backdrop),
                        4.5,
                        "\(category.rawValue) text needs AA contrast in \(style)"
                    )
                }
            }
        }
    }

    private func contrast(_ a: UIColor, _ b: UIColor) -> Double {
        func luminance(_ color: UIColor) -> Double {
            var r: CGFloat = 0
            var g: CGFloat = 0
            var b: CGFloat = 0
            var a: CGFloat = 0
            color.getRed(&r, green: &g, blue: &b, alpha: &a)

            func linear(_ c: CGFloat) -> Double {
                let value = Double(c)
                return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        }
        let values = [luminance(a), luminance(b)].sorted()
        return (values[1] + 0.05) / (values[0] + 0.05)
    }
}
