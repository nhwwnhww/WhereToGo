import SwiftData
import SwiftUI
import UIKit

struct TripSettlementView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var allMembers: [TripMember]
    @Query private var allSplits: [ExpenseSplit]

    let trip: Trip

    @State private var newMemberName = ""
    @State private var copiedToast = false
    @State private var renamingMember: TripMember?
    @State private var renameText = ""
    @State private var expandedExpenseIDs: Set<UUID> = []
    @State private var showSettleAllConfirm = false

    private var tripSplits: [ExpenseSplit] {
        allSplits.filter { $0.tripID == trip.id }
    }

    private var members: [TripMember] {
        allMembers
            .filter { $0.tripID == trip.id }
            .sorted { lhs, rhs in
                if lhs.isSelf != rhs.isSelf { return lhs.isSelf }
                return lhs.createdAt < rhs.createdAt
            }
    }

    private var memberNameByID: [UUID: String] {
        Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0.name) })
    }

    private var splitsByExpenseID: [UUID: [ExpenseSplit]] {
        Dictionary(grouping: tripSplits, by: \.expenseID)
    }

    /// 参与分账的消费列表（按消费时间倒序）
    private var splitExpenses: [Expense] {
        let map = splitsByExpenseID
        return trip.expenses
            .filter { !(map[$0.id] ?? []).isEmpty }
            .sorted { $0.paidAt > $1.paidAt }
    }

    private var settledExpenseCount: Int {
        let map = splitsByExpenseID
        return splitExpenses.filter {
            SplitSettlementService.settlementState(for: map[$0.id] ?? []).isFullySettled
        }.count
    }

    private var pendingBalances: [MemberBalance] {
        SplitSettlementService.computeBalances(members: members, splits: tripSplits, includeSettled: false)
    }

    private var allTimeBalances: [MemberBalance] {
        SplitSettlementService.computeBalances(members: members, splits: tripSplits, includeSettled: true)
    }

    private var transfers: [SettlementTransfer] {
        SplitSettlementService.computeMinimumTransfers(balances: pendingBalances)
    }

    private var totalSplitMinorUnits: Int {
        tripSplits.reduce(0) { $0 + $1.shareMinorUnits }
    }

    private var unsettledMinorUnits: Int {
        tripSplits
            .filter { !$0.isSettled && $0.memberID != $0.payerMemberID }
            .reduce(0) { $0 + $1.shareMinorUnits }
    }

    var body: some View {
        List {
            membersSection
            if !members.isEmpty {
                transfersSection
                perExpenseSettlementSection
                balancesSection
            }
        }
        .navigationTitle("分账与结账")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            ensureSelfMemberIfNeeded()
        }
        .alert("修改成员名称", isPresented: isShowingRenameAlert) {
            TextField("输入新名字", text: $renameText)
            Button("取消", role: .cancel) {
                renamingMember = nil
                renameText = ""
            }
            Button("保存") {
                commitRename()
            }
        } message: {
            Text("修改后，所有消费记录与结账清单将同步显示新名字。")
        }
        .alert("确认全部标记已结清？", isPresented: $showSettleAllConfirm) {
            Button("取消", role: .cancel) {}
            Button("全部结清") {
                settleAllSplits(true)
            }
        } message: {
            Text("将把当前 \(splitExpenses.count) 笔分账消费全部标记为「已结清」，待转账项将归零。之后仍可随时改回未结账。")
        }
    }

    // MARK: - 1. 同行人管理（支持任意修改名字）

    @ViewBuilder
    private var membersSection: some View {
        Section {
            HStack(spacing: 10) {
                TextField("添加同行人（如：Cooper、小明）", text: $newMemberName)
                    .submitLabel(.done)
                    .onSubmit(addMember)

                Button("添加", action: addMember)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(newMemberName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if members.isEmpty {
                Text("还没有同行人。添加成员后，记账时即可选择 AA 均摊、拼车油费或自定义分账。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(members) { member in
                    HStack(spacing: 8) {
                        Label(member.name, systemImage: member.isSelf ? "person.crop.circle.fill" : "person.circle")
                            .font(.subheadline.weight(.medium))

                        if member.isSelf {
                            Text("本人")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(BrandColor.tiffanyBlue)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(BrandColor.tiffanyBlue.opacity(0.14), in: Capsule())
                        }

                        Spacer()

                        Button {
                            beginRename(member)
                        } label: {
                            Label("改名", systemImage: "pencil")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(BrandColor.tiffanyBlue)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(BrandColor.tiffanyBlue.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .onDelete(perform: deleteMembers)
            }
        } header: {
            Text("同行人（\(members.count) 人）")
        } footer: {
            Text("点右侧「改名」可随时修改任何人（包括同行人 2/3/4/5）的名字。")
        }
    }

    // MARK: - 2. 最少转账结算方案 + 一键结清

    @ViewBuilder
    private var transfersSection: some View {
        Section {
            if transfers.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title3)
                        .foregroundStyle(BrandColor.landscapeTeal)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("所有账目已结清")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(BrandColor.landscapeTeal)
                        Text("当前没有待转账项目，可在下方随时查看或调整每笔消费状态。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)

                if !splitExpenses.isEmpty && settledExpenseCount > 0 {
                    Button {
                        settleAllSplits(false)
                    } label: {
                        Label("全部重置为「待结账」", systemImage: "arrow.uturn.backward.circle")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                ForEach(transfers) { transfer in
                    HStack(spacing: 8) {
                        Text(transfer.fromMember.name)
                            .font(.subheadline.weight(.bold))
                        Image(systemName: "arrow.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                        Text(transfer.toMember.name)
                            .font(.subheadline.weight(.bold))
                        Spacer()
                        Text(formatMoney(transfer.amountMinorUnits))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(BrandColor.tiffanyBlue)

                        Button {
                            settlePair(from: transfer.fromMember.id, to: transfer.toMember.id)
                        } label: {
                            Text("标记已结")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(BrandColor.landscapeTeal, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 2)
                }

                HStack(spacing: 10) {
                    Button {
                        showSettleAllConfirm = true
                    } label: {
                        Label("全部标记已结清", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(BrandColor.landscapeTeal)

                    Button {
                        copySettlementSummary()
                    } label: {
                        Label(copiedToast ? "已复制" : "复制清单", systemImage: copiedToast ? "checkmark" : "doc.on.doc")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }
        } header: {
            Text("待结账方案（\(transfers.count) 笔待转）")
        } footer: {
            if totalSplitMinorUnits > 0 {
                Text("分账总额 \(formatMoney(totalSplitMinorUnits)) · 剩余待结算 \(formatMoney(unsettledMinorUnits))")
            }
        }
    }

    // MARK: - 3. 每笔消费对应结账状态（支持整笔/按人勾选）

    @ViewBuilder
    private var perExpenseSettlementSection: some View {
        if !splitExpenses.isEmpty {
            Section {
                ForEach(splitExpenses) { expense in
                    let expenseSplits = (splitsByExpenseID[expense.id] ?? []).sorted { lhs, rhs in
                        let lName = memberNameByID[lhs.memberID] ?? ""
                        let rName = memberNameByID[rhs.memberID] ?? ""
                        return lName < rName
                    }
                    let state = SplitSettlementService.settlementState(for: expenseSplits)
                    let payerName = expenseSplits.first.flatMap { memberNameByID[$0.payerMemberID] } ?? "成员"
                    let isExpanded = expandedExpenseIDs.contains(expense.id)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 10) {
                            Button {
                                toggleWholeExpense(expenseSplits, currentlySettled: state.isFullySettled)
                            } label: {
                                Image(systemName: state.isFullySettled ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(state.isFullySettled ? BrandColor.landscapeTeal : Color.secondary)
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 1)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(expense.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(state.isFullySettled ? .secondary : .primary)
                                        .strikethrough(state.isFullySettled, color: .secondary)
                                        .lineLimit(1)

                                    if let badge = state.badgeText {
                                        settlementPill(text: badge, state: state)
                                    }
                                }

                                Text("\(expense.paidAt.formatted(.dateTime.month().day())) · \(payerName)垫付 · 总价 \(formatMoney(expense.amountMinorUnits))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    if isExpanded {
                                        expandedExpenseIDs.remove(expense.id)
                                    } else {
                                        expandedExpenseIDs.insert(expense.id)
                                    }
                                }
                            } label: {
                                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 28, height: 28)
                                    .background(AppTheme.Colors.elevatedBackground, in: Circle())
                            }
                            .buttonStyle(.plain)
                        }

                        if isExpanded {
                            VStack(spacing: 6) {
                                ForEach(expenseSplits) { split in
                                    let isPayerSelf = split.memberID == split.payerMemberID
                                    let memberName = memberNameByID[split.memberID] ?? "成员"
                                    HStack(spacing: 8) {
                                        if isPayerSelf {
                                            Image(systemName: "person.fill.checkmark")
                                                .font(.caption)
                                                .foregroundStyle(BrandColor.tiffanyBlue)
                                                .frame(width: 20)
                                        } else {
                                            Button {
                                                toggleSingleSplit(split)
                                            } label: {
                                                Image(systemName: split.isSettled ? "checkmark.circle.fill" : "circle")
                                                    .font(.subheadline)
                                                    .foregroundStyle(split.isSettled ? BrandColor.landscapeTeal : Color.secondary)
                                                    .frame(width: 20)
                                            }
                                            .buttonStyle(.plain)
                                        }

                                        Text(memberName)
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(split.isSettled ? .secondary : .primary)

                                        if isPayerSelf {
                                            Text("垫付人")
                                                .font(.caption2)
                                                .foregroundStyle(BrandColor.tiffanyBlue)
                                        }

                                        Spacer()

                                        Text(formatMoney(split.shareMinorUnits))
                                            .font(.caption.monospacedDigit().weight(.semibold))
                                            .foregroundStyle(split.isSettled || isPayerSelf ? .secondary : .primary)

                                        if !isPayerSelf {
                                            Button {
                                                toggleSingleSplit(split)
                                            } label: {
                                                Text(split.isSettled ? "已结" : "未结")
                                                    .font(.caption2.weight(.bold))
                                                    .foregroundStyle(split.isSettled ? BrandColor.landscapeTeal : BrandColor.portraitCoral)
                                                    .padding(.horizontal, 7)
                                                    .padding(.vertical, 3)
                                                    .background(
                                                        (split.isSettled ? BrandColor.landscapeTeal : BrandColor.portraitCoral).opacity(0.14),
                                                        in: Capsule()
                                                    )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.leading, 26)
                                }
                            }
                            .padding(.top, 2)
                        }
                    }
                    .padding(.vertical, 3)
                }
            } header: {
                Text("每笔消费结账明细（已结清 \(settledExpenseCount)/\(splitExpenses.count) 笔）")
            } footer: {
                Text("点左侧圆圈可一键将该笔消费设为「已结清 / 未结账」；点右侧箭头可展开按每个同行人单独勾选。")
            }
        }
    }

    // MARK: - 4. 个人净额总览

    @ViewBuilder
    private var balancesSection: some View {
        Section("个人实付 / 应付净额") {
            let totalMap = Dictionary(uniqueKeysWithValues: allTimeBalances.map { ($0.member.id, $0) })
            ForEach(pendingBalances) { pending in
                let total = totalMap[pending.member.id]
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(pending.member.name)
                            .font(.headline)
                        Text("累计垫付 \(formatMoney(total?.totalPaidMinorUnits ?? pending.totalPaidMinorUnits)) · 累计应付 \(formatMoney(total?.totalOwedMinorUnits ?? pending.totalOwedMinorUnits))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    netBalanceBadge(pending.netBalanceMinorUnits)
                }
            }
        }
    }

    @ViewBuilder
    private func settlementPill(text: String, state: ExpenseSettlementState) -> some View {
        let color: Color = {
            switch state {
            case .settled: return BrandColor.landscapeTeal
            case .partial: return BrandColor.goldenAmber
            case .unsettled: return BrandColor.portraitCoral
            case .none: return Color.secondary
            }
        }()
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15), in: Capsule())
    }

    @ViewBuilder
    private func netBalanceBadge(_ minorUnits: Int) -> some View {
        let formatted = formatMoney(abs(minorUnits))
        if minorUnits > 0 {
            Text("待收 +\(formatted)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(BrandColor.landscapeTeal)
        } else if minorUnits < 0 {
            Text("待付 -\(formatted)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(BrandColor.portraitCoral)
        } else {
            Text("已结清")
                .font(.caption.weight(.semibold))
                .foregroundStyle(BrandColor.landscapeTeal)
        }
    }

    // MARK: - Actions

    private var isShowingRenameAlert: Binding<Bool> {
        Binding(
            get: { renamingMember != nil },
            set: { if !$0 { renamingMember = nil } }
        )
    }

    private func beginRename(_ member: TripMember) {
        renamingMember = member
        renameText = member.name
    }

    private func commitRename() {
        guard let member = renamingMember else { return }
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            renamingMember = nil
            return
        }
        member.name = trimmed
        try? modelContext.save()
        renamingMember = nil
        renameText = ""
    }

    private func toggleWholeExpense(_ splits: [ExpenseSplit], currentlySettled: Bool) {
        withAnimation(.easeInOut(duration: 0.2)) {
            SplitSettlementService.setExpenseSettled(!currentlySettled, splits: splits)
            try? modelContext.save()
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func toggleSingleSplit(_ split: ExpenseSplit) {
        withAnimation(.easeInOut(duration: 0.2)) {
            SplitSettlementService.toggleSplitSettled(split)
            try? modelContext.save()
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func settlePair(from debtorID: UUID, to creditorID: UUID) {
        withAnimation(.easeInOut(duration: 0.2)) {
            let matching = tripSplits.filter {
                !$0.isSettled &&
                (($0.memberID == debtorID && $0.payerMemberID == creditorID) ||
                 ($0.memberID == creditorID && $0.payerMemberID == debtorID))
            }
            if matching.isEmpty {
                // 若通过多方净额抵消产生转账，则直接结清债务人所有未结项
                let debtorSplits = tripSplits.filter { !$0.isSettled && $0.memberID == debtorID }
                SplitSettlementService.setExpenseSettled(true, splits: debtorSplits)
            } else {
                SplitSettlementService.setExpenseSettled(true, splits: matching)
            }
            try? modelContext.save()
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func settleAllSplits(_ settled: Bool) {
        withAnimation(.easeInOut(duration: 0.25)) {
            SplitSettlementService.setExpenseSettled(settled, splits: tripSplits)
            try? modelContext.save()
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func ensureSelfMemberIfNeeded() {
        guard members.isEmpty else { return }
        let me = TripMember(tripID: trip.id, name: "我", isSelf: true)
        modelContext.insert(me)
        try? modelContext.save()
    }

    private func addMember() {
        let trimmed = newMemberName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard !members.contains(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) else {
            newMemberName = ""
            return
        }
        let member = TripMember(tripID: trip.id, name: trimmed, isSelf: false)
        modelContext.insert(member)
        try? modelContext.save()
        newMemberName = ""
    }

    private func deleteMembers(at offsets: IndexSet) {
        for idx in offsets {
            let member = members[idx]
            for split in tripSplits where split.memberID == member.id || split.payerMemberID == member.id {
                modelContext.delete(split)
            }
            modelContext.delete(member)
        }
        try? modelContext.save()
    }

    private func copySettlementSummary() {
        let text = SplitSettlementService.settlementShareText(
            tripName: trip.name,
            currencyCode: trip.currencyCode,
            balances: pendingBalances,
            transfers: transfers
        )
        UIPasteboard.general.string = text
        withAnimation { copiedToast = true }
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            await MainActor.run {
                withAnimation { copiedToast = false }
            }
        }
    }

    private func formatMoney(_ minorUnits: Int) -> String {
        AppTheme.Currency.formatted(minorUnits: minorUnits, currencyCode: trip.currencyCode)
    }
}
