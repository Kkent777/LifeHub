import SwiftUI
import UIKit

enum Theme {
    static let accent = Color("AccentColor")
    static let background = adaptive(light: 0xEAF4E6, dark: 0x071E18)
    static let surface = adaptive(light: 0xFBFDF8, dark: 0x16352C)
    static let ink = adaptive(light: 0x142D24, dark: 0xF1F7F2)
    static let secondary = adaptive(light: 0x3F5B49, dark: 0xB4C9BF)
    static let border = adaptive(light: 0xBDD8BE, dark: 0x3C5C4D)
    static let calendar = adaptive(light: 0xDDEBD6, dark: 0x263E30)
    static let sky = adaptive(light: 0xE0EEDD, dark: 0x193B32)
    static let onAccent = adaptive(light: 0xFFFFFF, dark: 0x09271D)
    static let cornerRadius: CGFloat = 20
    static let warning = adaptive(light: 0x805114, dark: 0xEBC991)
    static let danger = adaptive(light: 0xA43828, dark: 0xFFA66E)

    static func adaptive(light: Int, dark: Int) -> Color {
        Color(
            uiColor: UIColor { traits in
                let hex = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(
                    red: CGFloat((hex >> 16) & 255) / 255,
                    green: CGFloat((hex >> 8) & 255) / 255,
                    blue: CGFloat(hex & 255) / 255,
                    alpha: 1
                )
            }
        )
    }
}

extension LifeCategory {
    var color: Color {
        switch self {
        case .task: Theme.accent
        case .bill: Theme.warning
        case .expiry: Theme.adaptive(light: 0x3B6390, dark: 0xAACDED)
        case .routine: Theme.adaptive(light: 0x246B53, dark: 0x9ADBBF)
        }
    }

    var wash: Color {
        switch self {
        case .task: Theme.adaptive(light: 0xE0EEE7, dark: 0x21473A)
        case .bill: Theme.adaptive(light: 0xEFE8D9, dark: 0x373C28)
        case .expiry: Theme.adaptive(light: 0xE3ECF4, dark: 0x233C46)
        case .routine: Theme.adaptive(light: 0xE0EEE6, dark: 0x204235)
        }
    }
}

struct HubCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    var tint: Color = .clear

    @ViewBuilder var content: Content
    var body: some View {
        content.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(Theme.surface)
                    .shadow(color: scheme == .light ? Theme.ink.opacity(0.055) : .clear, radius: 14, y: 6)
            }
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius)
                    .strokeBorder(tint == .clear ? Theme.border.opacity(0.65) : tint.opacity(0.3), lineWidth: 1)
            )
    }
}

struct EmptyState: View {
    let title: String
    let symbol: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 32, weight: .medium)).foregroundStyle(Theme.accent)
                .frame(width: 76, height: 76).background(LifeCategory.task.wash, in: RoundedRectangle(cornerRadius: 26))
                .accessibilityHidden(true)
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
            Text(message).font(.subheadline).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 24)
    }
}

struct CategoryMark: View {
    let category: LifeCategory
    var size: CGFloat = 42
    var completed = false
    var symbol: String? = nil

    var body: some View {
        Image(systemName: completed ? "checkmark.circle.fill" : (symbol ?? category.symbol))
            .font(.system(size: size * 0.46, weight: .semibold)).foregroundStyle(category.color)
            .frame(width: size, height: size).background(category.wash, in: RoundedRectangle(cornerRadius: size * 0.32))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.32).strokeBorder(category.color.opacity(0.25), lineWidth: 1)
            )
            .accessibilityHidden(true)
    }
}

struct PlannerHeading: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.title2.weight(.semibold)).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
            Text(subtitle).font(.subheadline).foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct HubSectionHeading: View {
    let title: String
    var count: Int? = nil
    var color: Color = Theme.accent

    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(Theme.ink)
            if let count {
                Text("\(count)").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(color)
                    .padding(.horizontal, 9).padding(.vertical, 4).background(color.opacity(0.1), in: Capsule())
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// Feedback follows a press, honours Reduce Motion, and never animates data independently.
struct PlannerPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct PlannerCapsuleStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var selected = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.medium)).padding(.horizontal, 14).frame(minHeight: 44)
            .foregroundStyle(selected ? Theme.onAccent : (enabled ? Theme.ink : Theme.secondary))
            .background(selected ? Theme.accent : Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Color.clear : Theme.border, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.78 : (enabled ? 1 : 0.55))
    }
}

extension View {
    func plannerListBackground() -> some View {
        scrollContentBackground(.hidden).background(EmeraldBackdrop(subdued: true)).listSectionSpacing(16)
            .listRowSeparatorTint(Theme.border).environment(\.defaultMinListRowHeight, 50)
    }

    func emeraldBackground(subdued: Bool = true) -> some View { background(EmeraldBackdrop(subdued: subdued)) }
}

struct AddItemButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                Text("Add")
            }
            .font(.body.weight(.medium))
        }
        .frame(minWidth: 44, minHeight: 44).accessibilityLabel("Add item").accessibilityIdentifier("quickAdd")
    }
}

// Raster atmosphere is decorative; every label and control remains native and accessible.
struct EmeraldBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var subdued = false

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Theme.background
                if scheme == .light {
                    LinearGradient(
                        colors: [
                            Color(red: 220.0 / 255.0, green: 238.0 / 255.0, blue: 219.0 / 255.0), Theme.background,
                            Color(red: 243.0 / 255.0, green: 248.0 / 255.0, blue: 238.0 / 255.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
                if !reduceTransparency {
                    Image("EmeraldAtmosphere").resizable().scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height).clipped()
                        .blendMode(scheme == .light ? .overlay : .normal)
                        .opacity(scheme == .dark ? (subdued ? 0.22 : 1) : (subdued ? 0.22 : 0.48))
                }
            }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct EmeraldPrimaryStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold)).foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Theme.accent.opacity(configuration.isPressed ? 0.8 : 1), in: Capsule())
    }
}
