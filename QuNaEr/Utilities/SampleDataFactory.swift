import Foundation
import SwiftData

@MainActor
enum SampleDataFactory {
    static func makeInMemoryContainer(referenceDate: Date = .now) throws -> ModelContainer {
        let container = try AppModelContainerFactory.makeInMemoryContainer()
        let trip = makeTrip(referenceDate: referenceDate)
        container.mainContext.insert(trip)
        return container
    }

    static func makeTrip(referenceDate: Date = .now) -> Trip {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: referenceDate)
        let startDate = date(from: today, addingDays: -1, hour: 9)
        let endDate = date(from: today, addingDays: 5, hour: 18)
        let createdAt = date(from: today, addingDays: -7, hour: 10)

        let trip = Trip(
            name: "Queensland Coast MVP",
            destination: "Brisbane & Gold Coast",
            startDate: startDate,
            endDate: endDate,
            budgetMinorUnits: 220000,
            currencyCode: "AUD",
            createdAt: createdAt,
            updatedAt: date(from: today, addingDays: 0, hour: 8)
        )

        trip.places = makePlaces(today: today)
        trip.expenses = makeExpenses(today: today)
        trip.notes = makeNotes(today: today)
        trip.photos = [
            PhotoEntry(
                title: "示例照片占位",
                imageFileName: "sample-photo-placeholder.jpg",
                capturedAt: date(from: today, addingDays: 0, hour: 16),
                notes: "开发预览用占位记录，不创建真实图片文件。",
                createdAt: date(from: today, addingDays: 0, hour: 16),
                updatedAt: date(from: today, addingDays: 0, hour: 16)
            )
        ]

        return trip
    }

    #if DEBUG
    static func insertSampleTripIfNeeded(
        in context: ModelContext,
        referenceDate: Date = .now
    ) throws -> Trip? {
        let existingTrips = try context.fetch(FetchDescriptor<Trip>())
        guard existingTrips.isEmpty else {
            return nil
        }

        let trip = makeTrip(referenceDate: referenceDate)
        context.insert(trip)
        try context.save()
        return trip
    }
    #endif

    private static func makePlaces(today: Date) -> [TripPlace] {
        [
            TripPlace(
                name: "South Bank Parklands",
                category: .attraction,
                address: "South Brisbane QLD",
                latitude: -27.4810,
                longitude: 153.0230,
                visitDate: date(from: today, addingDays: 0, hour: 10),
                notes: "早上散步，顺路看 Brisbane River。",
                createdAt: date(from: today, addingDays: -5, hour: 9),
                updatedAt: date(from: today, addingDays: -1, hour: 18)
            ),
            TripPlace(
                name: "Felons Brewing Co.",
                category: .restaurant,
                address: "5 Boundary St, Brisbane City QLD",
                latitude: -27.4629,
                longitude: 153.0350,
                visitDate: date(from: today, addingDays: 1, hour: 18),
                notes: "晚餐备选，注意高峰时段排队。",
                createdAt: date(from: today, addingDays: -4, hour: 14),
                updatedAt: date(from: today, addingDays: -1, hour: 20)
            ),
            TripPlace(
                name: "Surfers Paradise Station",
                category: .transport,
                address: "Surfers Paradise QLD",
                latitude: -28.0027,
                longitude: 153.4297,
                visitDate: date(from: today, addingDays: 3, hour: 9),
                notes: "从 Brisbane 出发转轻轨。",
                createdAt: date(from: today, addingDays: -3, hour: 12),
                updatedAt: date(from: today, addingDays: -2, hour: 11)
            )
        ]
    }

    private static func makeExpenses(today: Date) -> [Expense] {
        [
            Expense(
                title: "Airport train",
                amountMinorUnits: 2190,
                currencyCode: "AUD",
                category: .transport,
                paidAt: date(from: today, addingDays: -1, hour: 13),
                notes: "机场到市区。",
                createdAt: date(from: today, addingDays: -1, hour: 13),
                updatedAt: date(from: today, addingDays: -1, hour: 13)
            ),
            Expense(
                title: "Hotel deposit",
                amountMinorUnits: 52000,
                currencyCode: "AUD",
                category: .accommodation,
                paidAt: date(from: today, addingDays: -1, hour: 16),
                notes: "入住押金，退房时确认。",
                createdAt: date(from: today, addingDays: -1, hour: 16),
                updatedAt: date(from: today, addingDays: -1, hour: 16)
            ),
            Expense(
                title: "Breakfast",
                amountMinorUnits: 3650,
                currencyCode: "AUD",
                category: .food,
                paidAt: date(from: today, addingDays: 0, hour: 8),
                notes: "咖啡和早午餐。",
                createdAt: date(from: today, addingDays: 0, hour: 8),
                updatedAt: date(from: today, addingDays: 0, hour: 8)
            ),
            Expense(
                title: "Gallery tickets",
                amountMinorUnits: 4800,
                currencyCode: "AUD",
                category: .ticket,
                paidAt: date(from: today, addingDays: 1, hour: 11),
                notes: "两张门票。",
                createdAt: date(from: today, addingDays: 1, hour: 11),
                updatedAt: date(from: today, addingDays: 1, hour: 11)
            ),
            Expense(
                title: "Souvenirs",
                amountMinorUnits: 2750,
                currencyCode: "AUD",
                category: .shopping,
                paidAt: date(from: today, addingDays: 2, hour: 15),
                notes: "明信片和小礼物。",
                createdAt: date(from: today, addingDays: 2, hour: 15),
                updatedAt: date(from: today, addingDays: 2, hour: 15)
            )
        ]
    }

    private static func makeNotes(today: Date) -> [NoteEntry] {
        [
            NoteEntry(
                title: "路线提醒",
                content: "South Bank 到 CBD 可以步行过桥，下午阳光强时记得带帽子和水。",
                createdAt: date(from: today, addingDays: -1, hour: 19),
                updatedAt: date(from: today, addingDays: -1, hour: 19)
            ),
            NoteEntry(
                title: "餐厅备忘",
                content: "晚餐优先订河边座位。如果排队太久，改去附近的 casual dining。",
                createdAt: date(from: today, addingDays: 0, hour: 9),
                updatedAt: date(from: today, addingDays: 0, hour: 9)
            )
        ]
    }

    private static func date(from baseDate: Date, addingDays days: Int, hour: Int) -> Date {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: days, to: baseDate) ?? baseDate
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
    }
}
