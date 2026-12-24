import SwiftData

enum AppModelContainerFactory {
    static let schema = Schema([
        Trip.self,
        TripPlace.self,
        Expense.self,
        ExchangeRateRecord.self,
        PhotoEntry.self,
        NoteEntry.self,
        PhotoSpot.self,
        TripMember.self,
        ExpenseSplit.self
    ])

    static func makePersistentContainer() throws -> ModelContainer {
        try makeContainer(isStoredInMemoryOnly: false)
    }

    static func makeInMemoryContainer() throws -> ModelContainer {
        try makeContainer(isStoredInMemoryOnly: true)
    }

    private static func makeContainer(isStoredInMemoryOnly: Bool) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: isStoredInMemoryOnly
        )

        return try ModelContainer(
            for: schema,
            configurations: [configuration]
        )
    }
}
