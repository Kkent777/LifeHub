import SwiftUI
import SwiftData

struct LifeItemRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let item: LifeItem
    var compact = false

    var body: some View {
        Group {
            if item.modelContext != nil {
                if compact && !dynamicTypeSize.isAccessibilitySize { compactContent } else { content }
            }
        }
    }

    // The dashboard prioritises title, category/value and deadline; full metadata stays in Life/details.
    private var compactContent: some View {
        HStack(alignment: .center, spacing: 12) {
            CategoryMark(category: item.category, size: 36, completed: item.isCompleted)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.title).font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(
                    item.category.rawValue
                        + (item.amount.map { " · " + $0.formatted(.currency(code: item.currencyCode ?? "AUD")) } ?? "")
                )
                .font(.footnote).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 0)
            Text(
                item.dueDate.formatted(
                    date: Calendar.current.isDateInToday(item.dueDate) ? .omitted : .abbreviated,
                    time: .shortened
                )
            )
            .font(.footnote).foregroundStyle(Theme.secondary).multilineTextAlignment(.trailing)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
    }

    private var content: some View {
        HStack(alignment: .top, spacing: 12) {
            CategoryMark(category: item.category, size: compact ? 36 : 40, completed: item.isCompleted)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.title).font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                Text(
                    "Due \(item.dueDate.formatted(date: compact && Calendar.current.isDateInToday(item.dueDate) ? .omitted : .abbreviated, time: .shortened))"
                )
                .font(.footnote).foregroundStyle(Theme.secondary)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { metadata }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 4) { metadata }
                }
                .font(.footnote).foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let amount = item.amount {
                    Text(amount, format: .currency(code: item.currencyCode ?? "AUD"))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(item.category.color)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder private var metadata: some View {
        Text(item.category.rawValue)
        if item.priority == .high { Label("High", systemImage: "flag.fill").foregroundStyle(Theme.danger) }
        if item.weatherReminder?.isEnabled == true { Label("Weather", systemImage: "cloud.sun") }
        if item.recurrence != .none { Label(item.recurrence.rawValue, systemImage: "repeat") }
    }
}
