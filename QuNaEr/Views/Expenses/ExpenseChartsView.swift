import Charts
import SwiftData
import SwiftUI

struct ExpenseChartsView: View {
    let trip: Trip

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
                summaryGrid

                if hasMultipleCurrencies {
                    currencyWarningCard
                }

                categoryChartCard
                dailyChartCard
            }
            .padding(AppTheme.Spacing.medium)
        }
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
                value: formattedTripAmount(budgetAmount),
                systemImage: "creditcard",
                accessibilityLabel: "总预算，\(formattedTripAmount(budgetAmount))"
            )

            StatCard(
                title: "总支出",
                value: formattedTripAmount(totalSpentAmount),
                systemImage: "chart.line.uptrend.xyaxis",
                accessibilityLabel: "总支出，\(formattedTripAmount(totalSpentAmount))"
            )

            StatCard(
                title: "剩余预算",
                value: formattedTripAmount(remainingBudgetAmount),
                systemImage: "banknote",
                accessibilityLabel: "剩余预算，\(formattedTripAmount(remainingBudgetAmount))"
            )

            StatCard(
                title: "预算使用",
                value: budgetUsageText,
                subtitle: "占总预算",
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
                    subtitle: "按消费类别汇总"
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
                    subtitle: "按支付日期汇总"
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
        ExpenseCategory.allCases.compactMap { category in
            let totalAmount = trip.expenses
                .filter { $0.category == category }
                .reduce(Decimal(0)) { total, expense in
                    total + amount(for: expense)
                }

            guard amountValue(totalAmount) > 0 else { return nil }

            return CategoryExpenseTotal(
                category: category,
                amount: totalAmount,
                formattedAmount: formattedTripAmount(totalAmount)
            )
        }
        .sorted { lhs, rhs in
            lhs.amountValue > rhs.amountValue
        }
    }

    private var dailyTotals: [DailyExpenseTotal] {
        var totals: [Date: Decimal] = [:]
        let calendar = Calendar.current

        for expense in trip.expenses {
            let day = calendar.startOfDay(for: expense.paidAt)
            totals[day, default: Decimal(0)] += amount(for: expense)
        }

        return totals
            .map { date, amount in
                DailyExpenseTotal(
                    date: date,
                    amount: amount,
                    formattedAmount: formattedTripAmount(amount)
                )
            }
            .sorted { lhs, rhs in
                lhs.date < rhs.date
            }
    }

    private var categoryChartHeight: CGFloat {
        max(220, CGFloat(categoryTotals.count) * 44)
    }

    private var budgetAmount: Decimal {
        AppTheme.Currency.decimal(
            fromMinorUnits: trip.budgetMinorUnits,
            currencyCode: trip.currencyCode
        )
    }

    private var totalSpentAmount: Decimal {
        trip.expenses.reduce(Decimal(0)) { total, expense in
            total + amount(for: expense)
        }
    }

    private var remainingBudgetAmount: Decimal {
        budgetAmount - totalSpentAmount
    }

    private var budgetUsageText: String {
        let budgetValue = amountValue(budgetAmount)
        guard budgetValue > 0 else {
            return "无预算"
        }

        let percentage = amountValue(totalSpentAmount) / budgetValue
        return percentage.formatted(.percent.precision(.fractionLength(0...1)))
    }

    private var hasMultipleCurrencies: Bool {
        Set(trip.expenses.map { $0.currencyCode.uppercased() }).count > 1
    }

    private func amount(for expense: Expense) -> Decimal {
        AppTheme.Currency.decimal(
            fromMinorUnits: expense.amountMinorUnits,
            currencyCode: expense.currencyCode
        )
    }

    private func amountValue(_ amount: Decimal) -> Double {
        NSDecimalNumber(decimal: amount).doubleValue
    }

    private func formattedTripAmount(_ amount: Decimal) -> String {
        let minorUnits = AppTheme.Currency.minorUnits(
            from: amount,
            currencyCode: trip.currencyCode
        )

        return AppTheme.Currency.formatted(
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
