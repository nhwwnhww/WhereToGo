import SwiftUI

struct EmptyStateView: View {
    let title: String
    let message: String?
    let systemImage: String
    let actionTitle: String?
    let actionAccessibilityLabel: String?
    let action: (() -> Void)?

    init(
        title: String,
        message: String? = nil,
        systemImage: String = "tray",
        actionTitle: String? = nil,
        actionAccessibilityLabel: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.title = title
        self.message = message
        self.systemImage = systemImage
        self.actionTitle = actionTitle
        self.actionAccessibilityLabel = actionAccessibilityLabel
        self.action = action
    }

    var body: some View {
        VStack(spacing: AppTheme.Spacing.medium) {
            Image(systemName: systemImage)
                .font(.system(size: AppTheme.IconSize.large, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            VStack(spacing: AppTheme.Spacing.xSmall) {
                Text(title)
                    .font(.headline)
                    .multilineTextAlignment(.center)

                if let message {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }

            if let actionTitle, let action {
                PrimaryActionButton(
                    actionTitle,
                    accessibilityLabel: actionAccessibilityLabel ?? actionTitle,
                    action: action
                )
                .frame(maxWidth: 260)
            }
        }
        .padding(AppTheme.Spacing.large)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Basic") {
    EmptyStateView(
        title: "No trips yet",
        message: "Create a trip to start planning places, costs, photos, and notes.",
        systemImage: "map"
    )
    .padding()
}

#Preview("With Action") {
    EmptyStateView(
        title: "No expenses",
        message: "Add spending records to track your trip budget.",
        systemImage: "creditcard",
        actionTitle: "Add Expense",
        actionAccessibilityLabel: "Add a new expense"
    ) {}
    .padding()
}

