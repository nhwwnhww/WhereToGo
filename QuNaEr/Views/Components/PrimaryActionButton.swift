import SwiftUI

struct PrimaryActionButton: View {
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
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.medium))
        .controlSize(.large)
        .disabled(isDisabled)
        .accessibilityLabel(Text(accessibilityLabel))
    }
}

#Preview {
    VStack(spacing: AppTheme.Spacing.medium) {
        PrimaryActionButton("Add Trip", systemImage: "plus", accessibilityLabel: "Add a new trip") {}
        PrimaryActionButton("Disabled", systemImage: "lock", accessibilityLabel: "Disabled primary action", isDisabled: true) {}
    }
    .padding()
}
