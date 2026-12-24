import SwiftUI

struct CardContainer<Content: View>: View {
    private let padding: CGFloat
    private let cornerRadius: CGFloat
    private let content: () -> Content

    init(
        padding: CGFloat = AppTheme.Layout.cardPadding,
        cornerRadius: CGFloat = AppTheme.Radius.large,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .background(
                AppTheme.Colors.cardBackground,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(AppTheme.Colors.border, lineWidth: 0.75)
            }
    }
}

#Preview {
    ZStack {
        AppTheme.Colors.screenBackground.ignoresSafeArea()

        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.xSmall) {
                Text("Tasmania Road Trip")
                    .font(.headline)
                Text("5 places planned")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
    }
}
