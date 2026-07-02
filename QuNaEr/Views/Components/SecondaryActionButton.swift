import SwiftUI

struct SecondaryActionButton: View {
    let title: String
    let systemImage: String?
    let accessibilityLabel: String
    let isDisabled: Bool
    let action: () -> Void

    init(
        _ title: String,
        systemImage: String? = nil,
        accessibilityLabel: String? = nil,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.accessibilityLabel = accessibilityLabel ?? title
        self.isDisabled = isDisabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: AppTheme.Spacing.xSmall) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .imageScale(.medium)
                        .frame(width: AppTheme.IconSize.medium, height: AppTheme.IconSize.medium)
                }

                Text(title)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: AppTheme.Layout.minimumTapTarget)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.medium))
        .controlSize(.large)
        .disabled(isDisabled)
        .accessibilityLabel(Text(accessibilityLabel))
    }
}

#Preview {
    VStack(spacing: AppTheme.Spacing.medium) {
        SecondaryActionButton("Export CSV", systemImage: "square.and.arrow.up", accessibilityLabel: "Export trip as CSV") {}
        SecondaryActionButton("Disabled", systemImage: "lock", accessibilityLabel: "Disabled secondary action", isDisabled: true) {}
    }
    .padding()
}
