import XCTest
import SwiftData
@testable import QuNaEr

final class MVPFoundationTests: XCTestCase {
    func testMoneyDecimalToMinorUnits() {
        XCTAssertEqual(
            MoneyUtilities.minorUnits(from: decimal("12.34"), currencyCode: "AUD"),
            1234
        )
        XCTAssertEqual(
            MoneyUtilities.minorUnits(from: decimal("12.345"), currencyCode: "AUD"),
            1235
        )
        XCTAssertEqual(
            MoneyUtilities.minorUnits(from: decimal("1234"), currencyCode: "JPY"),
            1234
        )
    }

    func testMoneyMinorUnitsToDecimal() {
        XCTAssertEqual(
            MoneyUtilities.decimal(fromMinorUnits: 1234, currencyCode: "AUD"),
            decimal("12.34")
        )
        XCTAssertEqual(
            MoneyUtilities.decimal(fromMinorUnits: 1234, currencyCode: "JPY"),
            decimal("1234")
        )
    }

    func testFormattedCurrencyUsesProvidedLocaleAndCurrency() {
        XCTAssertEqual(
            MoneyUtilities.formattedCurrency(
                minorUnits: 1234,
                currencyCode: "AUD",
                locale: Locale(identifier: "en_AU")
            ),
            "$12.34"
        )
        XCTAssertEqual(
            MoneyUtilities.formattedCurrency(
                minorUnits: 1234,
                currencyCode: "JPY",
                locale: Locale(identifier: "ja_JP")
            ),
            "¥1,234"
        )
    }

    func testCSVEncoderLeavesPlainFieldsUnquoted() {
        XCTAssertEqual(
            CSVEncoder.line(fields: ["Date", "Title", "Amount"]),
            "Date,Title,Amount"
        )
    }

    func testCSVEncoderEscapesCommaQuoteAndNewlineFields() {
        XCTAssertEqual(
            CSVEncoder.line(fields: ["Taxi, airport"]),
            "\"Taxi, airport\""
        )
        XCTAssertEqual(
            CSVEncoder.line(fields: ["He said \"yes\""]),
            "\"He said \"\"yes\"\"\""
        )
        XCTAssertEqual(
            CSVEncoder.line(fields: ["Line 1\nLine 2"]),
            "\"Line 1\nLine 2\""
        )
    }

    func testExpenseCategoryRawValueMapsToEnum() {
        let expense = Expense(
            title: "Airport train",
            amountMinorUnits: 1800,
            category: .transport
        )

        XCTAssertEqual(expense.categoryRaw, ExpenseCategory.transport.rawValue)
        XCTAssertEqual(expense.category, .transport)
    }

    func testExpenseCategoryInvalidRawValueFallsBackToOther() {
        let expense = Expense(
            title: "Unknown",
            amountMinorUnits: 100,
            category: .food
        )

        expense.categoryRaw = "unexpected-category"

        XCTAssertEqual(expense.category, .other)
    }

    func testExpensePhase2FieldsDefaultToMigrationSafeValues() {
        let expense = Expense(
            title: "Coffee",
            amountMinorUnits: 550,
            currencyCode: "USD"
        )

        XCTAssertNil(expense.ocrRawText)
        XCTAssertNil(expense.ocrParsedMerchantName)
        XCTAssertNil(expense.ocrParsedAmountMinorUnits)
        XCTAssertNil(expense.ocrParsedCurrencyCode)
        XCTAssertNil(expense.ocrParsedDate)
        XCTAssertNil(expense.ocrConfidence)
        XCTAssertNil(expense.ocrReviewedAt)
        XCTAssertNil(expense.exchangeRateToTripCurrency)
        XCTAssertNil(expense.convertedAmountMinorUnits)
        XCTAssertNil(expense.conversionDate)
        XCTAssertNil(expense.conversionSourceRaw)
        XCTAssertFalse(expense.isConversionManuallyOverridden)
        XCTAssertNil(expense.manualExchangeRateToTripCurrency)
    }

    func testExpenseAcceptsPhase2OCRAndConversionFields() {
        let paidAt = Date(timeIntervalSince1970: 1_772_345_600)
        let reviewedAt = Date(timeIntervalSince1970: 1_772_349_200)
        let conversionDate = Date(timeIntervalSince1970: 1_772_352_800)
        let expense = Expense(
            title: "Lunch",
            amountMinorUnits: 2400,
            currencyCode: "JPY",
            category: .food,
            paidAt: paidAt,
            ocrRawText: "Lunch 2400 JPY",
            ocrParsedMerchantName: "Station Cafe",
            ocrParsedAmountMinorUnits: 2400,
            ocrParsedCurrencyCode: "JPY",
            ocrParsedDate: paidAt,
            ocrConfidence: 0.91,
            ocrReviewedAt: reviewedAt,
            exchangeRateToTripCurrency: 0.0102,
            convertedAmountMinorUnits: 2448,
            conversionDate: conversionDate,
            conversionSourceRaw: ExchangeRateSource.frankfurter.rawValue,
            isConversionManuallyOverridden: true,
            manualExchangeRateToTripCurrency: 0.0103
        )

        XCTAssertEqual(expense.ocrRawText, "Lunch 2400 JPY")
        XCTAssertEqual(expense.ocrParsedMerchantName, "Station Cafe")
        XCTAssertEqual(expense.ocrParsedAmountMinorUnits, 2400)
        XCTAssertEqual(expense.ocrParsedCurrencyCode, "JPY")
        XCTAssertEqual(expense.ocrParsedDate, paidAt)
        XCTAssertEqual(expense.ocrConfidence, 0.91)
        XCTAssertEqual(expense.ocrReviewedAt, reviewedAt)
        XCTAssertEqual(expense.exchangeRateToTripCurrency, 0.0102)
        XCTAssertEqual(expense.convertedAmountMinorUnits, 2448)
        XCTAssertEqual(expense.conversionDate, conversionDate)
        XCTAssertEqual(expense.conversionSourceRaw, ExchangeRateSource.frankfurter.rawValue)
        XCTAssertTrue(expense.isConversionManuallyOverridden)
        XCTAssertEqual(expense.manualExchangeRateToTripCurrency, 0.0103)
    }

    func testExchangeRateRecordSourceMapsRawString() {
        let record = ExchangeRateRecord(
            baseCurrencyCode: "JPY",
            quoteCurrencyCode: "AUD",
            rate: 0.0102,
            rateDate: Date(timeIntervalSince1970: 1_772_345_600),
            source: .frankfurter
        )

        XCTAssertEqual(record.sourceRaw, ExchangeRateSource.frankfurter.rawValue)
        XCTAssertEqual(record.source, .frankfurter)

        record.sourceRaw = "unexpected-source"

        XCTAssertEqual(record.source, .unknown)

        record.source = .manual

        XCTAssertEqual(record.sourceRaw, ExchangeRateSource.manual.rawValue)
    }

    func testAppModelContainerStoresExchangeRateRecord() throws {
        let container = try AppModelContainerFactory.makeInMemoryContainer()
        let context = ModelContext(container)
        let record = ExchangeRateRecord(
            baseCurrencyCode: "USD",
            quoteCurrencyCode: "AUD",
            rate: 1.51,
            rateDate: Date(timeIntervalSince1970: 1_772_345_600),
            source: .cached
        )

        context.insert(record)
        try context.save()

        let records = try context.fetch(FetchDescriptor<ExchangeRateRecord>())

        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.source, .cached)
    }

    private func decimal(_ value: String) -> Decimal {
        guard let decimal = Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")) else {
            XCTFail("Unable to create Decimal from \(value)")
            return .zero
        }

        return decimal
    }
}
