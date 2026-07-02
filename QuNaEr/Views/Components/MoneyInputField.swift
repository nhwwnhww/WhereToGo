import SwiftUI

struct MoneyInputField: View {
    enum CurrencyPlacement {
        case prefix
        case suffix
    }

    let title: String
    @Binding var text: String
    let currencyCode: String
    let placeholder: String
    let errorMessage: String?
    let accessibilityLabel: String
    let currencyPlacement: CurrencyPlacement
    let inputFont: Font

    init(
        _ title: String,
        text: Binding<String>,
        currencyCode: String,
        placeholder: String = "0.00",
        errorMessage: String? = nil,
        accessibilityLabel: String? = nil,
        currencyPlacement: CurrencyPlacement = .suffix,
        inputFont: Font = .body
    ) {
        self.title = title
        _text = text
        self.currencyCode = currencyCode
        self.placeholder = placeholder
        self.errorMessage = errorMessage
        self.accessibilityLabel = accessibilityLabel ?? title
        self.currencyPlacement = currencyPlacement
        self.inputFont = inputFont
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.xSmall) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack(spacing: AppTheme.Spacing.small) {
                if currencyPlacement == .prefix {
                    currencyLabel
                }

                TextField(placeholder, text: $text)
                    .font(inputFont)
                    .keyboardType(.decimalPad)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel(Text("\(accessibilityLabel)，币种 \(currencyCode.uppercased())"))

                if currencyPlacement == .suffix {
                    currencyLabel
                }
            }

            if let errorMessage, !errorMessage.isEmpty {
                Label(errorMessage, systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityLabel(Text(errorMessage))
            }
        }
    }

    private var currencyLabel: some View {
        Text(currencyCode.uppercased())
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, AppTheme.Spacing.xSmall)
            .padding(.vertical, AppTheme.Spacing.xxSmall)
            .background(
                AppTheme.Colors.elevatedBackground,
                in: RoundedRectangle(cornerRadius: AppTheme.Radius.small, style: .continuous)
            )
            .accessibilityHidden(true)
    }
}

#Preview {
    MoneyInputFieldPreview()
}

private struct MoneyInputFieldPreview: View {
    @State private var amount = "128.50"
    @State private var emptyAmount = ""

    var body: some View {
        Form {
            Section("Default") {
                MoneyInputField(
                    "Amount",
                    text: $amount,
                    currencyCode: "AUD",
                    accessibilityLabel: "Amount"
                )
            }

            Section("Error") {
                MoneyInputField(
                    "Budget",
                    text: $emptyAmount,
                    currencyCode: "CNY",
                    errorMessage: "请输入有效金额。",
                    accessibilityLabel: "Budget amount",
                    inputFont: .title2.weight(.semibold)
                )
            }
        }
    }
}
