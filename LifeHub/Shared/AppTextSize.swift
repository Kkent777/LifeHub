import SwiftUI

enum AppTextSize: Int, CaseIterable, Identifiable {
    case small, medium, large

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        }
    }

    func resolved(relativeTo systemSize: DynamicTypeSize) -> DynamicTypeSize {
        let sizes = DynamicTypeSize.allCases.sorted()
        guard let index = sizes.firstIndex(of: systemSize) else { return systemSize }
        // Keep the system preference as the baseline, including its accessibility range.
        let minimum = systemSize.isAccessibilitySize ? sizes.firstIndex(of: .accessibility1)! : 0
        let adjusted = max(minimum, min(index + (rawValue - 1) * 2, sizes.count - 1))
        return sizes[adjusted]
    }
}
