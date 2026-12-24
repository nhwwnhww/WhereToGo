import SwiftData
import SwiftUI
import UIKit

struct ExpensesListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var allMembers: [TripMember]
    @Query private var allSplits: [ExpenseSplit]

    @State private var activeFormSheet: ExpenseFormLaunch?
    @State private var editingExpense: Expense?
    @State private var exportShareItem: ExportShareItem?
    @State private var exportErrorMessage: String?
    @State private var deleteErrorMessage: String?
    @State private var searchText = ""
    @State private var selectedCategoryFilter: ExpenseCategoryFilter = .all
    @State private var selectedDateRangeFilter: ExpenseDateRangeFilter = .all

    let trip: Trip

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
                    exportExpensesCSV()
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .accessibilityTapTarget()
                }
                .accessibilityLabel("导出消费 CSV")

                NavigationLink {
                    TripSettlementView(trip: trip)
                } label: {
                    Image(systemName: "person.2.fill")
                        .accessibilityTapTarget()
                }
                .accessibilityLabel("分账与结账")

                NavigationLink {
                    ExpenseChartsView(trip: trip)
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
        let totalSpent = totalSpentMinorUnits
        let budget = trip.budgetMinorUnits
        let ratio = budget > 0 ? min(Double(totalSpent) / Double(budget), 1.0) : 0
        let isOverBudget = budget > 0 && totalSpent > budget
        let dailyAvg = dailyAverageMinorUnits

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(selectedCategoryFilter == .all && selectedDateRangeFilter == .all ? "行程总支出" : "当前筛选支出")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.82))

                    Text(formattedTripMoney(filteredSpentMinorUnits))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text("日均开销")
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
                        let remaining = budget - totalSpent
                        Text(isOverBudget ? "已超支 \(formattedTripMoney(abs(remaining)))" : "剩余预算 \(formattedTripMoney(remaining))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.92))
                        Spacer()
                        Text("预算 \(formattedTripMoney(budget)) · \(Int((Double(totalSpent) / Double(budget) * 100).rounded()))%")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.white.opacity(0.82))
                    }
                }
            }

            HStack(spacing: 10) {
                NavigationLink {
                    TripSettlementView(trip: trip)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "person.2.fill")
                        Text(pendingTransferCount > 0 ? "待结账 · \(pendingTransferCount) 笔" : "分账结账（\(max(tripMembers.count, 1))人）")
                            .lineLimit(1)
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                NavigationLink {
                    ExpenseChartsView(trip: trip)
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
                                    memberNameByID: memberNameByID
                                )
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    editingExpense = expense
                                } label: {
                                    Label("编辑", systemImage: "pencil")
                                }
                                .tint(BrandColor.primaryBlue)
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
                            Text("小计 \(formattedTripMoney(dayGroup.subtotalMinorUnits))")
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

    private var groupedByDay: [DailyExpenseGroup] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filteredExpenses) { expense in
            calendar.startOfDay(for: expense.paidAt)
        }
        return grouped.map { day, items in
            let sorted = items.sorted { $0.paidAt > $1.paidAt }
            let subtotal = sorted.reduce(0) { $0 + $1.amountMinorUnits }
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

    private var totalSpentMinorUnits: Int {
        trip.expenses.reduce(0) { $0 + $1.amountMinorUnits }
    }

    private var filteredSpentMinorUnits: Int {
        filteredExpenses.reduce(0) { $0 + $1.amountMinorUnits }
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

    private var isShowingExportError: Binding<Bool> {
        Binding(get: { exportErrorMessage != nil }, set: { if !$0 { exportErrorMessage = nil } })
    }

    private var isShowingDeleteError: Binding<Bool> {
        Binding(get: { deleteErrorMessage != nil }, set: { if !$0 { deleteErrorMessage = nil } })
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

    private var hasReceipt: Bool {
        !(expense.receiptImageFileName ?? "").isEmpty
    }

    private var splitSummaryText: String? {
        guard !splits.isEmpty, let first = splits.first else { return nil }
        let payerName = memberNameByID[first.payerMemberID] ?? "成员"
        return "\(first.splitMode.displayName) · \(splits.count)人 · \(payerName)垫付"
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
                    Text(AppTheme.Currency.formatted(minorUnits: expense.amountMinorUnits, currencyCode: expense.currencyCode))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(expense.paidAt.formatted(.dateTime.hour().minute()))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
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
