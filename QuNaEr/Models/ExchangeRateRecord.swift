import Foundation
import SwiftData

@Model
final class ExchangeRateRecord {
    // Phase 2 migration-safe model: new exchange-rate cache rows do not alter existing persisted trips or expenses.
    @Attribute(.unique) var id: UUID
    var baseCurrencyCode: String
    var quoteCurrencyCode: String
    var rate: Double
    var rateDate: Date
    var sourceRaw: String
    var fetchedAt: Date
    var createdAt: Date
    var updatedAt: Date

    var source: ExchangeRateSource {
        get { ExchangeRateSource(rawValue: sourceRaw) ?? .unknown }
        set { sourceRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        baseCurrencyCode: String,
        quoteCurrencyCode: String,
        rate: Double,
        rateDate: Date,
        source: ExchangeRateSource = .unknown,
        fetchedAt: Date = .now,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.baseCurrencyCode = baseCurrencyCode
        self.quoteCurrencyCode = quoteCurrencyCode
        self.rate = rate
        self.rateDate = rateDate
        self.sourceRaw = source.rawValue
        self.fetchedAt = fetchedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

enum ExchangeRateSource: String, CaseIterable, Codable, Identifiable {
    case frankfurter
    case manual
    case cached
    case unknown

    var id: String { rawValue }
}
