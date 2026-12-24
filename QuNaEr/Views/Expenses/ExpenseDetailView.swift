import SwiftData
import SwiftUI
import UIKit

struct ExpenseDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var allSplits: [ExpenseSplit]
    @Query private var allMembers: [TripMember]
    @State private var isShowingEditForm = false

    let expense: Expense

    private var expenseSplits: [ExpenseSplit] {
        allSplits.filter { $0.expenseID == expense.id }
    }

    private var memberNameByID: [UUID: String] {
        Dictionary(uniqueKeysWithValues: allMembers.map { ($0.id, $0.name) })
    }

    private var settlementState: ExpenseSettlementState {
        SplitSettlementService.settlementState(for: expenseSplits)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                headerCard
                if !expenseSplits.isEmpty {
                    settlementCard
                }
                detailsCard
                notesCard
                receiptCard
            }
            .padding(AppTheme.Spacing.medium)
        }
        .navigationTitle(expense.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("编辑") {
                    isShowingEditForm = true
                }
                .accessibilityLabel("编辑消费记录")
            }
        }
        .sheet(isPresented: $isShowingEditForm) {
            NavigationStack {
                ExpenseFormView(mode: .edit(expense))
            }
        }
        .background(AppTheme.Colors.screenBackground)
    }

    private var headerCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                HStack(alignment: .top, spacing: 8) {
                    Text(expense.title)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 4)

                    if let badge = settlementState.badgeText {
                        Text(badge)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(settlementAccentColor)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(settlementAccentColor.opacity(0.15), in: Capsule())
                    }
                }

                Text(formattedAmount)
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(.primary)
                    .minimumScaleFactor(0.75)

                Text(expense.category.displayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(expense.title), 金额 \(formattedAmount), 类别 \(expense.category.displayName)")
    }

    private var settlementCard: some View {
        let sortedSplits = expenseSplits.sorted { lhs, rhs in
            let lName = memberNameByID[lhs.memberID] ?? ""
            let rName = memberNameByID[rhs.memberID] ?? ""
            return lName < rName
        }
        let payerName = sortedSplits.first.flatMap { memberNameByID[$0.payerMemberID] } ?? "成员"
        let isFullySettled = settlementState.isFullySettled

        return CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("分账与结账状态")
                            .font(.headline.weight(.bold))
                        Text("\(payerName)垫付 · 共 \(sortedSplits.count) 人分摊")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            SplitSettlementService.setExpenseSettled(!isFullySettled, splits: expenseSplits)
                            try? modelContext.save()
                        }
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    } label: {
                        Label(
                            isFullySettled ? "设为未结账" : "整笔标记已结清",
                            systemImage: isFullySettled ? "arrow.uturn.backward.circle" : "checkmark.circle.fill"
                        )
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isFullySettled ? Color.secondary : .white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            isFullySettled ? AppTheme.Colors.elevatedBackground : BrandColor.landscapeTeal,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                }

                Divider()

                ForEach(sortedSplits) { split in
                    let isPayerSelf = split.memberID == split.payerMemberID
                    let memberName = memberNameByID[split.memberID] ?? "成员"
                    let shareText = AppTheme.Currency.formatted(minorUnits: split.shareMinorUnits, currencyCode: expense.currencyCode)

                    HStack(spacing: 10) {
                        if isPayerSelf {
                            Image(systemName: "person.fill.checkmark")
                                .font(.subheadline)
                                .foregroundStyle(BrandColor.tiffanyBlue)
                                .frame(width: 22)
                        } else {
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    SplitSettlementService.toggleSplitSettled(split)
                                    try? modelContext.save()
                                }
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            } label: {
                                Image(systemName: split.isSettled ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(split.isSettled ? BrandColor.landscapeTeal : Color.secondary)
                                    .frame(width: 22)
                            }
                            .buttonStyle(.plain)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(memberName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(split.isSettled ? .secondary : .primary)
                                if isPayerSelf {
                                    Text("垫付人")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(BrandColor.tiffanyBlue)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(BrandColor.tiffanyBlue.opacity(0.14), in: Capsule())
                                }
                            }

                            if let settledAt = split.settledAt, split.isSettled, !isPayerSelf {
                                Text("已于 \(settledAt.formatted(.dateTime.month().day().hour().minute())) 结清")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer()

                        Text(shareText)
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .foregroundStyle(split.isSettled || isPayerSelf ? .secondary : .primary)

                        if !isPayerSelf {
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    SplitSettlementService.toggleSplitSettled(split)
                                    try? modelContext.save()
                                }
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            } label: {
                                Text(split.isSettled ? "已结清" : "待结账")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(split.isSettled ? BrandColor.landscapeTeal : BrandColor.portraitCoral)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        (split.isSettled ? BrandColor.landscapeTeal : BrandColor.portraitCoral).opacity(0.14),
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var settlementAccentColor: Color {
        switch settlementState {
        case .settled: return BrandColor.landscapeTeal
        case .partial: return BrandColor.goldenAmber
        case .unsettled: return BrandColor.portraitCoral
        case .none: return Color.secondary
        }
    }

    private var detailsCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                SectionHeaderView(title: "消费信息")

                ExpenseDetailRow(
                    title: "金额",
                    value: formattedAmount,
                    systemImage: "banknote"
                )

                ExpenseDetailRow(
                    title: "币种",
                    value: expense.currencyCode,
                    systemImage: "dollarsign.circle"
                )

                ExpenseDetailRow(
                    title: "类别",
                    value: expense.category.displayName,
                    systemImage: "tag"
                )

                ExpenseDetailRow(
                    title: "支付时间",
                    value: paidAtText,
                    systemImage: "calendar"
                )

                ExpenseDetailRow(
                    title: "收据",
                    value: hasReceipt ? "有收据图片" : "未添加收据",
                    systemImage: hasReceipt ? "doc.viewfinder" : "doc"
                )
            }
        }
    }

    private var notesCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                SectionHeaderView(title: "备注")

                Text(notesText)
                    .font(.body)
                    .foregroundStyle(expense.notes.isEmpty ? AppTheme.Colors.secondaryText : .primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var receiptCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                SectionHeaderView(title: "收据图片")

                if let receiptFileName {
                    LocalAsyncImage(fileName: receiptFileName, maxPixelSize: 1200, contentMode: .fit) {
                        ReceiptPlaceholderView(
                            title: "正在加载收据图片",
                            message: "若图片已被移除则会保持占位提示。",
                            systemImage: "doc.viewfinder"
                        )
                    }
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous))
                    .accessibilityLabel("收据图片，\(expense.title)，金额 \(formattedAmount)，支付时间 \(paidAtText)")
                } else {
                    ReceiptPlaceholderView(
                        title: "未添加收据",
                        message: "保存收据图片后，会在这里显示。",
                        systemImage: "doc"
                    )
                }
            }
        }
    }

    private var formattedAmount: String {
        AppTheme.Currency.formatted(
            minorUnits: expense.amountMinorUnits,
            currencyCode: expense.currencyCode
        )
    }

    private var paidAtText: String {
        AppTheme.DateFormats.string(expense.paidAt, format: AppTheme.DateFormats.dateTime)
    }

    private var notesText: String {
        expense.notes.isEmpty ? "未填写备注" : expense.notes
    }

    private var receiptFileName: String? {
        guard let receiptImageFileName = expense.receiptImageFileName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !receiptImageFileName.isEmpty else {
            return nil
        }

        return receiptImageFileName
    }

    private var hasReceipt: Bool {
        receiptFileName != nil
    }
}

private struct ExpenseDetailRow: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text(value)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: AppTheme.IconSize.medium, height: AppTheme.IconSize.medium)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ReceiptPlaceholderView: View {
    let title: String
    let message: String
    let systemImage: String

    var body: some View {
        VStack(spacing: AppTheme.Spacing.small) {
            Image(systemName: systemImage)
                .font(.system(size: AppTheme.IconSize.large, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            VStack(spacing: AppTheme.Spacing.xxSmall) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(AppTheme.Spacing.large)
        .background(
            AppTheme.Colors.elevatedBackground,
            in: RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        ExpenseDetailView(expense: TripModulePreviewData.trip.expenses[0])
    }
    .modelContainer(TripModulePreviewData.container)
}
