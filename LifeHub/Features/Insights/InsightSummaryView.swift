import SwiftUI

struct InsightSummaryView: View {
    let summary: InsightsSnapshot

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Period overview").font(.headline).accessibilityAddTraits(.isHeader)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    completionMetric
                    onTimeMetric
                }
            } else {
                HStack(alignment: .top, spacing: 20) {
                    completionMetric
                    onTimeMetric
                }
            }
            Text("\(summary.timeliness.known) of \(summary.totalCompleted) completions have a saved deadline.")
                .font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("insightsSample")
            Divider()
            Text("Compared with the previous period").font(.footnote).foregroundStyle(Theme.secondary)
            Text(
                "\(summary.comparison.previousTotal) previously · \(summary.comparison.countChange.formatted(.number.sign(strategy: .always()))) completions"
            )
            .font(.subheadline).accessibilityIdentifier("insightsComparison")
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 8) {
                    Text(
                        "\(summary.comparison.previousStart.formatted(date: .abbreviated, time: .omitted)) – \(summary.comparison.previousCutoff.formatted(date: .abbreviated, time: .shortened))"
                    )
                    if let difference = summary.comparison.rateChange {
                        Text(
                            "On-time share: \((difference * 100).formatted(.number.precision(.fractionLength(0)).sign(strategy: .always()))) percentage points"
                        )
                    } else {
                        Text("On-time comparison needs known deadlines in both periods.")
                    }
                    Text("An unfinished period is compared with the same elapsed part of the previous period.")
                }
                .font(.footnote).foregroundStyle(.secondary).padding(.top, 8)
            } label: {
                Text("Comparison details").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .font(.subheadline).accessibilityIdentifier("insightsComparisonDetails")

        }
    }

    private var completionMetric: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(summary.totalCompleted)").font(.largeTitle.weight(.semibold)).foregroundStyle(Theme.ink)
                .monospacedDigit()
            Text("Completed").font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var onTimeMetric: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(
                summary.timeliness.onTimeRate.map { $0.formatted(.percent.precision(.fractionLength(0))) }
                    ?? "Not available"
            )
            .font(.title.weight(.semibold)).foregroundStyle(Theme.ink).monospacedDigit()
            .accessibilityIdentifier("insightsOnTime")
            Text("On time").font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

}

struct InsightCategoryLegend: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        LazyVGrid(
            columns: dynamicTypeSize.isAccessibilitySize
                ? [GridItem(.flexible(), alignment: .leading)]
                : [GridItem(.adaptive(minimum: 115), alignment: .leading)],
            alignment: .leading,
            spacing: 8
        ) {
            ForEach(LifeCategory.allCases) { category in
                // Give the circular Routine symbol and text their full intrinsic height.
                HStack(spacing: 8) {
                    Image(systemName: category.symbol).frame(width: dynamicTypeSize.isAccessibilitySize ? nil : 20)
                        .accessibilityHidden(true)
                    Text(category.rawValue).fixedSize(horizontal: false, vertical: true)
                }
                .font(.footnote).foregroundStyle(category.color).padding(.vertical, 2)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
