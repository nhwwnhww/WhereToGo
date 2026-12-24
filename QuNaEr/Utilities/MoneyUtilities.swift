import Foundation

enum MoneyUtilities {
    // 线程安全的 NumberFormatter 复用池，消除每次渲染重复构建 ICU 格式器的 CPU 开销
    private static let formatterLock = NSLock()
    private static var currencyFormatters: [String: NumberFormatter] = [:]
    private static var decimalParseFormatters: [String: NumberFormatter] = [:]
    private static var inputTextFormatters: [String: NumberFormatter] = [:]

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
        let digits = fractionDigits(for: currencyCode)
        let key = "\(locale.identifier)|\(currencyCode.uppercased())|\(digits)"

        formatterLock.lock()
        defer { formatterLock.unlock() }

        let formatter: NumberFormatter
        if let cached = currencyFormatters[key] {
            formatter = cached
        } else {
            let created = NumberFormatter()
            created.locale = locale
            created.numberStyle = .currency
            created.currencyCode = currencyCode
            created.minimumFractionDigits = digits
            created.maximumFractionDigits = digits
            currencyFormatters[key] = created
            formatter = created
        }

        return formatter.string(from: NSDecimalNumber(decimal: amount)) ?? "\(currencyCode) \(amount)"
    }

    static func decimal(fromUserInput text: String, locale: Locale = .current) -> Decimal? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let key = locale.identifier
        let parsedNumber: NSNumber?
        formatterLock.lock()
        let formatter: NumberFormatter
        if let cached = decimalParseFormatters[key] {
            formatter = cached
        } else {
            let created = NumberFormatter()
            created.locale = locale
            created.numberStyle = .decimal
            created.generatesDecimalNumbers = true
            decimalParseFormatters[key] = created
            formatter = created
        }
        parsedNumber = formatter.number(from: trimmed)
        formatterLock.unlock()

        if let decimalNumber = parsedNumber as? NSDecimalNumber {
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
        let digits = fractionDigits(for: currencyCode)
        let key = "\(locale.identifier)|\(digits)"

        formatterLock.lock()
        defer { formatterLock.unlock() }

        let formatter: NumberFormatter
        if let cached = inputTextFormatters[key] {
            formatter = cached
        } else {
            let created = NumberFormatter()
            created.locale = locale
            created.numberStyle = .decimal
            created.minimumFractionDigits = 0
            created.maximumFractionDigits = digits
            created.usesGroupingSeparator = false
            inputTextFormatters[key] = created
            formatter = created
        }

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
        switch exponent {
        case 0: return 1
        case 1: return 10
        case 2: return 100
        case 3: return 1000
        default:
            guard exponent > 0 else { return 1 }
            return (0..<exponent).reduce(Decimal(1)) { value, _ in
                value * 10
            }
        }
    }
}
