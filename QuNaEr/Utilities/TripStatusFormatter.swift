import Foundation

struct TripStatusPresentation {
    let status: TripStatus
    let title: String
    let detail: String
    let systemImage: String

    var fullText: String {
        "\(title)：\(detail)"
    }
}

enum TripStatusFormatter {
    static func presentation(for trip: Trip, relativeTo date: Date = .now) -> TripStatusPresentation {
        let status = trip.status(relativeTo: date)

        switch status {
        case .upcoming:
            return TripStatusPresentation(
                status: status,
                title: "未开始",
                detail: upcomingDetail(for: trip, relativeTo: date),
                systemImage: "clock"
            )
        case .ongoing:
            return TripStatusPresentation(
                status: status,
                title: "进行中",
                detail: ongoingDetail(for: trip, relativeTo: date),
                systemImage: "figure.walk"
            )
        case .completed:
            return TripStatusPresentation(
                status: status,
                title: "已结束",
                detail: completedDetail(for: trip, relativeTo: date),
                systemImage: "checkmark.circle"
            )
        }
    }

    private static func upcomingDetail(for trip: Trip, relativeTo date: Date) -> String {
        let days = trip.daysRemaining(relativeTo: date) ?? 0
        return days == 0 ? "今天出发" : "还有 \(days) 天出发"
    }

    private static func ongoingDetail(for trip: Trip, relativeTo date: Date) -> String {
        "第 \(currentTripDay(for: trip, relativeTo: date)) 天 / 共 \(trip.durationDays) 天"
    }

    private static func completedDetail(for trip: Trip, relativeTo date: Date) -> String {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: date)
        let endDay = trip.normalizedDateRange(calendar: calendar).end
        let days = max(0, calendar.dateComponents([.day], from: endDay, to: today).day ?? 0)
        return "已结束 \(days) 天"
    }

    private static func currentTripDay(for trip: Trip, relativeTo date: Date) -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: date)
        let startDay = trip.normalizedDateRange(calendar: calendar).start
        let elapsedDays = calendar.dateComponents([.day], from: startDay, to: today).day ?? 0
        return min(max(elapsedDays + 1, 1), trip.durationDays)
    }
}
