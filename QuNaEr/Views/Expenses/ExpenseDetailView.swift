import SwiftUI
import UIKit

struct ExpenseDetailView: View {
    @State private var isShowingEditForm = false

    let expense: Expense

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                headerCard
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
                Text(expense.title)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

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

                if receiptFileName != nil {
                    if let receiptImage {
                        Image(uiImage: receiptImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous))
                            .accessibilityLabel("收据图片，\(expense.title)，金额 \(formattedAmount)，支付时间 \(paidAtText)")
                    } else {
                        ReceiptPlaceholderView(
                            title: "未找到收据图片",
                            message: "原收据图片可能已被移动或删除，当前无法显示。",
                            systemImage: "photo.badge.exclamationmark"
                        )
                    }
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

    private var receiptImage: UIImage? {
        guard let receiptFileName else {
            return nil
        }

        return ImageStorageService.loadImage(fileName: receiptFileName)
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
