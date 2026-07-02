import Foundation

enum ExportService {
    static func exportExpensesCSV(for trip: Trip) throws -> URL {
        let rows = expenseRows(for: trip)
        let csvText = rows
            .map { CSVEncoder.line(fields: $0) }
            .joined(separator: "\n")

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(expensesFileName(for: trip))

        try csvText.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func expenseRows(for trip: Trip) -> [[String]] {
        let header = [
            "Date",
            "Title",
            "Category",
            "Amount",
            "Currency",
            "Notes",
            "ReceiptImageFileName"
        ]

        let expenseRows = trip.expenses
            .sorted { lhs, rhs in
                lhs.paidAt > rhs.paidAt
            }
            .map { expense in
                [
                    dateString(expense.paidAt),
                    expense.title,
                    expense.category.displayName,
                    amountString(
                        minorUnits: expense.amountMinorUnits,
                        currencyCode: expense.currencyCode
                    ),
                    expense.currencyCode,
                    expense.notes,
                    expense.receiptImageFileName ?? ""
                ]
            }

        return [header] + expenseRows
    }

    private static func expensesFileName(for trip: Trip, date: Date = .now) -> String {
        "\(safeFileNameComponent(from: trip.name))-expenses-\(fileNameDateString(date)).csv"
    }

    private static func safeFileNameComponent(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseName = trimmed.isEmpty ? "trip" : trimmed
        let invalidCharacters = CharacterSet(charactersIn: "/\\?%*|\"<>:\n\r\t")
        let safeParts = baseName
            .components(separatedBy: invalidCharacters)
            .joined(separator: "-")
            .replacingOccurrences(of: #"\s+"#, with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: ".- "))

        let limited = String(safeParts.prefix(80))
        return limited.isEmpty ? "trip" : limited
    }

    private static func dateString(_ date: Date) -> String {
        csvDateFormatter.string(from: date)
    }

    private static func fileNameDateString(_ date: Date) -> String {
        fileNameDateFormatter.string(from: date)
    }

    private static func amountString(minorUnits: Int, currencyCode: String) -> String {
        let amount = MoneyUtilities.decimal(
            fromMinorUnits: minorUnits,
            currencyCode: currencyCode
        )
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = MoneyUtilities.fractionDigits(for: currencyCode)
        formatter.maximumFractionDigits = MoneyUtilities.fractionDigits(for: currencyCode)

        return formatter.string(from: NSDecimalNumber(decimal: amount))
            ?? NSDecimalNumber(decimal: amount).stringValue
    }

    private static let csvDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    private static let fileNameDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmm"
        return formatter
    }()
}

enum CSVEncoder {
    static func line(fields: [String]) -> String {
        fields.map(escapedField).joined(separator: ",")
    }

    private static func escapedField(_ value: String) -> String {
        let escapedValue = value.replacingOccurrences(of: "\"", with: "\"\"")
        let needsQuotes = escapedValue.contains(",")
            || escapedValue.contains("\"")
            || escapedValue.contains("\n")
            || escapedValue.contains("\r")

        return needsQuotes ? "\"\(escapedValue)\"" : escapedValue
    }
}
