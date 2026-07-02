import SwiftUI

struct SectionHeaderView<Accessory: View>: View {
    let title: String
    let subtitle: String?
    private let accessory: () -> Accessory

    init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder accessory: @escaping () -> Accessory
    ) {
        self.title = title
        self.subtitle = subtitle
        self.accessory = accessory
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: AppTheme.Spacing.small)

            accessory()
        }
        .accessibilityElement(children: .combine)
    }
}

extension SectionHeaderView where Accessory == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) {
            EmptyView()
        }
    }
}

#Preview("Plain") {
    SectionHeaderView(title: "Upcoming Places", subtitle: "3 planned stops")
        .padding()
}

#Preview("With Accessory") {
    SectionHeaderView(title: "Expenses", subtitle: "This trip") {
        Text("AUD")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
    }
    .padding()
}

