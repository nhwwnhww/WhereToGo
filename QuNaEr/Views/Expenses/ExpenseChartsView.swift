import Charts
import SwiftData
import SwiftUI

struct ExpenseChartsView: View {
    @Query private var allMembers: [TripMember]
    @Query private var allSplits: [ExpenseSplit]
    @AppStorage(ExpenseDisplayScope.storageKey) private var displayScopeRaw: String = ExpenseDisplayScope.personal.rawValue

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

    private var groupSize: Int {
        SplitSettlementService.effectiveGroupSize(
            expenses: trip.expenses,
            members: tripMembers,
            splits: tripSplits
        )
    }

    var body: some View {
        Group {
            if trip.expenses.isEmpty {
                EmptyStateView(
                    title: "还没有消费记录",
                    message: "添加消费后，这里会显示类别和每日支出统计。",
                    systemImage: "chart.bar.xaxis"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(AppTheme.Spacing.medium)
            } else {
                chartsContent
            }
        }
        .navigationTitle("消费统计")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppTheme.Colors.screenBackground)
    }

    private var chartsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
                scopeSwitcherHeader
                summaryGrid

                if hasMultipleCurrencies {
                    currencyWarningCard
                }

                categoryChartCard
                dailyChartCard
            }
            .padding(AppTheme.Spacing.medium)
            .padding(.bottom, 24)
        }
    }

    private var scopeSwitcherHeader: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(ExpenseDisplayScope.allCases) { scope in
                    let isSelected = displayScope == scope
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            displayScopeRaw = scope.rawValue
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: scope.systemImage)
                                .font(.caption2.weight(.bold))
                            Text(scope == .team && groupSize > 1 ? "团队总计·\(groupSize)人" : scope.shortLabel)
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(isSelected ? .white : AppTheme.Colors.secondaryText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            isSelected ? BrandColor.tiffanyBlue : Color.clear,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(AppTheme.Colors.cardBackground, in: Capsule())
            .overlay {
                Capsule().stroke(AppTheme.Colors.border, lineWidth: 0.75)
            }

            Spacer(minLength: 4)

            if displayScope == .team && groupSize > 1 {
                Text("人均 \(formattedMinorUnits(teamAveragePerPersonMinorUnits))")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(AppTheme.Colors.secondaryText)
            }
        }
    }

    private var summaryGrid: some View {
        let isPersonal = displayScope == .personal
        let budgetTitle = isPersonal ? "个人总预算" : (groupSize > 1 ? "团队总预算" : "总预算")
        let budgetSubtitle: String? = {
            guard trip.budgetMinorUnits > 0 else { return "未设定预算" }
            if !isPersonal && groupSize > 1 {
                return "按人均 \(formattedMinorUnits(trip.budgetMinorUnits)) × \(groupSize)人"
            }
            return nil
        }()
        let spentTitle = isPersonal ? "个人总支出" : "团队总支出"
        let remainingTitle = remainingBudgetMinorUnits >= 0
            ? (isPersonal ? "个人剩余预算" : "团队剩余预算")
            : (isPersonal ? "个人已超支" : "团队已超支")
        let remainingValueText = trip.budgetMinorUnits > 0
            ? formattedMinorUnits(abs(remainingBudgetMinorUnits))
            : "—"

        return LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: AppTheme.Spacing.medium),
                GridItem(.flexible(), spacing: AppTheme.Spacing.medium)
            ],
            spacing: AppTheme.Spacing.medium
        ) {
            StatCard(
                title: budgetTitle,
                value: trip.budgetMinorUnits > 0 ? formattedMinorUnits(effectiveBudgetMinorUnits) : "未设定",
                subtitle: budgetSubtitle,
                systemImage: "creditcard",
                accessibilityLabel: "\(budgetTitle)，\(formattedMinorUnits(effectiveBudgetMinorUnits))"
            )

            StatCard(
                title: spentTitle,
                value: formattedMinorUnits(scopedTotalSpentMinorUnits),
                subtitle: isPersonal && groupSize > 1 ? "团队共 \(formattedMinorUnits(teamTotalSpentMinorUnits))" : nil,
                systemImage: "chart.line.uptrend.xyaxis",
                accessibilityLabel: "\(spentTitle)，\(formattedMinorUnits(scopedTotalSpentMinorUnits))"
            )

            StatCard(
                title: remainingTitle,
                value: remainingValueText,
                systemImage: "banknote",
                accessibilityLabel: "\(remainingTitle)，\(remainingValueText)"
            )

            StatCard(
                title: "预算使用",
                value: budgetUsageText,
                subtitle: isPersonal ? "占个人总预算" : "占团队总预算",
                systemImage: "chart.pie",
                accessibilityLabel: "预算使用比例，\(budgetUsageText)"
            )
        }
    }

    private var currencyWarningCard: some View {
        CardContainer {
            Label(
                "多币种换算将在后续版本支持，当前按原金额汇总。",
                systemImage: "exclamationmark.triangle"
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private var categoryChartCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                SectionHeaderView(
                    title: "按类别支出",
                    subtitle: displayScope == .personal ? "按个人分摊金额汇总" : "按团队总花费汇总"
                )

                Chart(categoryTotals) { item in
                    BarMark(
                        x: .value("支出", item.amountValue),
                        y: .value("类别", item.category.displayName)
                    )
                    .foregroundStyle(by: .value("类别", item.category.displayName))
                    .accessibilityLabel(item.category.displayName)
                    .accessibilityValue(item.formattedAmount)
                }
                .chartLegend(.hidden)
                .chartXAxis {
                    AxisMarks(position: .bottom)
                }
                .frame(height: categoryChartHeight)
                .accessibilityLabel("按类别支出图表")

                VStack(spacing: AppTheme.Spacing.xSmall) {
                    ForEach(categoryTotals) { item in
                        ChartTotalRow(
                            title: item.category.displayName,
                            value: item.formattedAmount
                        )
                    }
                }
            }
        }
    }

    private var dailyChartCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                SectionHeaderView(
                    title: "每日支出",
                    subtitle: displayScope == .personal ? "按支付日期汇总（个人分摊）" : "按支付日期汇总（团队总计）"
                )

                Chart(dailyTotals) { item in
                    BarMark(
                        x: .value("日期", item.date, unit: .day),
                        y: .value("支出", item.amountValue)
                    )
                    .accessibilityLabel(item.dateText)
                    .accessibilityValue(item.formattedAmount)
                }
                .chartYAxis {
                    AxisMarks(position: .leading)
                }
                .frame(height: 240)
                .accessibilityLabel("每日支出图表")

                VStack(spacing: AppTheme.Spacing.xSmall) {
                    ForEach(dailyTotals) { item in
                        ChartTotalRow(
                            title: item.dateText,
                            value: item.formattedAmount
                        )
                    }
                }
            }
        }
    }

    private var categoryTotals: [CategoryExpenseTotal] {
        let members = tripMembers
        let splits = tripSplits
        let scope = displayScope

        return ExpenseCategory.allCases.compactMap { category in
            let totalMinor = trip.expenses
                .filter { $0.category == category }
                .reduce(0) { total, expense in
                    total + SplitSettlementService
                        .resolveShare(for: expense, members: members, splits: splits)
                        .amountMinorUnits(for: scope)
                }

            guard totalMinor > 0 else { return nil }
            let amount = AppTheme.Currency.decimal(fromMinorUnits: totalMinor, currencyCode: trip.currencyCode)

            return CategoryExpenseTotal(
                category: category,
                amount: amount,
                formattedAmount: formattedMinorUnits(totalMinor)
            )
        }
        .sorted { lhs, rhs in
            lhs.amountValue > rhs.amountValue
        }
    }

    private var dailyTotals: [DailyExpenseTotal] {
        var totals: [Date: Int] = [:]
        let calendar = Calendar.current
        let members = tripMembers
        let splits = tripSplits
        let scope = displayScope

        for expense in trip.expenses {
            let day = calendar.startOfDay(for: expense.paidAt)
            let minor = SplitSettlementService
                .resolveShare(for: expense, members: members, splits: splits)
                .amountMinorUnits(for: scope)
            totals[day, default: 0] += minor
        }

        return totals
            .map { date, totalMinor in
                let amount = AppTheme.Currency.decimal(fromMinorUnits: totalMinor, currencyCode: trip.currencyCode)
                return DailyExpenseTotal(
                    date: date,
                    amount: amount,
                    formattedAmount: formattedMinorUnits(totalMinor)
                )
            }
            .sorted { lhs, rhs in
                lhs.date < rhs.date
            }
    }

    private var categoryChartHeight: CGFloat {
        max(220, CGFloat(categoryTotals.count) * 44)
    }

    /// 个人视角使用个人预算；团队视角按「人均预算 × 团队人数」对应换算团队总预算，保证预算与支出同口径对比。
    private var effectiveBudgetMinorUnits: Int {
        guard trip.budgetMinorUnits > 0 else { return 0 }
        switch displayScope {
        case .personal:
            return trip.budgetMinorUnits
        case .team:
            return trip.budgetMinorUnits * max(groupSize, 1)
        }
    }

    private var scopedTotalSpentMinorUnits: Int {
        SplitSettlementService.totalMinorUnits(
            for: trip.expenses,
            scope: displayScope,
            members: tripMembers,
            splits: tripSplits
        )
    }

    private var teamTotalSpentMinorUnits: Int {
        SplitSettlementService.totalMinorUnits(
            for: trip.expenses,
            scope: .team,
            members: tripMembers,
            splits: tripSplits
        )
    }

    private var teamAveragePerPersonMinorUnits: Int {
        guard groupSize > 0 else { return teamTotalSpentMinorUnits }
        return Int((Double(teamTotalSpentMinorUnits) / Double(groupSize)).rounded())
    }

    private var remainingBudgetMinorUnits: Int {
        effectiveBudgetMinorUnits - scopedTotalSpentMinorUnits
    }

    private var budgetUsageText: String {
        guard effectiveBudgetMinorUnits > 0 else {
            return "无预算"
        }

        let percentage = Double(scopedTotalSpentMinorUnits) / Double(effectiveBudgetMinorUnits)
        return percentage.formatted(.percent.precision(.fractionLength(0...1)))
    }

    private var hasMultipleCurrencies: Bool {
        Set(trip.expenses.map { $0.currencyCode.uppercased() }).count > 1
    }

    private func formattedMinorUnits(_ minorUnits: Int) -> String {
        AppTheme.Currency.formatted(
            minorUnits: minorUnits,
            currencyCode: trip.currencyCode
        )
    }
}

private struct CategoryExpenseTotal: Identifiable {
    let category: ExpenseCategory
    let amount: Decimal
    let formattedAmount: String

    var id: String { category.rawValue }

    var amountValue: Double {
        NSDecimalNumber(decimal: amount).doubleValue
    }
}

private struct DailyExpenseTotal: Identifiable {
    let date: Date
    let amount: Decimal
    let formattedAmount: String

    var id: Date { date }

    var amountValue: Double {
        NSDecimalNumber(decimal: amount).doubleValue
    }

    var dateText: String {
        AppTheme.DateFormats.string(date, format: AppTheme.DateFormats.shortDate)
    }
}

private struct ChartTotalRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppTheme.Spacing.medium) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer(minLength: AppTheme.Spacing.small)

            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)，\(value)")
    }
}

#Preview {
    NavigationStack {
        ExpenseChartsView(trip: ExpenseChartsPreviewData.trip)
    }
    .modelContainer(ExpenseChartsPreviewData.container)
}

@MainActor
private enum ExpenseChartsPreviewData {
    static let container: ModelContainer = {
        try! SampleDataFactory.makeInMemoryContainer()
    }()

    static let trip: Trip = {
        let trips = try! container.mainContext.fetch(FetchDescriptor<Trip>())
        return trips[0]
    }()
}
