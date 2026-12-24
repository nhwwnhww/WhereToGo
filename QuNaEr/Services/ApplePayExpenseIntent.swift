import AppIntents
import Foundation
import SwiftData

/// Phase 6：Apple Pay 快捷指令自动记账 Intent（100% 本地运行，仅在行程日期内自动捕获）
struct LogApplePayExpenseIntent: AppIntent {
    static var title: LocalizedStringResource = "记录 Apple Pay 旅行消费"
    static var description = IntentDescription(
        "配合 iOS 快捷指令「交易」自动化使用：仅当处于进行中的旅行日期内时，自动将刷卡消费记录到对应旅程的「待归账」收件箱，不污染日常消费。"
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "消费金额")
    var amount: Double

    @Parameter(title: "商户名称")
    var merchant: String

    @Parameter(title: "卡片名称（可选）")
    var cardName: String?

    @Parameter(title: "币种代码（可选，如 AUD）")
    var currencyCode: String?

    @Parameter(title: "一句话归账说明（可选，如：4人份晚饭）")
    var allocationNote: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard amount > 0 else {
            return .result(dialog: "金额无效，未记录消费。")
        }

        let container = try AppModelContainerFactory.makePersistentContainer()
        let context = container.mainContext
        let trips = (try? context.fetch(FetchDescriptor<Trip>(sortBy: [SortDescriptor(\.startDate, order: .forward)]))) ?? []

        let now = Date()
        let calendar = Calendar.current
        guard let activeTrip = trips.first(where: { trip in
            let start = calendar.startOfDay(for: trip.startDate)
            let endDayStart = calendar.startOfDay(for: trip.endDate)
            let end = calendar.date(byAdding: DateComponents(day: 1, second: -1), to: endDayStart) ?? trip.endDate
            return now >= start && now <= end
        }) else {
            return .result(dialog: "当前不在任何旅行日程内，已自动忽略这笔日常刷卡。")
        }

        let cleanMerchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = cleanMerchant.isEmpty ? "Apple Pay 消费" : cleanMerchant
        let resolvedCurrency = (currencyCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()).flatMap {
            $0.isEmpty ? nil : $0
        } ?? activeTrip.currencyCode
        let minorUnits = Int((amount * 100.0).rounded())
        let inferredCategory = ExpenseTriageAgentService.inferCategory(from: title) ?? .other

        var noteParts: [String] = ["Apple Pay 自动记录"]
        if let cardName = cardName?.trimmingCharacters(in: .whitespacesAndNewlines), !cardName.isEmpty {
            noteParts.append(cardName)
        }

        let expense = Expense(
            title: title,
            amountMinorUnits: minorUnits,
            currencyCode: resolvedCurrency,
            category: inferredCategory,
            paidAt: now,
            notes: noteParts.joined(separator: " · "),
            sourceTag: "apple_pay",
            needsTriage: true
        )
        activeTrip.expenses.append(expense)
        activeTrip.updatedAt = now
        try context.save()

        // 如果快捷指令里顺带传入了一句话归账说明，立即自动完成分账归类
        if let note = allocationNote?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
            let allMembers = (try? context.fetch(FetchDescriptor<TripMember>())) ?? []
            let allSplits = (try? context.fetch(FetchDescriptor<ExpenseSplit>())) ?? []
            let tripMembers = allMembers.filter { $0.tripID == activeTrip.id }
            let tripSplits = allSplits.filter { $0.tripID == activeTrip.id }
            let plan = ExpenseTriageAgentService.parseInstruction(note, expense: expense, members: tripMembers)
            try ExpenseTriageAgentService.applyPlan(
                plan,
                to: expense,
                in: activeTrip,
                existingMembers: tripMembers,
                existingSplits: tripSplits,
                modelContext: context
            )
            let formatted = AppTheme.Currency.formatted(minorUnits: minorUnits, currencyCode: resolvedCurrency)
            return .result(dialog: "已归账到「\(activeTrip.name)」：\(title) \(formatted)（\(plan.summaryText)）。")
        }

        let formatted = AppTheme.Currency.formatted(minorUnits: minorUnits, currencyCode: resolvedCurrency)
        return .result(dialog: "已记入「\(activeTrip.name)」待归账：\(title) \(formatted)。打开 App 可一句话区分个人或团队分账。")
    }
}

struct WhereToGoAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogApplePayExpenseIntent(),
            phrases: [
                "用 \(.applicationName) 记录 Apple Pay 消费",
                "在 \(.applicationName) 记一笔刷卡消费"
            ],
            shortTitle: "记录旅行刷卡",
            systemImageName: "creditcard.and.123"
        )
    }
}
