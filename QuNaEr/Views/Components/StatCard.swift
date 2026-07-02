import SwiftUI

struct StatCard: View {
    let title: String
    let value: String
    let subtitle: String?
    let systemImage: String?
    let accessibilityLabel: String?

    init(
        title: String,
        value: String,
        subtitle: String? = nil,
        systemImage: String? = nil,
        accessibilityLabel: String? = nil
    ) {
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.accessibilityLabel = accessibilityLabel
    }

    var body: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                HStack(alignment: .center, spacing: AppTheme.Spacing.xSmall) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .imageScale(.medium)
                            .frame(width: AppTheme.IconSize.medium, height: AppTheme.IconSize.medium)
                            .foregroundStyle(.tint)
                            .accessibilityHidden(true)
                    }

                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(value)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)

                if let subtitle {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityLabel ?? defaultAccessibilityLabel))
    }

    private var defaultAccessibilityLabel: String {
        [title, value, subtitle]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
}

#Preview {
    ZStack {
        AppTheme.Colors.screenBackground.ignoresSafeArea()

        VStack(spacing: AppTheme.Spacing.medium) {
            StatCard(
                title: "Total Spent",
                value: AppTheme.Currency.formatted(minorUnits: 128450, currencyCode: "AUD"),
                subtitle: "42% of budget",
                systemImage: "chart.pie"
            )

            StatCard(
                title: "Places",
                value: "12",
                subtitle: "5 visited",
                systemImage: "mappin.and.ellipse"
            )
        }
        .padding()
    }
}
