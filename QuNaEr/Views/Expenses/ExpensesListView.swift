import SwiftData
import SwiftUI
import UIKit

struct ExpensesListView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var isShowingExpenseForm = false
    @State private var exportShareItem: ExportShareItem?
    @State private var exportErrorMessage: String?
    @State private var deleteErrorMessage: String?
    @State private var searchText = ""
    @State private var selectedCategoryFilter: ExpenseCategoryFilter = .all
    @State private var selectedDateRangeFilter: ExpenseDateRangeFilter = .all

    let trip: Trip

    var body: some View {
        Group {
            if sortedExpenses.isEmpty {
                emptyContent
            } else {
                filteredExpensesContent
            }
        }
        .navigationTitle("消费")
        .searchable(text: $searchText, prompt: "搜索消费")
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
                    ExpenseChartsView(trip: trip)
                } label: {
                    Image(systemName: "chart.bar.xaxis")
                        .accessibilityTapTarget()
                }
                .accessibilityLabel("查看消费统计")

                Button {
                    isShowingExpenseForm = true
                } label: {
                    Image(systemName: "plus")
                        .accessibilityTapTarget()
                }
                .accessibilityLabel("添加消费记录")
            }
        }
        .sheet(isPresented: $isShowingExpenseForm) {
            NavigationStack {
                ExpenseFormView(mode: .create(trip))
            }
        }
        .sheet(item: $exportShareItem) { item in
            ActivityShareSheet(activityItems: [item.url])
                .ignoresSafeArea()
        }
        .alert("导出失败", isPresented: isShowingExportError) {
            Button("确定") {
                exportErrorMessage = nil
            }
        } message: {
            Text(exportErrorMessage ?? "请稍后重试。")
        }
        .alert("删除失败", isPresented: isShowingDeleteError) {
            Button("确定") {
                deleteErrorMessage = nil
            }
        } message: {
            Text(deleteErrorMessage ?? "请稍后重试。")
        }
        .background(AppTheme.Colors.screenBackground)
    }

    private var emptyContent: some View {
        ScrollView {
            VStack(spacing: AppTheme.Spacing.large) {
                summaryGrid

                EmptyStateView(
                    title: "还没有消费记录",
                    message: "记录交通、住宿、餐饮、门票和购物支出。",
                    systemImage: "creditcard",
                    actionTitle: "添加消费",
                    actionAccessibilityLabel: "添加消费记录"
                ) {
                    isShowingExpenseForm = true
                }
            }
            .padding(AppTheme.Spacing.medium)
        }
    }

    private var filteredExpensesContent: some View {
        VStack(spacing: 0) {
            filtersBar

            if filteredExpenses.isEmpty {
                ScrollView {
                    VStack(spacing: AppTheme.Spacing.large) {
                        summaryGrid

                        EmptyStateView(
                            title: "没有匹配消费",
                            message: "试试调整关键词、分类或日期范围。",
                            systemImage: "magnifyingglass"
                        )
                    }
                    .padding(AppTheme.Spacing.medium)
                }
            } else {
                expensesList
            }
        }
    }

    private var filtersBar: some View {
        HStack(spacing: AppTheme.Spacing.medium) {
            Label("筛选", systemImage: "line.3.horizontal.decrease.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            Spacer(minLength: AppTheme.Spacing.small)

            Picker("消费分类", selection: $selectedCategoryFilter) {
                ForEach(ExpenseCategoryFilter.allCases) { filter in
                    Text(filter.displayName).tag(filter)
                }
            }
            .pickerStyle(.menu)
            .accessibilityLabel("消费分类筛选")

            Picker("日期范围", selection: $selectedDateRangeFilter) {
                ForEach(ExpenseDateRangeFilter.allCases) { filter in
                    Text(filter.displayName).tag(filter)
                }
            }
            .pickerStyle(.menu)
            .accessibilityLabel("消费日期范围筛选")
        }
        .padding(.horizontal, AppTheme.Spacing.medium)
        .padding(.vertical, AppTheme.Spacing.small)
        .background(AppTheme.Colors.screenBackground)
    }

    private var expensesList: some View {
        List {
            summaryGrid
                .listRowInsets(
                    EdgeInsets(
                        top: AppTheme.Spacing.medium,
                        leading: AppTheme.Spacing.medium,
                        bottom: AppTheme.Spacing.medium,
                        trailing: AppTheme.Spacing.medium
                    )
                )
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

            Section {
                ForEach(filteredExpenses) { expense in
                    NavigationLink {
                        ExpenseDetailView(expense: expense)
                    } label: {
                        ExpenseCardView(expense: expense)
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(
                        EdgeInsets(
                            top: AppTheme.Spacing.xSmall,
                            leading: AppTheme.Spacing.medium,
                            bottom: AppTheme.Spacing.xSmall,
                            trailing: AppTheme.Spacing.medium
                        )
                    )
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
                .onDelete(perform: deleteExpenses)
            } header: {
                SectionHeaderView(
                    title: "消费记录",
                    subtitle: "\(filteredExpenses.count) 笔支出"
                )
                .textCase(nil)
                .padding(.horizontal, AppTheme.Spacing.medium)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(AppTheme.Colors.screenBackground)
    }

    private var summaryGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: AppTheme.Spacing.medium),
                GridItem(.flexible(), spacing: AppTheme.Spacing.medium)
            ],
            spacing: AppTheme.Spacing.medium
        ) {
            StatCard(
                title: "总预算",
                value: formattedTripMoney(trip.budgetMinorUnits),
                systemImage: "creditcard",
                accessibilityLabel: "总预算，\(formattedTripMoney(trip.budgetMinorUnits))"
            )

            StatCard(
                title: "筛选支出",
                value: formattedTripMoney(filteredSpentMinorUnits),
                systemImage: "chart.line.uptrend.xyaxis",
                accessibilityLabel: "筛选结果总金额，\(formattedTripMoney(filteredSpentMinorUnits))"
            )

            StatCard(
                title: "剩余预算",
                value: formattedTripMoney(filteredRemainingBudgetMinorUnits),
                systemImage: "banknote",
                accessibilityLabel: "筛选后剩余预算，\(formattedTripMoney(filteredRemainingBudgetMinorUnits))"
            )

            StatCard(
                title: "结果数量",
                value: "\(filteredExpenses.count)",
                subtitle: "筛选后的消费记录",
                systemImage: "number",
                accessibilityLabel: "筛选结果数量，\(filteredExpenses.count) 笔消费记录"
            )
        }
    }

    private var filteredExpenses: [Expense] {
        sortedExpenses.filter { expense in
            matchesSearchText(expense)
                && matchesSelectedCategory(expense)
                && matchesSelectedDateRange(expense)
        }
    }

    private var sortedExpenses: [Expense] {
        trip.expenses.sorted { lhs, rhs in
            lhs.paidAt > rhs.paidAt
        }
    }

    private var filteredSpentMinorUnits: Int {
        filteredExpenses.reduce(0) { total, expense in
            total + expense.amountMinorUnits
        }
    }

    private var filteredRemainingBudgetMinorUnits: Int {
        trip.budgetMinorUnits - filteredSpentMinorUnits
    }

    private func formattedTripMoney(_ minorUnits: Int) -> String {
        AppTheme.Currency.formatted(
            minorUnits: minorUnits,
            currencyCode: trip.currencyCode
        )
    }

    private var trimmedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func matchesSearchText(_ expense: Expense) -> Bool {
        guard !trimmedSearchText.isEmpty else {
            return true
        }

        return [
            expense.title,
            expense.notes
        ].contains { value in
            value.localizedCaseInsensitiveContains(trimmedSearchText)
        }
    }

    private func matchesSelectedCategory(_ expense: Expense) -> Bool {
        guard let category = selectedCategoryFilter.category else {
            return true
        }

        return expense.category == category
    }

    private func matchesSelectedDateRange(_ expense: Expense) -> Bool {
        selectedDateRangeFilter.contains(expense.paidAt, calendar: .current)
    }

    private func deleteExpenses(at offsets: IndexSet) {
        let expensesToDelete = offsets.map { filteredExpenses[$0] }
        let receiptFileNames = expensesToDelete.compactMap { $0.receiptImageFileName }

        do {
            for expense in expensesToDelete {
                trip.expenses.removeAll { $0.id == expense.id }
                modelContext.delete(expense)
            }

            trip.updatedAt = .now
            try modelContext.save()
        } catch {
            deleteErrorMessage = "消费记录没有删除成功，请稍后重试。"
            return
        }

        do {
            try ImageStorageService.deleteImages(fileNames: receiptFileNames)
        } catch {
            deleteErrorMessage = "消费记录已删除，但部分本地收据图片未能清理。"
        }
    }

    private var isShowingExportError: Binding<Bool> {
        Binding(
            get: { exportErrorMessage != nil },
            set: { newValue in
                if !newValue {
                    exportErrorMessage = nil
                }
            }
        )
    }

    private var isShowingDeleteError: Binding<Bool> {
        Binding(
            get: { deleteErrorMessage != nil },
            set: { newValue in
                if !newValue {
                    deleteErrorMessage = nil
                }
            }
        )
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

private enum ExpenseCategoryFilter: String, CaseIterable, Identifiable {
    case all
    case transport
    case fuel
    case accommodation
    case food
    case ticket
    case shopping
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all:
            "全部"
        case .transport:
            ExpenseCategory.transport.displayName
        case .fuel:
            ExpenseCategory.fuel.displayName
        case .accommodation:
            ExpenseCategory.accommodation.displayName
        case .food:
            ExpenseCategory.food.displayName
        case .ticket:
            ExpenseCategory.ticket.displayName
        case .shopping:
            ExpenseCategory.shopping.displayName
        case .other:
            ExpenseCategory.other.displayName
        }
    }

    var category: ExpenseCategory? {
        switch self {
        case .all:
            nil
        case .transport:
            .transport
        case .fuel:
            .fuel
        case .accommodation:
            .accommodation
        case .food:
            .food
        case .ticket:
            .ticket
        case .shopping:
            .shopping
        case .other:
            .other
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
        case .all:
            "全部"
        case .today:
            "今天"
        case .thisWeek:
            "本周"
        case .thisMonth:
            "本月"
        }
    }

    func contains(_ date: Date, calendar: Calendar) -> Bool {
        switch self {
        case .all:
            true
        case .today:
            calendar.isDateInToday(date)
        case .thisWeek:
            contains(date, in: .weekOfYear, calendar: calendar)
        case .thisMonth:
            contains(date, in: .month, calendar: calendar)
        }
    }

    private func contains(_ date: Date, in component: Calendar.Component, calendar: Calendar) -> Bool {
        guard let interval = calendar.dateInterval(of: component, for: .now) else {
            return true
        }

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
        UIActivityViewController(
            activityItems: activityItems,
            applicationActivities: nil
        )
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private struct ExpenseCardView: View {
    let expense: Expense

    var body: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AppTheme.Spacing.small) {
                    VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                        Text(expense.title)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(2)

                        Text(expense.category.displayName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                    }

                    Spacer(minLength: AppTheme.Spacing.small)

                    ReceiptBadge(hasReceipt: hasReceipt)
                }

                HStack(alignment: .firstTextBaseline, spacing: AppTheme.Spacing.medium) {
                    Text(formattedAmount)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Spacer(minLength: AppTheme.Spacing.small)

                    Label(dateText, systemImage: "calendar")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var formattedAmount: String {
        AppTheme.Currency.formatted(
            minorUnits: expense.amountMinorUnits,
            currencyCode: expense.currencyCode
        )
    }

    private var dateText: String {
        AppTheme.DateFormats.string(expense.paidAt, format: AppTheme.DateFormats.shortDate)
    }

    private var hasReceipt: Bool {
        guard let receiptImageFileName = expense.receiptImageFileName else {
            return false
        }

        return !receiptImageFileName.isEmpty
    }

    private var accessibilityLabel: String {
        "\(expense.title), \(formattedAmount), \(expense.category.displayName), \(dateText), \(hasReceipt ? "有收据图片" : "无收据图片")"
    }
}

private struct ReceiptBadge: View {
    let hasReceipt: Bool

    var body: some View {
        Label(hasReceipt ? "有收据" : "无收据", systemImage: hasReceipt ? "doc.viewfinder" : "doc")
            .font(.caption.weight(.semibold))
            .foregroundStyle(hasReceipt ? Color.accentColor : AppTheme.Colors.secondaryText)
            .padding(.horizontal, AppTheme.Spacing.small)
            .padding(.vertical, AppTheme.Spacing.xSmall)
            .background(
                AppTheme.Colors.elevatedBackground,
                in: Capsule()
            )
    }
}

#Preview {
    NavigationStack {
        ExpensesListView(trip: TripModulePreviewData.trip)
    }
    .modelContainer(TripModulePreviewData.container)
}
