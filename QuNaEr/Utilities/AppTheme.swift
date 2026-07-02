import Foundation
import SwiftUI
import UIKit

enum BrandColor {
    static let primaryBlue = Color(red: 47.0 / 255.0, green: 107.0 / 255.0, blue: 1.0)
    static let launchBackground = Color.white
    static let launchTint = Color(red: 245.0 / 255.0, green: 249.0 / 255.0, blue: 1.0)
}

enum AppTheme {
    enum Spacing {
        static let xxSmall: CGFloat = 4
        static let xSmall: CGFloat = 8
        static let small: CGFloat = 12
        static let medium: CGFloat = 16
        static let large: CGFloat = 24
        static let xLarge: CGFloat = 32
    }

    enum Radius {
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let large: CGFloat = 16
    }

    enum Layout {
        static let cardPadding: CGFloat = Spacing.medium
        static let compactCardPadding: CGFloat = Spacing.small
        static let minimumTapTarget: CGFloat = 44
    }

    enum IconSize {
        static let small: CGFloat = 16
        static let medium: CGFloat = 22
        static let large: CGFloat = 36
    }

    enum Colors {
        static var screenBackground: Color { Color(uiColor: .systemGroupedBackground) }
        static var cardBackground: Color { Color(uiColor: .secondarySystemGroupedBackground) }
        static var elevatedBackground: Color { Color(uiColor: .tertiarySystemGroupedBackground) }
        static var border: Color { Color(uiColor: .separator).opacity(0.35) }
        static var secondaryText: Color { Color(uiColor: .secondaryLabel) }
    }

    enum DateFormats {
        static let shortDate = Date.FormatStyle.dateTime.year().month(.abbreviated).day()
        static let numericDate = Date.FormatStyle.dateTime.year().month(.twoDigits).day(.twoDigits)
        static let dateTime = Date.FormatStyle.dateTime.year().month(.abbreviated).day().hour().minute()

        static func string(_ date: Date, format: Date.FormatStyle = shortDate) -> String {
            date.formatted(format)
        }
    }

    enum Currency {
        static func formatted(
            minorUnits: Int,
            currencyCode: String,
            locale: Locale = .current
        ) -> String {
            MoneyUtilities.formattedCurrency(
                minorUnits: minorUnits,
                currencyCode: currencyCode,
                locale: locale
            )
        }

        static func decimal(fromMinorUnits minorUnits: Int, currencyCode: String) -> Decimal {
            MoneyUtilities.decimal(fromMinorUnits: minorUnits, currencyCode: currencyCode)
        }

        static func minorUnits(from amount: Decimal, currencyCode: String) -> Int {
            MoneyUtilities.minorUnits(from: amount, currencyCode: currencyCode)
        }
    }
}

extension View {
    func accessibilityTapTarget() -> some View {
        frame(
            minWidth: AppTheme.Layout.minimumTapTarget,
            minHeight: AppTheme.Layout.minimumTapTarget
        )
        .contentShape(Rectangle())
    }
}
