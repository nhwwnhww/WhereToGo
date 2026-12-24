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

    private var members: [TripMember] {
        allMembers
            .filter { $0.tripID == trip.id }
            .sorted { lhs, rhs in
                if lhs.isSelf != rhs.isSelf { return lhs.isSelf }
                return lhs.createdAt < rhs.createdAt
            }
    }

    private var splits: [ExpenseSplit] {
        allSplits.filter { $0.tripID == trip.id }
    }

    private var balances: [MemberBalance] {
        SplitSettlementService.computeBalances(members: members, splits: splits)
    }

    private var transfers: [SettlementTransfer] {
        SplitSettlementService.computeMinimumTransfers(balances: balances)
    }

    private var totalSplitMinorUnits: Int {
        splits.reduce(0) { $0 + $1.shareMinorUnits }
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 10) {
                    TextField("添加同行人（如：小明、小红）", text: $newMemberName)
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
                        HStack {
                            Label(member.name, systemImage: member.isSelf ? "person.crop.circle.fill" : "person.circle")
                                .font(.subheadline.weight(.medium))
                            if member.isSelf {
                                Text("本人")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(BrandColor.primaryBlue)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(BrandColor.primaryBlue.opacity(0.12), in: Capsule())
                            }
                            Spacer()
                        }
                    }
                    .onDelete(perform: deleteMembers)
                }
            } header: {
                Text("同行人（\(members.count) 人）")
            }

            if !members.isEmpty {
                Section {
                    if transfers.isEmpty {
                        Label("目前账目已结平，暂无待转账项目", systemImage: "checkmark.seal.fill")
                            .font(.subheadline)
                            .foregroundStyle(BrandColor.landscapeTeal)
                    } else {
                        ForEach(transfers) { transfer in
                            HStack(spacing: 10) {
                                Text(transfer.fromMember.name)
                                    .font(.subheadline.weight(.bold))
                                Image(systemName: "arrow.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.secondary)
                                Text(transfer.toMember.name)
                                    .font(.subheadline.weight(.bold))
                                Spacer()
                                Text(formatMoney(transfer.amountMinorUnits))
                                    .font(.headline.monospacedDigit())
                                    .foregroundStyle(BrandColor.primaryBlue)
                            }
                            .padding(.vertical, 2)
                        }

                        Button {
                            copySettlementSummary()
                        } label: {
                            Label(copiedToast ? "已复制结账清单" : "一键复制结账清单（发微信/群聊）", systemImage: copiedToast ? "checkmark" : "doc.on.doc")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(copiedToast ? BrandColor.landscapeTeal : BrandColor.primaryBlue)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    }
                } header: {
                    Text("最少转账结算方案（共 \(transfers.count) 笔）")
                } footer: {
                    if totalSplitMinorUnits > 0 {
                        Text("已纳入分账总额：\(formatMoney(totalSplitMinorUnits))")
                    }
                }

                Section("个人实付 / 应付净额") {
                    ForEach(balances) { balance in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(balance.member.name)
                                    .font(.headline)
                                Text("垫付 \(formatMoney(balance.totalPaidMinorUnits)) · 应付 \(formatMoney(balance.totalOwedMinorUnits))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            netBalanceBadge(balance.netBalanceMinorUnits)
                        }
                    }
                }
            }
        }
        .navigationTitle("分账与结账")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            ensureSelfMemberIfNeeded()
        }
    }

    @ViewBuilder
    private func netBalanceBadge(_ minorUnits: Int) -> some View {
        let formatted = formatMoney(abs(minorUnits))
        if minorUnits > 0 {
            Text("+\(formatted)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(BrandColor.landscapeTeal)
        } else if minorUnits < 0 {
            Text("-\(formatted)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(BrandColor.portraitCoral)
        } else {
            Text("已平")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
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
            // 清理该成员关联的分摊记录
            for split in splits where split.memberID == member.id || split.payerMemberID == member.id {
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
            balances: balances,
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
