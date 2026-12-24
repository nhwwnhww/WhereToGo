import Foundation

struct MemberBalance: Identifiable {
    let member: TripMember
    let totalPaidMinorUnits: Int
    let totalOwedMinorUnits: Int

    var id: UUID { member.id }

    /// 正数表示别人欠他钱（垫付多了）；负数表示他欠别人钱。
    var netBalanceMinorUnits: Int {
        totalPaidMinorUnits - totalOwedMinorUnits
    }
}

struct SettlementTransfer: Identifiable {
    let fromMember: TripMember
    let toMember: TripMember
    let amountMinorUnits: Int

    var id: String {
        "\(fromMember.id.uuidString)->\(toMember.id.uuidString)"
    }
}

enum ExpenseSettlementState: Equatable {
    case none
    case unsettled
    case partial(settledCount: Int, totalCount: Int)
    case settled

    var badgeText: String? {
        switch self {
        case .none:
            return nil
        case .unsettled:
            return "待结账"
        case let .partial(settled, total):
            return "已结 \(settled)/\(total)"
        case .settled:
            return "已结清"
        }
    }

    var isFullySettled: Bool {
        self == .settled
    }
}

enum ExpenseDisplayScope: String, CaseIterable, Identifiable {
    case personal
    case team

    static let storageKey = "qunaer.expense.displayScope"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .personal: "我的花费"
        case .team: "团队总计"
        }
    }

    var systemImage: String {
        switch self {
        case .personal: "person.fill"
        case .team: "person.3.fill"
        }
    }
}

struct ExpenseShareSummary {
    let personalMinorUnits: Int
    let teamMinorUnits: Int
    let isShared: Bool
    let participantCount: Int
    let isInferredFromNotes: Bool

    func amountMinorUnits(for scope: ExpenseDisplayScope) -> Int {
        switch scope {
        case .personal: personalMinorUnits
        case .team: teamMinorUnits
        }
    }
}

enum SplitSettlementService {
    /// 判断单笔消费的结账状态（仅统计非垫付人自己的应付分摊项）
    static func settlementState(for expenseSplits: [ExpenseSplit]) -> ExpenseSettlementState {
        guard !expenseSplits.isEmpty else { return .none }
        let nonSelfSplits = expenseSplits.filter { $0.memberID != $0.payerMemberID }
        guard !nonSelfSplits.isEmpty else { return .settled }

        let settledCount = nonSelfSplits.filter(\.isSettled).count
        if settledCount == 0 {
            return .unsettled
        } else if settledCount >= nonSelfSplits.count {
            return .settled
        } else {
            return .partial(settledCount: settledCount, totalCount: nonSelfSplits.count)
        }
    }

    /// 切换整笔消费下所有分摊记录的结清状态
    static func setExpenseSettled(_ settled: Bool, splits: [ExpenseSplit]) {
        let now = settled ? Date.now : nil
        for split in splits {
            split.isSettled = settled
            split.settledAt = now
        }
    }

    /// 切换单个成员在某笔消费上的结清状态
    static func toggleSplitSettled(_ split: ExpenseSplit) {
        split.isSettled.toggle()
        split.settledAt = split.isSettled ? .now : nil
    }

    /// 计算单笔消费在「我的花费」与「团队总计」两个视角下的金额。
    /// 优先使用 SwiftData 中的 `ExpenseSplit` 精确分账；若尚未建分账记录，则自动识别备注/标题中的团队人数（如“5人团队”）。
    static func resolveShare(
        for expense: Expense,
        members: [TripMember],
        splits: [ExpenseSplit]
    ) -> ExpenseShareSummary {
        let teamTotal = expense.amountMinorUnits
        let expenseSplits = splits.filter { $0.expenseID == expense.id }

        if !expenseSplits.isEmpty {
            let selfMemberID = members.first(where: { $0.isSelf })?.id ?? members.first?.id
            if let selfMemberID {
                let myShare = expenseSplits
                    .filter { $0.memberID == selfMemberID }
                    .reduce(0) { $0 + $1.shareMinorUnits }
                let count = max(expenseSplits.count, 1)
                let isShared = count > 1 || myShare != teamTotal
                return ExpenseShareSummary(
                    personalMinorUnits: myShare,
                    teamMinorUnits: teamTotal,
                    isShared: isShared,
                    participantCount: count,
                    isInferredFromNotes: false
                )
            } else {
                let count = max(expenseSplits.count, 1)
                let share = Int((Double(teamTotal) / Double(count)).rounded())
                return ExpenseShareSummary(
                    personalMinorUnits: share,
                    teamMinorUnits: teamTotal,
                    isShared: count > 1,
                    participantCount: count,
                    isInferredFromNotes: false
                )
            }
        }

        // 无显式 ExpenseSplit 时，从备注与标题智能识别（兼容云端导入账单与历史账单）
        let combinedText = "\(expense.notes) \(expense.title)"
        let hasTeamCue = combinedText.contains("团队")
            || combinedText.contains("人均")
            || combinedText.contains("均摊")
            || combinedText.contains("平摊")
            || combinedText.localizedCaseInsensitiveContains("AA")

        if combinedText.contains("个人") && !hasTeamCue {
            return ExpenseShareSummary(
                personalMinorUnits: teamTotal,
                teamMinorUnits: teamTotal,
                isShared: false,
                participantCount: 1,
                isInferredFromNotes: false
            )
        }

        if let parsedCount = extractHeadcount(from: combinedText), parsedCount >= 2 {
            let share = Int((Double(teamTotal) / Double(parsedCount)).rounded())
            return ExpenseShareSummary(
                personalMinorUnits: share,
                teamMinorUnits: teamTotal,
                isShared: true,
                participantCount: parsedCount,
                isInferredFromNotes: true
            )
        }

        if hasTeamCue && members.count >= 2 {
            let count = members.count
            let share = Int((Double(teamTotal) / Double(count)).rounded())
            return ExpenseShareSummary(
                personalMinorUnits: share,
                teamMinorUnits: teamTotal,
                isShared: true,
                participantCount: count,
                isInferredFromNotes: true
            )
        }

        return ExpenseShareSummary(
            personalMinorUnits: teamTotal,
            teamMinorUnits: teamTotal,
            isShared: false,
            participantCount: 1,
            isInferredFromNotes: false
        )
    }

    static func totalMinorUnits(
        for expenses: [Expense],
        scope: ExpenseDisplayScope,
        members: [TripMember],
        splits: [ExpenseSplit]
    ) -> Int {
        expenses.reduce(0) { total, expense in
            total + resolveShare(for: expense, members: members, splits: splits).amountMinorUnits(for: scope)
        }
    }

    static func effectiveGroupSize(
        expenses: [Expense],
        members: [TripMember],
        splits: [ExpenseSplit]
    ) -> Int {
        let maxFromExpenses = expenses
            .map { resolveShare(for: $0, members: members, splits: splits).participantCount }
            .max() ?? 1
        return max(members.count, maxFromExpenses, 1)
    }

    private static let headcountRegexes: [NSRegularExpression] = {
        let patterns = [
            #"(\d+)\s*人(?:团队|同行|均摊|平摊|份|AA|aa|总价|合)"#,
            #"(\d+)\s*(?:成人|位|人)"#
        ]
        return patterns.compactMap { try? NSRegularExpression(pattern: $0) }
    }()

    private static func extractHeadcount(from text: String) -> Int? {
        for regex in headcountRegexes {
            let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
            if let match = regex.firstMatch(in: text, range: nsRange),
               let range = Range(match.range(at: 1), in: text),
               let value = Int(text[range]),
               value >= 2, value <= 30 {
                return value
            }
        }
        return nil
    }

    /// 将总金额均摊给参与者，余数按 1 分（minor unit）分配给前几位，保证总和严丝合缝。
    static func equalShares(totalMinorUnits: Int, memberIDs: [UUID]) -> [UUID: Int] {
        guard !memberIDs.isEmpty, totalMinorUnits > 0 else { return [:] }
        let base = totalMinorUnits / memberIDs.count
        let remainder = totalMinorUnits % memberIDs.count
        var result: [UUID: Int] = [:]
        for (idx, id) in memberIDs.enumerated() {
            result[id] = base + (idx < remainder ? 1 : 0)
        }
        return result
    }

    /// 拼车油费分摊（可选司机免摊）。
    static func carpoolShares(
        totalMinorUnits: Int,
        participantIDs: [UUID],
        driverID: UUID?,
        driverExempt: Bool
    ) -> [UUID: Int] {
        let targets: [UUID]
        if driverExempt, let driverID {
            let passengers = participantIDs.filter { $0 != driverID }
            targets = passengers.isEmpty ? participantIDs : passengers
        } else {
            targets = participantIDs
        }
        return equalShares(totalMinorUnits: totalMinorUnits, memberIDs: targets)
    }

    /// 计算每个同行人的实付、应付和净余额。
    /// 默认仅计算未结清（`!isSettled`）的分摊记录；传入 `includeSettled: true` 可查看全周期历史统计。
    static func computeBalances(
        members: [TripMember],
        splits: [ExpenseSplit],
        includeSettled: Bool = false
    ) -> [MemberBalance] {
        var paidMap: [UUID: Int] = [:]
        var owedMap: [UUID: Int] = [:]

        for split in splits {
            if !includeSettled && split.isSettled {
                continue
            }
            paidMap[split.payerMemberID, default: 0] += split.shareMinorUnits
            owedMap[split.memberID, default: 0] += split.shareMinorUnits
        }

        return members.map { member in
            MemberBalance(
                member: member,
                totalPaidMinorUnits: paidMap[member.id, default: 0],
                totalOwedMinorUnits: owedMap[member.id, default: 0]
            )
        }
        .sorted { $0.netBalanceMinorUnits > $1.netBalanceMinorUnits }
    }

    /// 贪心最少转账次数结算算法：输出「谁转给谁多少钱」。
    static func computeMinimumTransfers(balances: [MemberBalance]) -> [SettlementTransfer] {
        var creditors: [(TripMember, Int)] = balances
            .filter { $0.netBalanceMinorUnits > 0 }
            .map { ($0.member, $0.netBalanceMinorUnits) }
            .sorted { $0.1 > $1.1 }

        var debtors: [(TripMember, Int)] = balances
            .filter { $0.netBalanceMinorUnits < 0 }
            .map { ($0.member, -$0.netBalanceMinorUnits) }
            .sorted { $0.1 > $1.1 }

        var transfers: [SettlementTransfer] = []
        var cIndex = 0
        var dIndex = 0

        while cIndex < creditors.count && dIndex < debtors.count {
            let amount = min(creditors[cIndex].1, debtors[dIndex].1)
            if amount > 0 {
                transfers.append(
                    SettlementTransfer(
                        fromMember: debtors[dIndex].0,
                        toMember: creditors[cIndex].0,
                        amountMinorUnits: amount
                    )
                )
            }
            creditors[cIndex].1 -= amount
            debtors[dIndex].1 -= amount

            if creditors[cIndex].1 == 0 { cIndex += 1 }
            if debtors[dIndex].1 == 0 { dIndex += 1 }
        }

        return transfers
    }

    static func settlementShareText(
        tripName: String,
        currencyCode: String,
        balances: [MemberBalance],
        transfers: [SettlementTransfer]
    ) -> String {
        var lines: [String] = ["【\(tripName) · 旅行分账结算】"]
        lines.append("")
        lines.append("待结净额：")
        for b in balances {
            let sign = b.netBalanceMinorUnits >= 0 ? "+" : "-"
            let formatted = AppTheme.Currency.formatted(minorUnits: abs(b.netBalanceMinorUnits), currencyCode: currencyCode)
            lines.append("• \(b.member.name)：\(sign)\(formatted)")
        }
        lines.append("")
        if transfers.isEmpty {
            lines.append("所有账目已结清，无需转账。")
        } else {
            lines.append("最少转账方案（共 \(transfers.count) 笔）：")
            for t in transfers {
                let amount = AppTheme.Currency.formatted(minorUnits: t.amountMinorUnits, currencyCode: currencyCode)
                lines.append("• \(t.fromMember.name) → \(t.toMember.name)：\(amount)")
            }
        }
        return lines.joined(separator: "\n")
    }
}
