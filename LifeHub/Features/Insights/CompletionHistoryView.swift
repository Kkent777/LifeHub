// Resolve current models by identity so a deleted completion cannot leave a stale detail destination.
import SwiftUI
import SwiftData

struct CompletionHistoryView: View {
    let records: [CompletionRecord]
    let selectedDate: Date?
    let items: [LifeItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(
                selectedDate.map { "Completed on \($0.formatted(date: .abbreviated, time: .omitted))" }
                    ?? "Completed in this period"
            )
            .font(.headline).accessibilityIdentifier("completionHistoryHeading")
            .accessibilityAddTraits(.isHeader)
            Text("\(records.count) records").font(.subheadline).foregroundStyle(.secondary)
                .accessibilityIdentifier("completionHistoryCount")
            if records.isEmpty {
                Text("No completed items match this selection.").foregroundStyle(.secondary)
                    .accessibilityIdentifier("completionHistoryEmpty")
            }
            ForEach(records) { record in
                if let item = items.first(where: { $0.id == record.id && $0.modelContext != nil }) {
                    NavigationLink {
                        LifeItemDetailView(item: item)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: record.category.symbol).foregroundStyle(record.category.color)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(record.title).foregroundStyle(.primary)
                                Text(
                                    "\(record.category.rawValue) · \(record.completedAt.formatted(date: .abbreviated, time: .shortened))"
                                )
                                .font(.footnote).foregroundStyle(.secondary)
                                Label(record.status.rawValue, systemImage: record.status.symbol).font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("completionRecord.\(record.id.uuidString)")
                    Divider()
                }
            }
        }
    }
}
