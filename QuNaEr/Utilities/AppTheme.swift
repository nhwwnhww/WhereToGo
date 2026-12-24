import Foundation
import SwiftUI
import UIKit

enum BrandColor {
    // VEYO 微影核心色板
    static let tiffanyBlue = Color(red: 10.0 / 255.0, green: 186.0 / 255.0, blue: 181.0 / 255.0) // #0ABAB5
    static let mistMint = Color(red: 217.0 / 255.0, green: 242.0 / 255.0, blue: 240.0 / 255.0)    // #D9F2F0
    static let cloudWhite = Color(red: 248.0 / 255.0, green: 250.0 / 255.0, blue: 250.0 / 255.0)  // #F8FAFA
    static let matteAluminum = Color(red: 216.0 / 255.0, green: 223.0 / 255.0, blue: 226.0 / 255.0) // #D8DFE2
    static let slateGray = Color(red: 78.0 / 255.0, green: 93.0 / 255.0, blue: 102.0 / 255.0)     // #4E5D66
    static let deepGraphite = Color(red: 24.0 / 255.0, green: 27.0 / 255.0, blue: 29.0 / 255.0)   // #181B1D
    static let matteCharcoal = Color(red: 36.0 / 255.0, green: 41.0 / 255.0, blue: 45.0 / 255.0)  // #24292D
    static let deepSlate = Color(red: 50.0 / 255.0, green: 57.0 / 255.0, blue: 63.0 / 255.0)      // #32393F

    // 兼容现有调用方的语义品牌色（全面统一为微影色调）
    static let primaryBlue = tiffanyBlue
    static let landscapeTeal = Color(red: 8.0 / 255.0, green: 158.0 / 255.0, blue: 153.0 / 255.0)
    static let portraitCoral = Color(red: 235.0 / 255.0, green: 112.0 / 255.0, blue: 96.0 / 255.0)
    static let goldenAmber = Color(red: 232.0 / 255.0, green: 156.0 / 255.0, blue: 38.0 / 255.0)
    static let twilightIndigo = Color(red: 74.0 / 255.0, green: 112.0 / 255.0, blue: 148.0 / 255.0)

    static let launchBackground = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 24.0 / 255.0, green: 27.0 / 255.0, blue: 29.0 / 255.0, alpha: 1.0)
            : UIColor(red: 248.0 / 255.0, green: 250.0 / 255.0, blue: 250.0 / 255.0, alpha: 1.0)
    })

    static let launchTint = mistMint

    static let heroGradient = LinearGradient(
        colors: [
            Color(red: 10.0 / 255.0, green: 186.0 / 255.0, blue: 181.0 / 255.0),
            Color(red: 9.0 / 255.0, green: 132.0 / 255.0, blue: 130.0 / 255.0)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let studioBannerGradient = LinearGradient(
        colors: [
            Color(red: 30.0 / 255.0, green: 42.0 / 255.0, blue: 46.0 / 255.0),
            Color(red: 18.0 / 255.0, green: 62.0 / 255.0, blue: 64.0 / 255.0),
            Color(red: 10.0 / 255.0, green: 134.0 / 255.0, blue: 131.0 / 255.0)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let goldenGradient = LinearGradient(
        colors: [
            Color(red: 232.0 / 255.0, green: 156.0 / 255.0, blue: 38.0 / 255.0),
            Color(red: 214.0 / 255.0, green: 94.0 / 255.0, blue: 54.0 / 255.0)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let twilightGradient = LinearGradient(
        colors: [
            Color(red: 36.0 / 255.0, green: 49.0 / 255.0, blue: 60.0 / 255.0),
            Color(red: 12.0 / 255.0, green: 118.0 / 255.0, blue: 116.0 / 255.0)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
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
        static let medium: CGFloat = 14
        static let large: CGFloat = 18
        static let xLarge: CGFloat = 24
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
        /// 柔和云白 (#F8FAFA) / 深空石墨 (#181B1D)，深色模式杜绝纯黑
        static var screenBackground: Color {
            Color(uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(red: 24.0 / 255.0, green: 27.0 / 255.0, blue: 29.0 / 255.0, alpha: 1.0)
                    : UIColor(red: 248.0 / 255.0, green: 250.0 / 255.0, blue: 250.0 / 255.0, alpha: 1.0)
            })
        }

        /// 纯白工作台面板 / 雾面炭灰 (#24292D)
        static var cardBackground: Color {
            Color(uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(red: 36.0 / 255.0, green: 41.0 / 255.0, blue: 45.0 / 255.0, alpha: 1.0)
                    : UIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
            })
        }

        /// 轻雾薄荷浅底 (#EEF6F6) / 深邃板岩 (#32393F)
        static var elevatedBackground: Color {
            Color(uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(red: 50.0 / 255.0, green: 57.0 / 255.0, blue: 63.0 / 255.0, alpha: 1.0)
                    : UIColor(red: 238.0 / 255.0, green: 245.0 / 255.0, blue: 245.0 / 255.0, alpha: 1.0)
            })
        }

        /// 轻雾薄荷选中柔底 (#D9F2F0) / 深空蒂芙尼柔底
        static var mintTintSurface: Color {
            Color(uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(red: 10.0 / 255.0, green: 186.0 / 255.0, blue: 181.0 / 255.0, alpha: 0.16)
                    : UIColor(red: 217.0 / 255.0, green: 242.0 / 255.0, blue: 240.0 / 255.0, alpha: 0.78)
            })
        }

        /// 雾面铝灰 (#D8DFE2) / 深邃板岩 (#32393F) 精密描边
        static var border: Color {
            Color(uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(red: 64.0 / 255.0, green: 73.0 / 255.0, blue: 80.0 / 255.0, alpha: 0.65)
                    : UIColor(red: 216.0 / 255.0, green: 223.0 / 255.0, blue: 226.0 / 255.0, alpha: 0.85)
            })
        }

        /// 理性岩灰 (#4E5D66) / 雾面浅灰
        static var secondaryText: Color {
            Color(uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(red: 164.0 / 255.0, green: 176.0 / 255.0, blue: 184.0 / 255.0, alpha: 1.0)
                    : UIColor(red: 78.0 / 255.0, green: 93.0 / 255.0, blue: 102.0 / 255.0, alpha: 1.0)
            })
        }
    }

    enum DateFormats {
        static let shortDate = Date.FormatStyle.dateTime.year().month(.abbreviated).day()
        static let numericDate = Date.FormatStyle.dateTime.year().month(.twoDigits).day(.twoDigits)
        static let dateTime = Date.FormatStyle.dateTime.year().month(.abbreviated).day().hour().minute()
        static let timeOnly = Date.FormatStyle.dateTime.hour().minute()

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

    func glassCard(cornerRadius: CGFloat = AppTheme.Radius.large) -> some View {
        self
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(BrandColor.tiffanyBlue.opacity(0.18), lineWidth: 0.75)
            }
            .shadow(color: .black.opacity(0.10), radius: 12, x: 0, y: 5)
    }
}
