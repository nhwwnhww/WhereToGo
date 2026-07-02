import SwiftData
import SwiftUI
import UIKit

struct ExpenseFormView: View {
    enum Mode {
        case create(Trip)
        case edit(Expense)
    }

    private static let currencyCodes = ["AUD", "CNY", "USD", "JPY", "EUR", "GBP"]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    private let mode: Mode
    private let originalReceiptImageFileName: String?

    @State private var title: String
    @State private var amountText: String
    @State private var currencyCode: String
    @State private var category: ExpenseCategory
    @State private var paidAt: Date
    @State private var notes: String
    @State private var receiptImageFileName: String?
    @State private var selectedReceiptImage: UIImage?
    @State private var isReceiptMarkedForDeletion: Bool
    @State private var pickerSource: ImagePickerSource?
    @State private var isShowingReceiptSourceDialog = false
    @State private var saveError: String?
    @FocusState private var focusedField: Field?

    init(mode: Mode) {
        self.mode = mode

        switch mode {
        case .create(let trip):
            self.originalReceiptImageFileName = nil
            _title = State(initialValue: "")
            _amountText = State(initialValue: "")
            _currencyCode = State(initialValue: Self.validCurrencyCode(trip.currencyCode))
            _category = State(initialValue: .food)
            _paidAt = State(initialValue: .now)
            _notes = State(initialValue: "")
            _receiptImageFileName = State(initialValue: nil)
            _selectedReceiptImage = State(initialValue: nil)
            _isReceiptMarkedForDeletion = State(initialValue: false)
        case .edit(let expense):
            let receiptFileName = Self.normalizedFileName(expense.receiptImageFileName)
            self.originalReceiptImageFileName = receiptFileName
            _title = State(initialValue: expense.title)
            _amountText = State(initialValue: Self.amountText(from: expense))
            _currencyCode = State(initialValue: Self.validCurrencyCode(expense.currencyCode))
            _category = State(initialValue: expense.category)
            _paidAt = State(initialValue: expense.paidAt)
            _notes = State(initialValue: expense.notes)
            _receiptImageFileName = State(initialValue: receiptFileName)
            _selectedReceiptImage = State(initialValue: nil)
            _isReceiptMarkedForDeletion = State(initialValue: false)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                amountCard
                categorySection
                detailsCard
                receiptCard
                feedbackCard
            }
            .padding(.horizontal, AppTheme.Spacing.medium)
            .padding(.top, AppTheme.Spacing.small)
            .padding(.bottom, 104)
        }
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .background(AppTheme.Colors.screenBackground)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("关闭") {
                    dismiss()
                }
                .accessibilityLabel("关闭消费表单")
            }

            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    focusedField = nil
                }
                .accessibilityLabel("收起键盘")
            }
        }
        .safeAreaInset(edge: .bottom) {
            ExpenseSaveButton(isEnabled: canSave) {
                save()
            }
            .padding(.horizontal, AppTheme.Spacing.medium)
            .padding(.vertical, AppTheme.Spacing.small)
            .background(.regularMaterial)
        }
        .confirmationDialog("收据图片", isPresented: $isShowingReceiptSourceDialog, titleVisibility: .visible) {
            Button("拍照添加收据") {
                pickerSource = .camera
            }

            Button("从相册选择收据") {
                pickerSource = .photoLibrary
            }

            Button("取消", role: .cancel) {}
        }
        .sheet(item: $pickerSource) { source in
            ImagePickerView(source: source) { image in
                selectedReceiptImage = image
                isReceiptMarkedForDeletion = false
                pickerSource = nil
            } onCancel: {
                pickerSource = nil
            }
        }
    }

    private var navigationTitle: String {
        switch mode {
        case .create:
            "添加消费"
        case .edit:
            "编辑消费"
        }
    }

    private var amountCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                MoneyInputField(
                    "金额",
                    text: $amountText,
                    currencyCode: currencyCode,
                    errorMessage: amountValidationMessage,
                    accessibilityLabel: "消费金额",
                    inputFont: .largeTitle.weight(.bold)
                )
                .focused($focusedField, equals: .amount)

                HStack(spacing: AppTheme.Spacing.small) {
                    Label("币种", systemImage: "dollarsign.circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Spacer(minLength: AppTheme.Spacing.small)

                    Picker("币种", selection: $currencyCode) {
                        ForEach(Self.currencyCodes, id: \.self) { code in
                            Text(code).tag(code)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }
        }
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.xSmall) {
            Text("类别")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, AppTheme.Spacing.xSmall)

            ExpenseCategoryGrid(selectedCategory: $category)
        }
    }

    private var detailsCard: some View {
        CardContainer(padding: AppTheme.Layout.compactCardPadding) {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                compactTextField(
                    title: "标题",
                    placeholder: "标题（可选）",
                    text: $title,
                    field: .title,
                    lineLimit: 1...1
                )

                Divider()

                DatePicker("支付时间", selection: $paidAt)
                    .datePickerStyle(.compact)
                    .font(.subheadline)

                Divider()

                compactTextField(
                    title: "备注",
                    placeholder: "备注（可选）",
                    text: $notes,
                    field: .notes,
                    lineLimit: 2...4
                )
            }
        }
    }

    private var receiptCard: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.xSmall) {
            Text("收据")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, AppTheme.Spacing.xSmall)

            CardContainer(padding: AppTheme.Layout.compactCardPadding) {
                VStack(spacing: AppTheme.Spacing.small) {
                    receiptPreview

                    HStack(spacing: AppTheme.Spacing.small) {
                        Button {
                            isShowingReceiptSourceDialog = true
                        } label: {
                            Label(hasReceipt ? "更换收据" : "添加收据", systemImage: "photo.badge.plus")
                                .frame(maxWidth: .infinity, minHeight: AppTheme.Layout.minimumTapTarget)
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.small))
                        .accessibilityLabel(hasReceipt ? "更换收据图片" : "添加收据图片")

                        if hasReceipt {
                            Button(role: .destructive) {
                                removeReceipt()
                            } label: {
                                Label("删除", systemImage: "trash")
                                    .frame(maxWidth: .infinity, minHeight: AppTheme.Layout.minimumTapTarget)
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.small))
                            .accessibilityLabel("删除已选择的收据图片")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var feedbackCard: some View {
        if !validationMessages.isEmpty || saveError != nil {
            CardContainer(padding: AppTheme.Layout.compactCardPadding) {
                VStack(alignment: .leading, spacing: AppTheme.Spacing.xSmall) {
                    ForEach(validationMessages, id: \.self) { message in
                        Label(message, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }

                    if let saveError {
                        Label(saveError, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }
                }
                .font(.caption)
            }
        }
    }

    private func compactTextField(
        title: String,
        placeholder: String,
        text: Binding<String>,
        field: Field,
        lineLimit: ClosedRange<Int>
    ) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.xSmall) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            TextField(placeholder, text: text, axis: .vertical)
                .lineLimit(lineLimit)
                .textInputAutocapitalization(.sentences)
                .focused($focusedField, equals: field)
                .submitLabel(field == .title ? .next : .done)
                .onSubmit {
                    focusedField = field == .title ? .notes : nil
                }
                .padding(.horizontal, AppTheme.Spacing.small)
                .padding(.vertical, AppTheme.Spacing.xSmall)
                .background(
                    AppTheme.Colors.elevatedBackground,
                    in: RoundedRectangle(cornerRadius: AppTheme.Radius.small, style: .continuous)
                )
        }
    }

    @ViewBuilder
    private var receiptPreview: some View {
        if let selectedReceiptImage {
            Image(uiImage: selectedReceiptImage)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: 160)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous))
                .accessibilityLabel("已选择的收据图片")
        } else if let receiptImageFileName, !isReceiptMarkedForDeletion {
            if let existingReceiptImage = ImageStorageService.loadImage(fileName: receiptImageFileName) {
                Image(uiImage: existingReceiptImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 160)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous))
                    .accessibilityLabel("当前收据图片")
            } else {
                ReceiptFormPlaceholderView(
                    title: "未找到收据图片",
                    message: "原收据图片可能已被移动或删除，当前无法显示。",
                    systemImage: "photo.badge.exclamationmark"
                )
            }
        } else {
            ReceiptFormPlaceholderView(
                title: "未添加收据",
                message: "可以拍照或从相册选择收据图片。",
                systemImage: "doc"
            )
        }
    }

    private var validationMessages: [String] {
        var messages: [String] = []

        if trimmedCurrencyCode.isEmpty {
            messages.append("币种不能为空。")
        }

        return messages
    }

    private var canSave: Bool {
        validationMessages.isEmpty && amountValidationMessage == nil
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var expenseTitleForSave: String {
        trimmedTitle.isEmpty ? category.displayName : trimmedTitle
    }

    private var trimmedCurrencyCode: String {
        currencyCode.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedNotes: String {
        notes.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var currentReceiptImageFileName: String? {
        isReceiptMarkedForDeletion ? nil : receiptImageFileName
    }

    private var hasReceipt: Bool {
        selectedReceiptImage != nil || currentReceiptImageFileName != nil
    }

    private var amountDecimal: Decimal? {
        let trimmed = amountText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        return MoneyUtilities.decimal(fromUserInput: trimmed)
    }

    private var amountValidationMessage: String? {
        let trimmed = amountText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return "金额不能为空。"
        }

        guard let amountDecimal else {
            return "金额请输入有效数字。"
        }

        if amountDecimal <= 0 {
            return "金额必须大于 0。"
        }

        return nil
    }

    private func save() {
        guard canSave, let amountDecimal else { return }

        let now = Date()
        let amountMinorUnits = MoneyUtilities.minorUnits(
            from: amountDecimal,
            currencyCode: trimmedCurrencyCode
        )
        var savedNewReceiptFileName: String?

        do {
            let finalReceiptFileName = try resolvedReceiptFileName(savedNewReceiptFileName: &savedNewReceiptFileName)

            switch mode {
            case .create(let trip):
                let expense = Expense(
                    title: expenseTitleForSave,
                    amountMinorUnits: amountMinorUnits,
                    currencyCode: trimmedCurrencyCode,
                    category: category,
                    paidAt: paidAt,
                    notes: trimmedNotes,
                    receiptImageFileName: finalReceiptFileName,
                    createdAt: now,
                    updatedAt: now
                )
                modelContext.insert(expense)
                trip.expenses.append(expense)
                trip.updatedAt = now
            case .edit(let expense):
                expense.title = expenseTitleForSave
                expense.amountMinorUnits = amountMinorUnits
                expense.currencyCode = trimmedCurrencyCode
                expense.category = category
                expense.paidAt = paidAt
                expense.notes = trimmedNotes
                expense.receiptImageFileName = finalReceiptFileName
                expense.updatedAt = now
            }

            try modelContext.save()
            do {
                try deleteReplacedOrRemovedReceipt(finalReceiptFileName: finalReceiptFileName)
            } catch {
                saveError = "消费已保存，但旧收据图片没有删除成功。请稍后重试。"
                return
            }

            dismiss()
        } catch {
            if let savedNewReceiptFileName {
                do {
                    try ImageStorageService.deleteImage(fileName: savedNewReceiptFileName)
                } catch {
                    saveError = "保存失败，临时收据图片也未能清理。请稍后重试。"
                    return
                }
            }
            saveError = "保存失败，请稍后重试。"
        }
    }

    private func resolvedReceiptFileName(savedNewReceiptFileName: inout String?) throws -> String? {
        if let selectedReceiptImage {
            let fileName = try ImageStorageService.saveImage(selectedReceiptImage)
            savedNewReceiptFileName = fileName
            return fileName
        }

        if isReceiptMarkedForDeletion {
            return nil
        }

        return receiptImageFileName
    }

    private func deleteReplacedOrRemovedReceipt(finalReceiptFileName: String?) throws {
        guard let originalReceiptImageFileName,
              originalReceiptImageFileName != finalReceiptFileName else {
            return
        }

        try ImageStorageService.deleteImage(fileName: originalReceiptImageFileName)
    }

    private func removeReceipt() {
        selectedReceiptImage = nil
        receiptImageFileName = nil
        isReceiptMarkedForDeletion = true
    }

    private static func validCurrencyCode(_ code: String) -> String {
        currencyCodes.contains(code) ? code : "AUD"
    }

    private static func amountText(from expense: Expense) -> String {
        MoneyUtilities.inputText(
            fromMinorUnits: expense.amountMinorUnits,
            currencyCode: expense.currencyCode
        )
    }

    private static func normalizedFileName(_ fileName: String?) -> String? {
        guard let trimmedFileName = fileName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmedFileName.isEmpty else {
            return nil
        }

        return trimmedFileName
    }
}

private enum Field: Hashable {
    case amount
    case title
    case notes
}

private struct ExpenseCategoryGrid: View {
    @Binding var selectedCategory: ExpenseCategory

    private static let columns = Array(
        repeating: GridItem(.flexible(minimum: 0), spacing: AppTheme.Spacing.xxSmall),
        count: 4
    )

    private var categories: [ExpenseCategory] {
        ExpenseCategory.allCases.sorted { lhs, rhs in
            lhs.sortOrder < rhs.sortOrder
        }
    }

    var body: some View {
        CardContainer(padding: AppTheme.Layout.compactCardPadding) {
            LazyVGrid(columns: Self.columns, spacing: AppTheme.Spacing.xxSmall) {
                ForEach(categories) { category in
                    ExpenseCategoryChip(
                        category: category,
                        isSelected: category == selectedCategory
                    ) {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            selectedCategory = category
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct ExpenseCategoryChip: View {
    let category: ExpenseCategory
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: AppTheme.Spacing.xxSmall) {
                    Image(systemName: category.iconName)
                        .font(.system(size: AppTheme.IconSize.small, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : AppTheme.Colors.secondaryText)
                        .frame(height: AppTheme.IconSize.medium)
                        .accessibilityHidden(true)

                    Text(category.displayName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : .primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, minHeight: 58, maxHeight: 64)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: AppTheme.IconSize.small, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(AppTheme.Spacing.xxSmall)
                        .accessibilityHidden(true)
                }
            }
            .background(chipBackground)
            .overlay {
                RoundedRectangle(cornerRadius: AppTheme.Radius.small, style: .continuous)
                    .stroke(
                        isSelected ? Color.accentColor : AppTheme.Colors.border,
                        lineWidth: isSelected ? 1.5 : 0.5
                    )
            }
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.small, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.Radius.small, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(category.displayName)
        .accessibilityValue(isSelected ? "已选择" : "未选择")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var chipBackground: Color {
        isSelected ? Color.accentColor.opacity(0.14) : AppTheme.Colors.elevatedBackground
    }
}

private struct ExpenseSaveButton: View {
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("保存", systemImage: "checkmark")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.plain)
        .foregroundStyle(isEnabled ? Color.white : AppTheme.Colors.secondaryText)
        .background(
            isEnabled ? Color.accentColor : AppTheme.Colors.elevatedBackground,
            in: RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous)
                .stroke(isEnabled ? Color.accentColor : AppTheme.Colors.border, lineWidth: 1)
        }
        .disabled(!isEnabled)
        .accessibilityLabel("保存消费记录")
        .accessibilityHint(isEnabled ? "保存当前消费记录" : "请输入有效金额后保存")
    }
}

private struct ReceiptFormPlaceholderView: View {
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
        .padding(AppTheme.Spacing.medium)
        .background(
            AppTheme.Colors.elevatedBackground,
            in: RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }
}

#Preview("Create") {
    NavigationStack {
        ExpenseFormView(mode: .create(TripModulePreviewData.trip))
    }
    .modelContainer(TripModulePreviewData.container)
}

#Preview("Edit") {
    NavigationStack {
        ExpenseFormView(mode: .edit(TripModulePreviewData.trip.expenses[0]))
    }
    .modelContainer(TripModulePreviewData.container)
}
