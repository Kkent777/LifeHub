import SwiftUI

struct QuickAddView: View {
    @Environment(\.dismiss) private var dismiss
    // Category cards use one column at accessibility sizes rather than clipping subtitles.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var onSave: (UUID) -> Void = { _ in }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if dynamicTypeSize.isAccessibilitySize {
                        Text("Choose a category").font(.headline).foregroundStyle(Theme.ink)
                            .accessibilityAddTraits(.isHeader)
                    } else {
                        PlannerHeading(
                            title: "What would you like to add?",
                            subtitle: "Choose a category to get started."
                        )
                    }
                    LazyVGrid(
                        columns: dynamicTypeSize.isAccessibilitySize
                            ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 140), spacing: 14)],
                        spacing: 14
                    ) {
                        ForEach(LifeCategory.allCases) { category in
                            NavigationLink {
                                LifeItemFormView(
                                    category: category,
                                    onCancel: { dismiss() },
                                    onSave: { id in
                                        dismiss()
                                        onSave(id)
                                    }
                                )
                            } label: {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack {
                                        CategoryMark(category: category, size: 48)
                                        Spacer()
                                        Image(systemName: "arrow.up.right").font(.subheadline.weight(.medium))
                                            .foregroundStyle(category.color)
                                            .accessibilityHidden(true)
                                    }
                                    Text(category.rawValue).font(.title2.weight(.semibold)).foregroundStyle(Theme.ink)
                                    Text(category.subtitle).font(.footnote).foregroundStyle(.secondary)
                                }
                                .frame(
                                    maxWidth: .infinity,
                                    minHeight: dynamicTypeSize.isAccessibilitySize ? 100 : 134,
                                    alignment: .leading
                                )
                                .padding(18).background(Theme.surface, in: RoundedRectangle(cornerRadius: 20))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 20)
                                        .strokeBorder(category.color.opacity(0.18), lineWidth: 1)
                                )
                            }
                            .buttonStyle(PlannerPressStyle())
                            .accessibilityIdentifier("addCategory.\(category.rawValue)")
                        }
                    }
                }
                .padding(20)
            }
            .emeraldBackground().navigationTitle("Quick Add").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDragIndicator(.visible).presentationDetents([.large])
    }
}
