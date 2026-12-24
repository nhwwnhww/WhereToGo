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
    let id = UUID()
    let fromMember: TripMember
    let toMember: TripMember
    let amountMinorUnits: Int
}

enum SplitSettlementService {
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
    static func computeBalances(
        members: [TripMember],
        splits: [ExpenseSplit]
    ) -> [MemberBalance] {
        var paidMap: [UUID: Int] = [:]
        var owedMap: [UUID: Int] = [:]

        // 按 expenseID 分组，每笔消费的总分摊额归属其 payerMemberID 的实付
        let grouped = Dictionary(grouping: splits, by: \.expenseID)
        for (_, expenseSplits) in grouped {
            guard let payerID = expenseSplits.first?.payerMemberID else { continue }
            let expenseTotal = expenseSplits.reduce(0) { $0 + $1.shareMinorUnits }
            paidMap[payerID, default: 0] += expenseTotal

            for split in expenseSplits {
                owedMap[split.memberID, default: 0] += split.shareMinorUnits
            }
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
        lines.append("个人净额：")
        for b in balances {
            let sign = b.netBalanceMinorUnits >= 0 ? "+" : "-"
            let formatted = AppTheme.Currency.formatted(minorUnits: abs(b.netBalanceMinorUnits), currencyCode: currencyCode)
            lines.append("• \(b.member.name)：\(sign)\(formatted)")
        }
        lines.append("")
        if transfers.isEmpty {
            lines.append("所有账目已结平，无需转账。")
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
