import Foundation
import SwiftData

enum ExpenseAllocationKind: Equatable {
    case personal
    case team(participantIDs: [UUID], headcount: Int, splitMode: ExpenseSplitMode)
}

struct ExpenseTriagePlan: Equatable {
    let allocation: ExpenseAllocationKind
    let suggestedCategory: ExpenseCategory?
    let summaryText: String
    let cleanNote: String
    let autoCreatedMemberCount: Int
}

/// Phase 6：自然语言消费归账引擎（100% 离线本地解析）
/// 支持口语化描述，如「这是4人份晚饭」「我们5个人拼车油费」「我和小明小红的船票」「个人消费，自己买的咖啡」。
enum ExpenseTriageAgentService {
    static func inferCategory(from text: String) -> ExpenseCategory? {
        let lower = text.lowercased()
        if containsAny(lower, ["油费", "加油", "汽油", "柴油", "fuel", "petrol", "bp ", "ampol", "shell", "caltex"]) {
            return .fuel
        }
        if containsAny(lower, ["晚饭", "午饭", "早饭", "早餐", "午餐", "晚餐", "吃饭", "聚餐", "餐厅", "饭店", "咖啡", "奶茶", "超市", "买菜", "零食", "酒", "woolworths", "coles", "iga", "cafe", "coffee", "restaurant", "sushi", "burger", "pizza", "bakery", "bar"]) {
            return .food
        }
        if containsAny(lower, ["酒店", "民宿", "住宿", "房费", "旅馆", "hotel", "motel", "airbnb", "cottage", "inn", "resort"]) {
            return .accommodation
        }
        if containsAny(lower, ["门票", "景点", "游船", "博物馆", "国家公园", "pass", "ticket", "cruise", "museum", "gallery", "zoo"]) {
            return .ticket
        }
        if containsAny(lower, ["拼车", "打车", "停车", "过路", "高速", "租车", "机票", "渡轮", "船票", "公交", "地铁", "uber", "taxi", "parking", "ferry", "flight", "jetstar", "qantas"]) {
            return .transport
        }
        if containsAny(lower, ["纪念品", "购物", "买衣服", "伴手礼", "药妆", "商场", "shop", "store", "mall", "chemist", "pharmacy"]) {
            return .shopping
        }
        return nil
    }

    static func parseInstruction(
        _ instruction: String,
        expense: Expense,
        members: [TripMember]
    ) -> ExpenseTriagePlan {
        let trimmed = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let category = inferCategory(from: trimmed) ?? inferCategory(from: expense.title)

        // 1. 优先识别明确个人消费
        if containsAny(lower, ["个人", "自己", "私账", "独享", "我一个人", "不用分", "不分账", "算我的", "personal", "myself", "solo"]) {
            return ExpenseTriagePlan(
                allocation: .personal,
                suggestedCategory: category,
                summaryText: "个人消费 · 不计入多人分账",
                cleanNote: trimmed.isEmpty ? "个人消费" : trimmed,
                autoCreatedMemberCount: 0
            )
        }

        let splitMode: ExpenseSplitMode = containsAny(lower, ["拼车", "油费", "加油", "carpool", "fuel"]) ? .carpool : .equal
        let orderedMembers = members.sorted { lhs, rhs in
            if lhs.isSelf != rhs.isSelf { return lhs.isSelf }
            return lhs.createdAt < rhs.createdAt
        }
        let selfMember = orderedMembers.first(where: \.isSelf) ?? orderedMembers.first

        // 2. 匹配明确提到的成员名字
        var mentionedMembers: [TripMember] = []
        for member in orderedMembers {
            let mName = member.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard mName.count >= 1, mName != "我" else { continue }
            if lower.contains(mName.lowercased()) {
                mentionedMembers.append(member)
            }
        }
        if !mentionedMembers.isEmpty {
            if let selfMember,
               containsAny(lower, ["我", "咱们", "我们"]),
               !mentionedMembers.contains(where: { $0.id == selfMember.id }) {
                mentionedMembers.insert(selfMember, at: 0)
            }
            let ids = mentionedMembers.map(\.id)
            let names = mentionedMembers.map(\.name).joined(separator: "、")
            let perPerson = AppTheme.Currency.formatted(
                minorUnits: expense.amountMinorUnits / max(ids.count, 1),
                currencyCode: expense.currencyCode
            )
            return ExpenseTriagePlan(
                allocation: .team(participantIDs: ids, headcount: ids.count, splitMode: splitMode),
                suggestedCategory: category,
                summaryText: "\(splitMode.displayName) · \(ids.count) 人（\(names)）· 约 \(perPerson)/人",
                cleanNote: trimmed,
                autoCreatedMemberCount: 0
            )
        }

        // 3. 识别明确人数（如「4人份」「四个人」「3个人」「两人」「全员」）
        let requestedCount: Int?
        if containsAny(lower, ["全员", "全部人", "所有人", "大家", "一起", "全部", "everyone", "all"]) {
            requestedCount = max(orderedMembers.count, 2)
        } else {
            requestedCount = extractHeadcount(from: trimmed)
        }

        if let count = requestedCount, count >= 2 {
            let selected = Array(orderedMembers.prefix(count))
            let missingCount = max(0, count - selected.count)
            let perPerson = AppTheme.Currency.formatted(
                minorUnits: expense.amountMinorUnits / count,
                currencyCode: expense.currencyCode
            )
            let extraHint = missingCount > 0 ? "（将自动补齐 \(missingCount) 位旅伴）" : ""
            return ExpenseTriagePlan(
                allocation: .team(participantIDs: selected.map(\.id), headcount: count, splitMode: splitMode),
                suggestedCategory: category,
                summaryText: "\(splitMode.displayName) · \(count) 人份 · 约 \(perPerson)/人\(extraHint)",
                cleanNote: trimmed,
                autoCreatedMemberCount: missingCount
            )
        }

        // 4. 提到团队 / AA / 平摊但没写具体数字 → 默认全员
        if containsAny(lower, ["aa", "平摊", "均摊", "团队", "公账", "一起吃", "拼车", "分账", "split", "team"]) {
            let count = max(orderedMembers.count, 2)
            let selected = Array(orderedMembers.prefix(count))
            let missingCount = max(0, count - selected.count)
            let perPerson = AppTheme.Currency.formatted(
                minorUnits: expense.amountMinorUnits / count,
                currencyCode: expense.currencyCode
            )
            return ExpenseTriagePlan(
                allocation: .team(participantIDs: selected.map(\.id), headcount: count, splitMode: splitMode),
                suggestedCategory: category,
                summaryText: "\(splitMode.displayName) · 全员 \(count) 人 · 约 \(perPerson)/人",
                cleanNote: trimmed,
                autoCreatedMemberCount: missingCount
            )
        }

        // 5. 默认兜底：个人消费（保守安全，避免误分账）
        return ExpenseTriagePlan(
            allocation: .personal,
            suggestedCategory: category,
            summaryText: "个人消费（如需团队分账，可写如「4人份晚饭」或「全员AA」）",
            cleanNote: trimmed.isEmpty ? expense.notes : trimmed,
            autoCreatedMemberCount: 0
        )
    }

    @MainActor
    static func applyPlan(
        _ plan: ExpenseTriagePlan,
        to expense: Expense,
        in trip: Trip,
        existingMembers: [TripMember],
        existingSplits: [ExpenseSplit],
        modelContext: ModelContext
    ) throws {
        // 先清理旧的分账记录
        for split in existingSplits where split.expenseID == expense.id {
            modelContext.delete(split)
        }

        if let suggestedCategory = plan.suggestedCategory {
            expense.category = suggestedCategory
        }

        switch plan.allocation {
        case .personal:
            if !plan.cleanNote.isEmpty {
                expense.notes = plan.cleanNote
            }

        case .team(let initialIDs, let headcount, let splitMode):
            var currentMembers = existingMembers.sorted { lhs, rhs in
                if lhs.isSelf != rhs.isSelf { return lhs.isSelf }
                return lhs.createdAt < rhs.createdAt
            }

            // 确保有「我」作为默认垫付人
            if currentMembers.isEmpty {
                let selfMember = TripMember(tripID: trip.id, name: "我", isSelf: true)
                modelContext.insert(selfMember)
                currentMembers.append(selfMember)
            }

            var participantIDs = initialIDs
            // 若现有成员数少于指定人数，自动补齐旅伴占位，后续可随时在分账页改名
            while participantIDs.count < headcount {
                if let unused = currentMembers.first(where: { !participantIDs.contains($0.id) }) {
                    participantIDs.append(unused.id)
                } else {
                    let nextIndex = currentMembers.count + 1
                    let companion = TripMember(tripID: trip.id, name: "旅伴 \(nextIndex)", isSelf: false)
                    modelContext.insert(companion)
                    currentMembers.append(companion)
                    participantIDs.append(companion.id)
                }
            }

            let payerID = currentMembers.first(where: \.isSelf)?.id ?? currentMembers[0].id
            let shares = SplitSettlementService.equalShares(
                totalMinorUnits: expense.amountMinorUnits,
                memberIDs: participantIDs
            )

            for (memberID, share) in shares {
                let split = ExpenseSplit(
                    expenseID: expense.id,
                    tripID: trip.id,
                    payerMemberID: payerID,
                    memberID: memberID,
                    shareMinorUnits: share,
                    splitMode: splitMode
                )
                modelContext.insert(split)
            }

            if !plan.cleanNote.isEmpty {
                expense.notes = plan.cleanNote
            }
        }

        expense.needsTriage = false
        expense.updatedAt = .now
        trip.updatedAt = .now
        try modelContext.save()
    }

    // MARK: - Helpers

    private static func extractHeadcount(from text: String) -> Int? {
        // 匹配数字：3人、4人份、5个人、4位
        if let regex = try? NSRegularExpression(pattern: #"(\d{1,2})\s*(?:个|位)?(?:人份?|位)"#),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let range = Range(match.range(at: 1), in: text),
           let value = Int(text[range]),
           (2...20).contains(value) {
            return value
        }

        let chineseMap: [(String, Int)] = [
            ("十", 10), ("九", 9), ("八", 8), ("七", 7), ("六", 6),
            ("五", 5), ("四", 4), ("三", 3), ("两", 2), ("俩", 2), ("二", 2)
        ]
        for (word, value) in chineseMap {
            if text.contains("\(word)个人") || text.contains("\(word)人") || text.contains("\(word)位") {
                return value
            }
        }
        return nil
    }

    private static func containsAny(_ text: String, _ keywords: [String]) -> Bool {
        keywords.contains { text.contains($0) }
    }
}
