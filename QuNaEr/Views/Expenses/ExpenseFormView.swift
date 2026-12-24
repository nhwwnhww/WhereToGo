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
    @Query private var allTrips: [Trip]
    @Query private var allMembers: [TripMember]
    @Query private var allSplits: [ExpenseSplit]

    private let mode: Mode
    private let autoOpenReceiptPicker: Bool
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

    // Phase 2: On-device Vision OCR state
    @State private var isRunningOCR = false
    @State private var ocrResult: ReceiptOCRResult?
    @State private var ocrStatusMessage: String?

    // Phase 2: Multi-person split & carpool state
    @State private var enableSplit = false
    @State private var splitMode: ExpenseSplitMode = .equal
    @State private var payerMemberID: UUID?
    @State private var selectedParticipantIDs: Set<UUID> = []
    @State private var customShareTexts: [UUID: String] = [:]
    @State private var carpoolDriverExempt = false
    @State private var quickNewMemberName = ""
    @State private var didInitializeSplitState = false

    init(mode: Mode, autoOpenReceiptPicker: Bool = false) {
        self.mode = mode
        self.autoOpenReceiptPicker = autoOpenReceiptPicker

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

    private var targetTrip: Trip? {
        switch mode {
        case .create(let trip):
            return trip
        case .edit(let expense):
            return allTrips.first { trip in
                trip.expenses.contains(where: { $0.id == expense.id })
            }
        }
    }

    private var tripMembers: [TripMember] {
        guard let tripID = targetTrip?.id else { return [] }
        return allMembers
            .filter { $0.tripID == tripID }
            .sorted { lhs, rhs in
                if lhs.isSelf != rhs.isSelf { return lhs.isSelf }
                return lhs.createdAt < rhs.createdAt
            }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                amountCard
                quickTemplatesStrip
                categorySection
                splitSection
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
                Task { await runReceiptOCR(on: image) }
            } onCancel: {
                pickerSource = nil
            }
        }
        .onAppear {
            initializeSplitStateIfNeeded()
            if autoOpenReceiptPicker && !hasReceipt {
                isShowingReceiptSourceDialog = true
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

    private var quickTemplatesStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                quickTemplatePill(title: "⛽️ 加油拼车", category: .fuel, enableSplit: true, mode: .carpool, defaultTitle: "加油拼车")
                quickTemplatePill(title: "🚕 打车 AA", category: .transport, enableSplit: true, mode: .equal, defaultTitle: "打车")
                quickTemplatePill(title: "🍜 聚餐 AA", category: .food, enableSplit: true, mode: .equal, defaultTitle: "聚餐")
                quickTemplatePill(title: "☕️ 咖啡", category: .food, enableSplit: false, mode: .equal, defaultTitle: "咖啡")
                quickTemplatePill(title: "🎫 景点门票", category: .ticket, enableSplit: true, mode: .equal, defaultTitle: "景点门票")
            }
            .padding(.horizontal, 2)
        }
    }

    private func quickTemplatePill(
        title: String,
        category targetCategory: ExpenseCategory,
        enableSplit shouldSplit: Bool,
        mode targetMode: ExpenseSplitMode,
        defaultTitle: String
    ) -> some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                category = targetCategory
                if trimmedTitle.isEmpty {
                    self.title = defaultTitle
                }
                enableSplit = shouldSplit
                splitMode = targetMode
            }
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(AppTheme.Colors.cardBackground, in: Capsule())
                .overlay {
                    Capsule().stroke(AppTheme.Colors.border, lineWidth: 0.6)
                }
        }
        .buttonStyle(.plain)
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

    @ViewBuilder
    private var splitSection: some View {
        if targetTrip != nil {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.xSmall) {
                Text("多人分账 / 拼车")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, AppTheme.Spacing.xSmall)

                CardContainer(padding: AppTheme.Layout.compactCardPadding) {
                    VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                        Toggle(isOn: $enableSplit.animation(.easeInOut(duration: 0.2))) {
                            Label("启用多人分账", systemImage: "person.2.fill")
                                .font(.subheadline.weight(.semibold))
                        }

                        if enableSplit {
                            Divider()

                            // 快速添加同行人
                            HStack(spacing: 8) {
                                TextField("快速加人（如：小明）", text: $quickNewMemberName)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.subheadline)
                                    .submitLabel(.done)
                                    .onSubmit(quickAddMember)

                                Button("添加", action: quickAddMember)
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .disabled(quickNewMemberName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }

                            if tripMembers.count < 2 {
                                Text("至少添加 2 位同行人即可开始分账。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                // 付款人选择
                                HStack {
                                    Text("谁垫付的")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Picker("付款人", selection: $payerMemberID) {
                                        ForEach(tripMembers) { member in
                                            Text(member.name).tag(Optional(member.id))
                                        }
                                    }
                                    .pickerStyle(.menu)
                                }

                                // 分摊模式
                                Picker("分摊模式", selection: $splitMode) {
                                    ForEach(ExpenseSplitMode.allCases) { item in
                                        Text(item.displayName).tag(item)
                                    }
                                }
                                .pickerStyle(.segmented)

                                if splitMode == .carpool {
                                    Toggle("司机免分摊油费", isOn: $carpoolDriverExempt)
                                        .font(.caption.weight(.medium))
                                }

                                // 参与人勾选
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("参与分摊人员")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 8) {
                                            ForEach(tripMembers) { member in
                                                let isPicked = selectedParticipantIDs.contains(member.id)
                                                Button {
                                                    if isPicked {
                                                        selectedParticipantIDs.remove(member.id)
                                                    } else {
                                                        selectedParticipantIDs.insert(member.id)
                                                    }
                                                } label: {
                                                    Label(member.name, systemImage: isPicked ? "checkmark.circle.fill" : "circle")
                                                        .font(.caption.weight(.semibold))
                                                        .padding(.horizontal, 10)
                                                        .padding(.vertical, 6)
                                                        .foregroundStyle(isPicked ? .white : .primary)
                                                        .background(
                                                            isPicked ? BrandColor.primaryBlue : AppTheme.Colors.elevatedBackground,
                                                            in: Capsule()
                                                        )
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }
                                }

                                if splitMode == .custom {
                                    VStack(spacing: 6) {
                                        ForEach(tripMembers.filter { selectedParticipantIDs.contains($0.id) }) { member in
                                            HStack {
                                                Text(member.name)
                                                    .font(.subheadline)
                                                Spacer()
                                                TextField(
                                                    "0.00",
                                                    text: Binding(
                                                        get: { customShareTexts[member.id] ?? "" },
                                                        set: { customShareTexts[member.id] = $0 }
                                                    )
                                                )
                                                .keyboardType(.decimalPad)
                                                .multilineTextAlignment(.trailing)
                                                .frame(width: 96)
                                                .textFieldStyle(.roundedBorder)
                                            }
                                        }
                                    }
                                }

                                // 实时人均预览
                                if let previewSummary = splitPreviewSummary {
                                    Text(previewSummary)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(BrandColor.landscapeTeal)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var splitPreviewSummary: String? {
        guard enableSplit, let amountDecimal, amountDecimal > 0 else { return nil }
        let totalMinor = MoneyUtilities.minorUnits(from: amountDecimal, currencyCode: trimmedCurrencyCode)
        let shares = computedSharesMinorUnits(totalMinorUnits: totalMinor)
        guard !shares.isEmpty else { return nil }

        if splitMode == .custom {
            let sum = shares.values.reduce(0, +)
            let diff = totalMinor - sum
            if diff == 0 {
                return "自定义分摊已对齐总金额"
            } else {
                let diffText = AppTheme.Currency.formatted(minorUnits: abs(diff), currencyCode: trimmedCurrencyCode)
                return diff > 0 ? "还差 \(diffText) 未分配" : "超出总金额 \(diffText)"
            }
        } else {
            let perPerson = shares.values.first ?? 0
            let formatted = AppTheme.Currency.formatted(minorUnits: perPerson, currencyCode: trimmedCurrencyCode)
            let modeLabel = splitMode == .carpool ? "拼车分摊" : "AA 均摊"
            return "\(modeLabel)：\(shares.count) 人参与，人均约 \(formatted)"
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
            Text("收据与离线 OCR 识别")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, AppTheme.Spacing.xSmall)

            CardContainer(padding: AppTheme.Layout.compactCardPadding) {
                VStack(spacing: AppTheme.Spacing.small) {
                    receiptPreview

                    if isRunningOCR {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("正在使用本地 Vision OCR 识别小票…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else if let ocrStatusMessage {
                        Label(ocrStatusMessage, systemImage: "text.viewfinder")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(BrandColor.landscapeTeal)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    HStack(spacing: AppTheme.Spacing.small) {
                        Button {
                            isShowingReceiptSourceDialog = true
                        } label: {
                            Label(hasReceipt ? "更换收据" : "拍小票 / 选图", systemImage: "doc.viewfinder")
                                .frame(maxWidth: .infinity, minHeight: AppTheme.Layout.minimumTapTarget)
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.small))
                        .accessibilityLabel(hasReceipt ? "更换收据图片" : "添加收据图片")

                        if let currentImage = currentReceiptUIImage {
                            Button {
                                Task { await runReceiptOCR(on: currentImage) }
                            } label: {
                                Label("重新识别", systemImage: "sparkles")
                                    .frame(minHeight: AppTheme.Layout.minimumTapTarget)
                                    .padding(.horizontal, 8)
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.small))
                            .disabled(isRunningOCR)
                        }

                        if hasReceipt {
                            Button(role: .destructive) {
                                removeReceipt()
                            } label: {
                                Image(systemName: "trash")
                                    .frame(width: AppTheme.Layout.minimumTapTarget, height: AppTheme.Layout.minimumTapTarget)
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

    private var currentReceiptUIImage: UIImage? {
        if let selectedReceiptImage { return selectedReceiptImage }
        if let receiptImageFileName, !isReceiptMarkedForDeletion {
            return ImageStorageService.loadImage(fileName: receiptImageFileName)
        }
        return nil
    }

    private func runReceiptOCR(on image: UIImage) async {
        isRunningOCR = true
        ocrStatusMessage = nil
        defer { isRunningOCR = false }

        do {
            let result = try await ReceiptOCRService.recognize(image: image, defaultCurrencyCode: trimmedCurrencyCode)
            ocrResult = result

            var appliedFields: [String] = []
            if let detectedCurrency = result.currencyCode, Self.currencyCodes.contains(detectedCurrency) {
                currencyCode = detectedCurrency
            }
            if let minor = result.amountMinorUnits, minor > 0 {
                amountText = MoneyUtilities.inputText(fromMinorUnits: minor, currencyCode: currencyCode)
                appliedFields.append("金额")
            }
            if let merchant = result.merchantName, trimmedTitle.isEmpty {
                title = merchant
                appliedFields.append("商户")
            }
            if let date = result.date {
                paidAt = date
                appliedFields.append("日期")
            }

            if appliedFields.isEmpty {
                ocrStatusMessage = "已扫描收据，但未识别出明确总金额，请手动确认。"
            } else {
                let conf = Int((result.confidence * 100).rounded())
                ocrStatusMessage = "已自动填入：\(appliedFields.joined(separator: "、"))（置信度 \(conf)%）"
            }
        } catch {
            ocrStatusMessage = "小票识别失败，可手动输入金额。"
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
                title: "拍小票自动填金额",
                message: "拍照或从相册选择收据，自动离线识别金额、商户和日期。",
                systemImage: "doc.viewfinder"
            )
        }
    }

    private func initializeSplitStateIfNeeded() {
        guard !didInitializeSplitState, let trip = targetTrip else { return }
        didInitializeSplitState = true

        // 确保默认存在“我”作为成员
        if tripMembers.isEmpty {
            let selfMember = TripMember(tripID: trip.id, name: "我", isSelf: true)
            modelContext.insert(selfMember)
            try? modelContext.save()
        }

        let members = allMembers.filter { $0.tripID == trip.id }
        if case .edit(let expense) = mode {
            let existingSplits = allSplits.filter { $0.expenseID == expense.id }
            if !existingSplits.isEmpty {
                enableSplit = true
                payerMemberID = existingSplits.first?.payerMemberID
                splitMode = existingSplits.first?.splitMode ?? .equal
                selectedParticipantIDs = Set(existingSplits.map(\.memberID))
                for s in existingSplits {
                    customShareTexts[s.memberID] = MoneyUtilities.inputText(
                        fromMinorUnits: s.shareMinorUnits,
                        currencyCode: expense.currencyCode
                    )
                }
                return
            }
        }

        payerMemberID = members.first(where: \.isSelf)?.id ?? members.first?.id
        selectedParticipantIDs = Set(members.map(\.id))
    }

    private func quickAddMember() {
        guard let trip = targetTrip else { return }
        let trimmed = quickNewMemberName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if tripMembers.isEmpty {
            let me = TripMember(tripID: trip.id, name: "我", isSelf: true)
            modelContext.insert(me)
            selectedParticipantIDs.insert(me.id)
            payerMemberID = me.id
        }

        let member = TripMember(tripID: trip.id, name: trimmed, isSelf: false)
        modelContext.insert(member)
        try? modelContext.save()

        selectedParticipantIDs.insert(member.id)
        if payerMemberID == nil {
            payerMemberID = member.id
        }
        quickNewMemberName = ""
    }

    private func computedSharesMinorUnits(totalMinorUnits: Int) -> [UUID: Int] {
        let orderedParticipants = tripMembers.map(\.id).filter { selectedParticipantIDs.contains($0) }
        guard !orderedParticipants.isEmpty else { return [:] }

        switch splitMode {
        case .equal:
            return SplitSettlementService.equalShares(totalMinorUnits: totalMinorUnits, memberIDs: orderedParticipants)
        case .carpool:
            return SplitSettlementService.carpoolShares(
                totalMinorUnits: totalMinorUnits,
                participantIDs: orderedParticipants,
                driverID: payerMemberID,
                driverExempt: carpoolDriverExempt
            )
        case .custom:
            var map: [UUID: Int] = [:]
            for id in orderedParticipants {
                let text = customShareTexts[id] ?? ""
                if let dec = MoneyUtilities.decimal(fromUserInput: text), dec > 0 {
                    map[id] = MoneyUtilities.minorUnits(from: dec, currencyCode: trimmedCurrencyCode)
                }
            }
            return map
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
            let savedExpenseID: UUID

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
                    ocrRawText: ocrResult?.rawText,
                    ocrParsedMerchantName: ocrResult?.merchantName,
                    ocrParsedAmountMinorUnits: ocrResult?.amountMinorUnits,
                    ocrParsedCurrencyCode: ocrResult?.currencyCode,
                    ocrParsedDate: ocrResult?.date,
                    ocrConfidence: ocrResult?.confidence,
                    ocrReviewedAt: ocrResult != nil ? now : nil,
                    createdAt: now,
                    updatedAt: now
                )
                modelContext.insert(expense)
                trip.expenses.append(expense)
                trip.updatedAt = now
                savedExpenseID = expense.id
            case .edit(let expense):
                expense.title = expenseTitleForSave
                expense.amountMinorUnits = amountMinorUnits
                expense.currencyCode = trimmedCurrencyCode
                expense.category = category
                expense.paidAt = paidAt
                expense.notes = trimmedNotes
                expense.receiptImageFileName = finalReceiptFileName
                if let ocrResult {
                    expense.ocrRawText = ocrResult.rawText
                    expense.ocrParsedMerchantName = ocrResult.merchantName
                    expense.ocrParsedAmountMinorUnits = ocrResult.amountMinorUnits
                    expense.ocrParsedCurrencyCode = ocrResult.currencyCode
                    expense.ocrParsedDate = ocrResult.date
                    expense.ocrConfidence = ocrResult.confidence
                    expense.ocrReviewedAt = now
                }
                expense.updatedAt = now
                savedExpenseID = expense.id
            }

            // 更新分账记录
            if let trip = targetTrip {
                for oldSplit in allSplits where oldSplit.expenseID == savedExpenseID {
                    modelContext.delete(oldSplit)
                }

                if enableSplit, let payerID = payerMemberID ?? tripMembers.first?.id {
                    let shares = computedSharesMinorUnits(totalMinorUnits: amountMinorUnits)
                    for (memberID, shareMinor) in shares where shareMinor > 0 {
                        let split = ExpenseSplit(
                            expenseID: savedExpenseID,
                            tripID: trip.id,
                            payerMemberID: payerID,
                            memberID: memberID,
                            shareMinorUnits: shareMinor,
                            splitMode: splitMode,
                            createdAt: now
                        )
                        modelContext.insert(split)
                    }
                }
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
        ocrResult = nil
        ocrStatusMessage = nil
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
