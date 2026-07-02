import Foundation

enum MoneyUtilities {
    static func decimal(fromMinorUnits minorUnits: Int, currencyCode: String) -> Decimal {
        decimal(fromMinorUnits: minorUnits, fractionDigits: fractionDigits(for: currencyCode))
    }

    static func decimal(fromMinorUnits minorUnits: Int, fractionDigits: Int = 2) -> Decimal {
        Decimal(minorUnits) / powerOfTen(fractionDigits)
    }

    static func minorUnits(from amount: Decimal, currencyCode: String) -> Int {
        minorUnits(from: amount, fractionDigits: fractionDigits(for: currencyCode))
    }

    static func minorUnits(from amount: Decimal, fractionDigits: Int = 2) -> Int {
        var scaled = amount * powerOfTen(fractionDigits)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }

    static func formattedCurrency(
        minorUnits: Int,
        currencyCode: String,
        locale: Locale = .current
    ) -> String {
        let amount = decimal(fromMinorUnits: minorUnits, currencyCode: currencyCode)
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .currency
        formatter.currencyCode = currencyCode
        formatter.minimumFractionDigits = fractionDigits(for: currencyCode)
        formatter.maximumFractionDigits = fractionDigits(for: currencyCode)

        return formatter.string(from: NSDecimalNumber(decimal: amount)) ?? "\(currencyCode) \(amount)"
    }

    static func decimal(fromUserInput text: String, locale: Locale = .current) -> Decimal? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.generatesDecimalNumbers = true

        if let decimalNumber = formatter.number(from: trimmed) as? NSDecimalNumber {
            return decimalNumber.decimalValue
        }

        var normalized = trimmed
        if let decimalSeparator = locale.decimalSeparator, decimalSeparator != "." {
            normalized = normalized.replacingOccurrences(of: decimalSeparator, with: ".")
        }
        normalized = normalized.replacingOccurrences(of: ",", with: ".")

        return Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX"))
    }

    static func inputText(
        fromMinorUnits minorUnits: Int,
        currencyCode: String,
        locale: Locale = .current
    ) -> String {
        let amount = decimal(fromMinorUnits: minorUnits, currencyCode: currencyCode)
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = fractionDigits(for: currencyCode)
        formatter.usesGroupingSeparator = false

        return formatter.string(from: NSDecimalNumber(decimal: amount)) ?? "\(amount)"
    }

    static func fractionDigits(for currencyCode: String) -> Int {
        switch currencyCode.uppercased() {
        case "BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG", "RWF", "UGX", "VND", "VUV", "XAF", "XOF", "XPF":
            0
        case "BHD", "JOD", "KWD", "OMR", "TND":
            3
        default:
            2
        }
    }

    private static func powerOfTen(_ exponent: Int) -> Decimal {
        guard exponent > 0 else { return 1 }
        return (0..<exponent).reduce(Decimal(1)) { value, _ in
            value * 10
        }
    }
}
