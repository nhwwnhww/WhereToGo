import Foundation

enum TripStatus: String, CaseIterable, Codable {
    case upcoming
    case ongoing
    case completed
}

extension Trip {
    func status(relativeTo date: Date = .now) -> TripStatus {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: date)
        let range = normalizedDateRange(calendar: calendar)

        if today < range.start {
            return .upcoming
        }

        if today > range.end {
            return .completed
        }

        return .ongoing
    }

    func daysRemaining(relativeTo date: Date = .now) -> Int? {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: date)
        let range = normalizedDateRange(calendar: calendar)

        switch status(relativeTo: date) {
        case .upcoming:
            return max(0, calendar.dateComponents([.day], from: today, to: range.start).day ?? 0)
        case .ongoing:
            return max(0, calendar.dateComponents([.day], from: today, to: range.end).day ?? 0)
        case .completed:
            return nil
        }
    }

    var durationDays: Int {
        let calendar = Calendar.current
        let range = normalizedDateRange(calendar: calendar)
        let days = calendar.dateComponents([.day], from: range.start, to: range.end).day ?? 0
        return max(1, days + 1)
    }

    func normalizedDateRange(calendar: Calendar) -> (start: Date, end: Date) {
        let startDay = calendar.startOfDay(for: startDate)
        let endDay = calendar.startOfDay(for: endDate)

        if startDay <= endDay {
            return (startDay, endDay)
        }

        return (endDay, startDay)
    }
}
