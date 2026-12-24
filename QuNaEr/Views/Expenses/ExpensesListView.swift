import SwiftData
import SwiftUI
import UIKit

struct ExpensesListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var allMembers: [TripMember]
    @Query private var allSplits: [ExpenseSplit]
    @AppStorage(ExpenseDisplayScope.storageKey) private var displayScopeRaw: String = ExpenseDisplayScope.personal.rawValue

    @State private var activeFormSheet: ExpenseFormLaunch?
    @State private var editingExpense: Expense?
    @State private var triagingExpense: Expense?
    @State private var showingApplePayGuide = false
    @State private var showingBudgetEditor = false
    @State private var showingSettlement = false
    @State private var showingCharts = false
    @State private var exportShareItem: ExportShareItem?
    @State private var exportErrorMessage: String?
    @State private var deleteErrorMessage: String?
    @State private var searchText = ""
    @State private var selectedCategoryFilter: ExpenseCategoryFilter = .all
    @State private var selectedDateRangeFilter: ExpenseDateRangeFilter = .all

    let trip: Trip

    private var displayScope: ExpenseDisplayScope {
        ExpenseDisplayScope(rawValue: displayScopeRaw) ?? .personal
    }

    private var tripMembers: [TripMember] {
        allMembers.filter { $0.tripID == trip.id }
    }

    private var tripSplits: [ExpenseSplit] {
        allSplits.filter { $0.tripID == trip.id }
    }

    private var pendingTransferCount: Int {
        let balances = SplitSettlementService.computeBalances(members: tripMembers, splits: tripSplits)
        return SplitSettlementService.computeMinimumTransfers(balances: balances).count
    }

    private var memberNameByID: [UUID: String] {
        Dictionary(uniqueKeysWithValues: tripMembers.map { ($0.id, $0.name) })
    }

    private var splitsByExpenseID: [UUID: [ExpenseSplit]] {
        Dictionary(grouping: tripSplits, by: \.expenseID)
    }

    private var pendingTriageExpenses: [Expense] {
        sortedExpenses.filter { $0.needsTriage }
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if sortedExpenses.isEmpty {
                    emptyContent
                } else {
                    filteredExpensesContent
                }
            }

            floatingQuickDock
                .padding(.trailing, AppTheme.Spacing.medium)
                .padding(.bottom, AppTheme.Spacing.medium)
        }
        .navigationTitle("消费账本")
        .searchable(text: $searchText, prompt: "搜索商户、标题或备注")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showingApplePayGuide = true
                } label: {
                    Image(systemName: "creditcard.and.123")
                        .foregroundStyle(BrandColor.tiffanyBlue)
                        .accessibilityTapTarget()
                }
                .accessibilityLabel("Apple Pay 自动记账配置")

                Button {
                    exportExpensesCSV()
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .accessibilityTapTarget()
                }
                .accessibilityLabel("导出消费 CSV")

                Button {
                    showingSettlement = true
                } label: {
                    Image(systemName: "person.2.fill")
                        .accessibilityTapTarget()
                }
                .accessibilityLabel("分账与结账")

                Button {
                    showingCharts = true
                } label: {
                    Image(systemName: "chart.bar.xaxis")
                        .accessibilityTapTarget()
                }
                .accessibilityLabel("查看消费统计")
            }
        }
        .sheet(item: $activeFormSheet) { launch in
            NavigationStack {
                ExpenseFormView(mode: .create(trip), autoOpenReceiptPicker: launch == .receiptOCR)
            }
        }
        .sheet(item: $editingExpense) { expense in
            NavigationStack {
                ExpenseFormView(mode: .edit(expense))
            }
        }
        .sheet(item: $triagingExpense) { expense in
            ExpenseTriageSheet(
                expense: expense,
                trip: trip,
                members: tripMembers,
                existingSplits: tripSplits
            )
        }
        .sheet(isPresented: $showingApplePayGuide) {
            ApplePayAutomationGuideSheet {
                simulateApplePayCapture()
            }
        }
        .sheet(isPresented: $showingBudgetEditor) {
            TripBudgetEditorSheet(
                trip: trip,
                personalSpentMinorUnits: personalSpentMinorUnits
            )
        }
        .sheet(item: $exportShareItem) { item in
            ActivityShareSheet(activityItems: [item.url])
                .ignoresSafeArea()
        }
        .alert("导出失败", isPresented: isShowingExportError) {
            Button("确定") { exportErrorMessage = nil }
        } message: {
            Text(exportErrorMessage ?? "请稍后重试。")
        }
        .alert("删除失败", isPresented: isShowingDeleteError) {
            Button("确定") { deleteErrorMessage = nil }
        } message: {
            Text(deleteErrorMessage ?? "请稍后重试。")
        }
        .navigationDestination(isPresented: $showingSettlement) {
            TripSettlementView(trip: trip)
        }
        .navigationDestination(isPresented: $showingCharts) {
            ExpenseChartsView(trip: trip)
        }
        .background(AppTheme.Colors.screenBackground)
    }

    private var floatingQuickDock: some View {
        HStack(spacing: 10) {
            Button {
                activeFormSheet = .receiptOCR
            } label: {
                Label("拍小票", systemImage: "doc.viewfinder")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .glassCard(cornerRadius: 999)
            }
            .buttonStyle(.plain)

            Button {
                activeFormSheet = .manual
            } label: {
                Label("记一笔", systemImage: "plus")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(BrandColor.heroGradient, in: Capsule())
                    .shadow(color: BrandColor.primaryBlue.opacity(0.35), radius: 10, x: 0, y: 4)
            }
            .buttonStyle(.plain)
        }
    }

    private var heroBudgetCard: some View {
        let personalSpent = personalSpentMinorUnits
        let teamSpent = teamSpentMinorUnits
        let budget = trip.budgetMinorUnits
        let ratio = budget > 0 ? min(Double(personalSpent) / Double(budget), 1.0) : 0
        let isOverBudget = budget > 0 && personalSpent > budget
        let dailyAvg = dailyAverageMinorUnits
        let isFiltered = selectedCategoryFilter != .all || selectedDateRangeFilter != .all || !trimmedSearchText.isEmpty

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                HStack(spacing: 2) {
                    ForEach(ExpenseDisplayScope.allCases) { scope in
                        let isSelected = displayScope == scope
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                displayScopeRaw = scope.rawValue
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: scope.systemImage)
                                    .font(.system(size: 10, weight: .bold))
                                Text(scope == .team && groupSize > 1 ? "团队总计·\(groupSize)人" : scope.shortLabel)
                                    .font(.caption2.weight(.bold))
                            }
                            .foregroundStyle(isSelected ? BrandColor.deepGraphite : .white.opacity(0.85))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                isSelected ? Color.white : Color.clear,
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(.white.opacity(0.18), in: Capsule())

                Spacer(minLength: 4)

                if teamSpent != personalSpent || groupSize > 1 {
                    Text(
                        displayScope == .personal
                            ? "团队 \(formattedTripMoney(teamSpent))"
                            : "我的 \(formattedTripMoney(personalSpent))"
                    )
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                }
            }

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(
                        isFiltered
                            ? (displayScope == .personal ? "当前筛选 · 我的花费" : "当前筛选 · 团队总计")
                            : (displayScope == .personal ? "我的总花费" : "团队总花费（\(groupSize)人）")
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.84))

                    Text(formattedTripMoney(filteredSpentMinorUnits))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text(displayScope == .personal ? "我的日均" : "团队日均")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.78))
                    Text(formattedTripMoney(dailyAvg))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                }
            }

            if budget > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(.white.opacity(0.22))
                            Capsule()
                                .fill(isOverBudget ? BrandColor.portraitCoral : Color.white)
                                .frame(width: max(8, geo.size.width * ratio))
                                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: ratio)
                        }
                    }
                    .frame(height: 8)

                    HStack {
                        let remaining = budget - personalSpent
                        Text(isOverBudget ? "我的预算已超支 \(formattedTripMoney(abs(remaining)))" : "我的剩余预算 \(formattedTripMoney(remaining))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.92))
                        Spacer()
                        Button {
                            showingBudgetEditor = true
                        } label: {
                            HStack(spacing: 4) {
                                Text("预算 \(formattedTripMoney(budget)) · \(Int((Double(personalSpent) / Double(budget) * 100).rounded()))%")
                                    .font(.caption2.weight(.medium))
                                Image(systemName: "pencil")
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.16), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                Button {
                    showingBudgetEditor = true
                } label: {
                    Label("设定个人预算", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.white.opacity(0.18), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                Button {
                    showingSettlement = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: pendingTransferCount == 0 && !tripSplits.isEmpty ? "checkmark.seal.fill" : "person.2.fill")
                        Text(
                            pendingTransferCount > 0
                                ? "待结账 · \(pendingTransferCount) 笔"
                                : (!tripSplits.isEmpty ? "账目已结清" : "分账结账（\(max(tripMembers.count, 1))人）")
                        )
                        .lineLimit(1)
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    showingCharts = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chart.pie.fill")
                        Text("消费图表")
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .background(
            isOverBudget ? BrandColor.goldenGradient : BrandColor.heroGradient,
            in: RoundedRectangle(cornerRadius: AppTheme.Radius.xLarge, style: .continuous)
        )
        .shadow(color: BrandColor.primaryBlue.opacity(0.22), radius: 14, x: 0, y: 6)
    }

    private var emptyContent: some View {
        ScrollView {
            VStack(spacing: AppTheme.Spacing.large) {
                heroBudgetCard

                if !pendingTriageExpenses.isEmpty {
                    pendingTriageCard
                }

                EmptyStateView(
                    title: "还没有消费记录",
                    message: "点右下角「拍小票」自动识别金额，或「记一笔」支持 AA 均摊与拼车油费分账。",
                    systemImage: "creditcard",
                    actionTitle: "拍小票记一笔",
                    actionAccessibilityLabel: "拍小票记一笔"
                ) {
                    activeFormSheet = .receiptOCR
                }
            }
            .padding(AppTheme.Spacing.medium)
            .padding(.bottom, 84)
        }
    }

    private var filteredExpensesContent: some View {
        List {
            heroBudgetCard
                .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

            if !pendingTriageExpenses.isEmpty {
                pendingTriageCard
                    .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 8, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }

            categoryChipsBar
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

            if groupedByDay.isEmpty {
                EmptyStateView(
                    title: "没有匹配的消费记录",
                    message: "试试切换其他分类或清空搜索关键词。",
                    systemImage: "magnifyingglass"
                )
                .listRowInsets(EdgeInsets(top: 24, leading: 16, bottom: 24, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } else {
                ForEach(groupedByDay) { dayGroup in
                    Section {
                        ForEach(dayGroup.expenses) { expense in
                            NavigationLink {
                                ExpenseDetailView(expense: expense)
                            } label: {
                                ExpenseRowCard(
                                    expense: expense,
                                    splits: splitsByExpenseID[expense.id] ?? [],
                                    memberNameByID: memberNameByID,
                                    displayScope: displayScope,
                                    shareSummary: shareSummary(for: expense)
                                )
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                Button {
                                    editingExpense = expense
                                } label: {
                                    Label("编辑", systemImage: "pencil")
                                }
                                .tint(BrandColor.primaryBlue)

                                if let expSplits = splitsByExpenseID[expense.id], !expSplits.isEmpty {
                                    let isSettled = SplitSettlementService.settlementState(for: expSplits).isFullySettled
                                    Button {
                                        toggleExpenseSettled(expSplits, currentlySettled: isSettled)
                                    } label: {
                                        Label(isSettled ? "设为未结" : "已结清", systemImage: isSettled ? "arrow.uturn.backward.circle" : "checkmark.circle.fill")
                                    }
                                    .tint(isSettled ? BrandColor.goldenAmber : BrandColor.landscapeTeal)
                                }
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    deleteExpense(expense)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                            .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        }
                    } header: {
                        HStack {
                            Text(dayGroup.title)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("\(displayScope == .personal ? "我的小计" : "团队小计") \(formattedTripMoney(dayGroup.subtotalMinorUnits))")
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .textCase(nil)
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                    }
                }
            }

            // 底部留白，避免最后一条被悬浮按钮遮挡
            Color.clear
                .frame(height: 76)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(AppTheme.Colors.screenBackground)
    }

    private var categoryChipsBar: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ExpenseCategoryFilter.allCases) { filter in
                        let isSelected = selectedCategoryFilter == filter
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                selectedCategoryFilter = filter
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if let cat = filter.category {
                                    Image(systemName: cat.iconName)
                                        .font(.caption2)
                                }
                                Text(filter.displayName)
                                    .font(.caption.weight(.semibold))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(isSelected ? .white : .primary)
                            .background(
                                isSelected ? (filter.category?.tintColor ?? BrandColor.primaryBlue) : AppTheme.Colors.cardBackground,
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }

            HStack(spacing: 6) {
                ForEach(ExpenseDateRangeFilter.allCases) { range in
                    let isSelected = selectedDateRangeFilter == range
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            selectedDateRangeFilter = range
                        }
                    } label: {
                        Text(range.displayName)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .foregroundStyle(isSelected ? BrandColor.primaryBlue : .secondary)
                            .background(
                                isSelected ? BrandColor.primaryBlue.opacity(0.12) : Color.clear,
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text("共 \(filteredExpenses.count) 笔")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
        }
    }

    private func shareSummary(for expense: Expense) -> ExpenseShareSummary {
        SplitSettlementService.resolveShare(for: expense, members: tripMembers, splits: tripSplits)
    }

    private var groupSize: Int {
        SplitSettlementService.effectiveGroupSize(expenses: trip.expenses, members: tripMembers, splits: tripSplits)
    }

    private var groupedByDay: [DailyExpenseGroup] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filteredExpenses) { expense in
            calendar.startOfDay(for: expense.paidAt)
        }
        return grouped.map { day, items in
            let sorted = items.sorted { $0.paidAt > $1.paidAt }
            let subtotal = sorted.reduce(0) { $0 + shareSummary(for: $1).amountMinorUnits(for: displayScope) }
            return DailyExpenseGroup(date: day, expenses: sorted, subtotalMinorUnits: subtotal)
        }
        .sorted { $0.date > $1.date }
    }

    private var filteredExpenses: [Expense] {
        sortedExpenses.filter { expense in
            matchesSearchText(expense)
                && matchesSelectedCategory(expense)
                && matchesSelectedDateRange(expense)
        }
    }

    private var sortedExpenses: [Expense] {
        trip.expenses.sorted { $0.paidAt > $1.paidAt }
    }

    private var personalSpentMinorUnits: Int {
        SplitSettlementService.totalMinorUnits(for: trip.expenses, scope: .personal, members: tripMembers, splits: tripSplits)
    }

    private var teamSpentMinorUnits: Int {
        SplitSettlementService.totalMinorUnits(for: trip.expenses, scope: .team, members: tripMembers, splits: tripSplits)
    }

    private var totalSpentMinorUnits: Int {
        displayScope == .personal ? personalSpentMinorUnits : teamSpentMinorUnits
    }

    private var filteredSpentMinorUnits: Int {
        filteredExpenses.reduce(0) { $0 + shareSummary(for: $1).amountMinorUnits(for: displayScope) }
    }

    private var dailyAverageMinorUnits: Int {
        guard !trip.expenses.isEmpty else { return 0 }
        let uniqueDays = Set(trip.expenses.map { Calendar.current.startOfDay(for: $0.paidAt) }).count
        return totalSpentMinorUnits / max(uniqueDays, 1)
    }

    private func formattedTripMoney(_ minorUnits: Int) -> String {
        AppTheme.Currency.formatted(minorUnits: minorUnits, currencyCode: trip.currencyCode)
    }

    private var trimmedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func matchesSearchText(_ expense: Expense) -> Bool {
        guard !trimmedSearchText.isEmpty else { return true }
        return [expense.title, expense.notes].contains {
            $0.localizedCaseInsensitiveContains(trimmedSearchText)
        }
    }

    private func matchesSelectedCategory(_ expense: Expense) -> Bool {
        guard let category = selectedCategoryFilter.category else { return true }
        return expense.category == category
    }

    private func matchesSelectedDateRange(_ expense: Expense) -> Bool {
        selectedDateRangeFilter.contains(expense.paidAt, calendar: .current)
    }

    private func deleteExpense(_ expense: Expense) {
        let receiptFileName = expense.receiptImageFileName
        do {
            for split in tripSplits where split.expenseID == expense.id {
                modelContext.delete(split)
            }
            trip.expenses.removeAll { $0.id == expense.id }
            modelContext.delete(expense)
            trip.updatedAt = .now
            try modelContext.save()
        } catch {
            deleteErrorMessage = "消费记录没有删除成功，请稍后重试。"
            return
        }

        if let receiptFileName, !receiptFileName.isEmpty {
            try? ImageStorageService.deleteImage(fileName: receiptFileName)
        }
    }

    private func toggleExpenseSettled(_ splits: [ExpenseSplit], currentlySettled: Bool) {
        withAnimation(.easeInOut(duration: 0.2)) {
            SplitSettlementService.setExpenseSettled(!currentlySettled, splits: splits)
            try? modelContext.save()
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private var isShowingExportError: Binding<Bool> {
        Binding(get: { exportErrorMessage != nil }, set: { if !$0 { exportErrorMessage = nil } })
    }

    private var isShowingDeleteError: Binding<Bool> {
        Binding(get: { deleteErrorMessage != nil }, set: { if !$0 { deleteErrorMessage = nil } })
    }

    private var pendingTriageCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Apple Pay 待归账（\(pendingTriageExpenses.count) 笔）", systemImage: "sparkles.rectangle.stack.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(BrandColor.tiffanyBlue)
                Spacer()
                Text("点一下一句话分账")
                    .font(.caption2)
                    .foregroundStyle(AppTheme.Colors.secondaryText)
            }

            ForEach(pendingTriageExpenses.prefix(4)) { item in
                Button {
                    triagingExpense = item
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.sourceTag == "apple_pay" ? "applelogo" : "creditcard")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(BrandColor.tiffanyBlue)
                            .frame(width: 28, height: 28)
                            .background(AppTheme.Colors.mintTintSurface, in: Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(item.paidAt.formatted(.dateTime.month().day().hour().minute()))
                                .font(.caption2)
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                        }

                        Spacer()

                        Text(AppTheme.Currency.formatted(minorUnits: item.amountMinorUnits, currencyCode: item.currencyCode))
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .foregroundStyle(.primary)

                        Text("归账")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(BrandColor.tiffanyBlue, in: Capsule())
                    }
                    .padding(10)
                    .background(AppTheme.Colors.elevatedBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(BrandColor.tiffanyBlue.opacity(0.45), lineWidth: 1)
        }
    }

    private func simulateApplePayCapture() {
        let sample = Expense(
            title: "Woolworths Hobart",
            amountMinorUnits: 8640,
            currencyCode: trip.currencyCode,
            category: .food,
            paidAt: .now,
            notes: "Apple Pay 自动记录 · 模拟测试",
            sourceTag: "apple_pay",
            needsTriage: true
        )
        trip.expenses.append(sample)
        trip.updatedAt = .now
        try? modelContext.save()
        triagingExpense = sample
    }

    private func exportExpensesCSV() {
        do {
            let url = try ExportService.exportExpensesCSV(for: trip)
            exportShareItem = ExportShareItem(url: url)
        } catch {
            exportErrorMessage = "无法生成 CSV 文件，请稍后重试。"
        }
    }
}

private enum ExpenseFormLaunch: Identifiable {
    case manual
    case receiptOCR

    var id: String {
        switch self {
        case .manual: "manual"
        case .receiptOCR: "receiptOCR"
        }
    }
}

private struct DailyExpenseGroup: Identifiable {
    let date: Date
    let expenses: [Expense]
    let subtotalMinorUnits: Int

    var id: Date { date }

    var title: String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "今天" }
        if cal.isDateInYesterday(date) { return "昨天" }
        return date.formatted(.dateTime.month().day().weekday(.abbreviated))
    }
}

private struct ExpenseRowCard: View {
    let expense: Expense
    let splits: [ExpenseSplit]
    let memberNameByID: [UUID: String]
    let displayScope: ExpenseDisplayScope
    let shareSummary: ExpenseShareSummary

    private var hasReceipt: Bool {
        !(expense.receiptImageFileName ?? "").isEmpty
    }

    private var settlementState: ExpenseSettlementState {
        SplitSettlementService.settlementState(for: splits)
    }

    private var settlementBadgeColor: Color {
        switch settlementState {
        case .settled: return BrandColor.landscapeTeal
        case .partial: return BrandColor.goldenAmber
        case .unsettled: return BrandColor.portraitCoral
        case .none: return Color.secondary
        }
    }

    private var splitSummaryText: String? {
        if !splits.isEmpty, let first = splits.first {
            let payerName = memberNameByID[first.payerMemberID] ?? "成员"
            return "\(first.splitMode.displayName) · \(splits.count)人 · \(payerName)垫付"
        }
        if shareSummary.isShared {
            return "\(shareSummary.participantCount)人团队 AA"
        }
        return nil
    }

    private var primaryMinorUnits: Int {
        shareSummary.amountMinorUnits(for: displayScope)
    }

    private var secondaryAmountHint: String? {
        if shareSummary.isShared {
            if displayScope == .personal {
                let teamText = AppTheme.Currency.formatted(minorUnits: shareSummary.teamMinorUnits, currencyCode: expense.currencyCode)
                return "总价 \(teamText) · \(shareSummary.participantCount)人"
            } else {
                let myText = AppTheme.Currency.formatted(minorUnits: shareSummary.personalMinorUnits, currencyCode: expense.currencyCode)
                return "我摊 \(myText) · \(shareSummary.participantCount)人"
            }
        }
        return displayScope == .team ? "个人花费" : nil
    }

    var body: some View {
        CardContainer(padding: AppTheme.Layout.compactCardPadding) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(expense.category.tintColor.opacity(0.14))
                        .frame(width: 42, height: 42)
                    Image(systemName: expense.category.iconName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(expense.category.tintColor)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(expense.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if let badgeText = settlementState.badgeText {
                            Text(badgeText)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(settlementBadgeColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(settlementBadgeColor.opacity(0.15), in: Capsule())
                        }

                        if hasReceipt {
                            Image(systemName: "doc.viewfinder")
                                .font(.caption2)
                                .foregroundStyle(BrandColor.primaryBlue)
                        }
                    }

                    HStack(spacing: 6) {
                        Text(expense.category.displayName)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(expense.category.tintColor)

                        if let splitSummaryText {
                            Text("· \(splitSummaryText)")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        } else if !expense.notes.isEmpty {
                            Text("· \(expense.notes)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 6)

                VStack(alignment: .trailing, spacing: 3) {
                    Text(AppTheme.Currency.formatted(minorUnits: primaryMinorUnits, currencyCode: expense.currencyCode))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(displayScope == .personal && shareSummary.isShared ? BrandColor.tiffanyBlue : .primary)
                        .lineLimit(1)

                    if let secondaryAmountHint {
                        Text(secondaryAmountHint)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text(expense.paidAt.formatted(.dateTime.hour().minute()))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }
}

private extension ExpenseCategory {
    var tintColor: Color {
        switch self {
        case .food:
            BrandColor.portraitCoral
        case .fuel:
            BrandColor.goldenAmber
        case .transport:
            BrandColor.primaryBlue
        case .accommodation:
            BrandColor.twilightIndigo
        case .ticket:
            BrandColor.landscapeTeal
        case .shopping:
            Color.pink
        case .other:
            Color.secondary
        }
    }
}

private enum ExpenseCategoryFilter: String, CaseIterable, Identifiable {
    case all
    case food
    case transport
    case fuel
    case accommodation
    case ticket
    case shopping
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: "全部"
        case .transport: ExpenseCategory.transport.displayName
        case .fuel: ExpenseCategory.fuel.displayName
        case .accommodation: ExpenseCategory.accommodation.displayName
        case .food: ExpenseCategory.food.displayName
        case .ticket: ExpenseCategory.ticket.displayName
        case .shopping: ExpenseCategory.shopping.displayName
        case .other: ExpenseCategory.other.displayName
        }
    }

    var category: ExpenseCategory? {
        switch self {
        case .all: nil
        case .transport: .transport
        case .fuel: .fuel
        case .accommodation: .accommodation
        case .food: .food
        case .ticket: .ticket
        case .shopping: .shopping
        case .other: .other
        }
    }
}

private enum ExpenseDateRangeFilter: String, CaseIterable, Identifiable {
    case all
    case today
    case thisWeek
    case thisMonth

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: "全部"
        case .today: "今天"
        case .thisWeek: "本周"
        case .thisMonth: "本月"
        }
    }

    func contains(_ date: Date, calendar: Calendar) -> Bool {
        switch self {
        case .all: true
        case .today: calendar.isDateInToday(date)
        case .thisWeek: contains(date, in: .weekOfYear, calendar: calendar)
        case .thisMonth: contains(date, in: .month, calendar: calendar)
        }
    }

    private func contains(_ date: Date, in component: Calendar.Component, calendar: Calendar) -> Bool {
        guard let interval = calendar.dateInterval(of: component, for: .now) else { return true }
        return interval.contains(date)
    }
}

private struct ExportShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

#Preview {
    NavigationStack {
        ExpensesListView(trip: TripModulePreviewData.trip)
    }
    .modelContainer(TripModulePreviewData.container)
}
