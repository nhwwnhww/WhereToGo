import Foundation
import SwiftData

enum ExpenseSplitMode: String, CaseIterable, Codable, Identifiable {
    case equal
    case carpool
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .equal:
            "AA 均摊"
        case .carpool:
            "拼车油费"
        case .custom:
            "自定义金额"
        }
    }

    var systemImage: String {
        switch self {
        case .equal:
            "person.2.fill"
        case .carpool:
            "car.2.fill"
        case .custom:
            "slider.horizontal.3"
        }
    }
}

@Model
final class ExpenseSplit {
    @Attribute(.unique) var id: UUID
    var expenseID: UUID
    var tripID: UUID
    var payerMemberID: UUID
    var memberID: UUID
    var shareMinorUnits: Int
    var splitModeRaw: String
    var createdAt: Date
    var isSettled: Bool = false
    var settledAt: Date?

    var splitMode: ExpenseSplitMode {
        get { ExpenseSplitMode(rawValue: splitModeRaw) ?? .equal }
        set { splitModeRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        expenseID: UUID,
        tripID: UUID,
        payerMemberID: UUID,
        memberID: UUID,
        shareMinorUnits: Int,
        splitMode: ExpenseSplitMode = .equal,
        createdAt: Date = .now,
        isSettled: Bool = false,
        settledAt: Date? = nil
    ) {
        self.id = id
        self.expenseID = expenseID
        self.tripID = tripID
        self.payerMemberID = payerMemberID
        self.memberID = memberID
        self.shareMinorUnits = shareMinorUnits
        self.splitModeRaw = splitMode.rawValue
        self.createdAt = createdAt
        self.isSettled = isSettled
        self.settledAt = settledAt
    }
}
