import Foundation
import SwiftData

@Model
final class Trip {
    @Attribute(.unique) var id: UUID
    var name: String
    var destination: String
    var startDate: Date
    var endDate: Date
    var budgetMinorUnits: Int
    var currencyCode: String
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .cascade) var places: [TripPlace]
    @Relationship(deleteRule: .cascade) var expenses: [Expense]
    @Relationship(deleteRule: .cascade) var photos: [PhotoEntry]
    @Relationship(deleteRule: .cascade) var notes: [NoteEntry]

    var totalSpentMinorUnits: Int {
        expenses.reduce(0) { total, expense in
            total + expense.amountMinorUnits
        }
    }

    var budgetUsageRatio: Double? {
        guard budgetMinorUnits > 0 else {
            return nil
        }

        return Double(totalSpentMinorUnits) / Double(budgetMinorUnits)
    }

    init(
        id: UUID = UUID(),
        name: String,
        destination: String = "",
        startDate: Date,
        endDate: Date,
        budgetMinorUnits: Int = 0,
        currencyCode: String = "USD",
        createdAt: Date = .now,
        updatedAt: Date = .now,
        places: [TripPlace] = [],
        expenses: [Expense] = [],
        photos: [PhotoEntry] = [],
        notes: [NoteEntry] = []
    ) {
        self.id = id
        self.name = name
        self.destination = destination
        self.startDate = startDate
        self.endDate = endDate
        self.budgetMinorUnits = budgetMinorUnits
        self.currencyCode = currencyCode
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.places = places
        self.expenses = expenses
        self.photos = photos
        self.notes = notes
    }
}
