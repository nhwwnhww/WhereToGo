import Foundation
import SwiftData

@Model
final class Expense {
    @Attribute(.unique) var id: UUID
    var title: String
    var amountMinorUnits: Int
    var currencyCode: String
    var categoryRaw: String
    var paidAt: Date
    var notes: String
    var receiptImageFileName: String?

    // Phase 2 migration-safe additions: optional OCR fields preserve existing local Expense rows.
    var ocrRawText: String?
    var ocrParsedMerchantName: String?
    var ocrParsedAmountMinorUnits: Int?
    var ocrParsedCurrencyCode: String?
    var ocrParsedDate: Date?
    var ocrConfidence: Double?
    var ocrReviewedAt: Date?

    // Phase 2 migration-safe additions: optional conversion fields are populated only after exchange-rate lookup.
    var exchangeRateToTripCurrency: Double?
    var convertedAmountMinorUnits: Int?
    var conversionDate: Date?
    var conversionSourceRaw: String?

    // Phase 2 migration-safe additions: defaulted manual override flags keep existing expenses valid.
    var isConversionManuallyOverridden: Bool = false
    var manualExchangeRateToTripCurrency: Double?

    // Phase 6 migration-safe additions: Apple Pay auto-capture & natural-language triage flags.
    var sourceTag: String? = nil
    var needsTriage: Bool = false

    var createdAt: Date
    var updatedAt: Date

    var category: ExpenseCategory {
        get { ExpenseCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        title: String,
        amountMinorUnits: Int,
        currencyCode: String = "USD",
        category: ExpenseCategory = .other,
        paidAt: Date = .now,
        notes: String = "",
        receiptImageFileName: String? = nil,
        ocrRawText: String? = nil,
        ocrParsedMerchantName: String? = nil,
        ocrParsedAmountMinorUnits: Int? = nil,
        ocrParsedCurrencyCode: String? = nil,
        ocrParsedDate: Date? = nil,
        ocrConfidence: Double? = nil,
        ocrReviewedAt: Date? = nil,
        exchangeRateToTripCurrency: Double? = nil,
        convertedAmountMinorUnits: Int? = nil,
        conversionDate: Date? = nil,
        conversionSourceRaw: String? = nil,
        isConversionManuallyOverridden: Bool = false,
        manualExchangeRateToTripCurrency: Double? = nil,
        sourceTag: String? = nil,
        needsTriage: Bool = false,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.amountMinorUnits = amountMinorUnits
        self.currencyCode = currencyCode
        self.categoryRaw = category.rawValue
        self.paidAt = paidAt
        self.notes = notes
        self.receiptImageFileName = receiptImageFileName
        self.ocrRawText = ocrRawText
        self.ocrParsedMerchantName = ocrParsedMerchantName
        self.ocrParsedAmountMinorUnits = ocrParsedAmountMinorUnits
        self.ocrParsedCurrencyCode = ocrParsedCurrencyCode
        self.ocrParsedDate = ocrParsedDate
        self.ocrConfidence = ocrConfidence
        self.ocrReviewedAt = ocrReviewedAt
        self.exchangeRateToTripCurrency = exchangeRateToTripCurrency
        self.convertedAmountMinorUnits = convertedAmountMinorUnits
        self.conversionDate = conversionDate
        self.conversionSourceRaw = conversionSourceRaw
        self.isConversionManuallyOverridden = isConversionManuallyOverridden
        self.manualExchangeRateToTripCurrency = manualExchangeRateToTripCurrency
        self.sourceTag = sourceTag
        self.needsTriage = needsTriage
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

enum OCRStatus: String, CaseIterable, Codable, Identifiable {
    case notStarted
    case processing
    case succeeded
    case failed
    case needsReview

    var id: String { rawValue }
}
