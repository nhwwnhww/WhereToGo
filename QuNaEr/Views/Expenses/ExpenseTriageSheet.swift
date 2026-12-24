import SwiftData
import SwiftUI

/// Phase 6：一句话智能归账弹窗（区分个人消费 / 团队 N 人分账 / 指定成员分账）
struct ExpenseTriageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @StateObject private var speechService = SpeechRecognizerService()

    let expense: Expense
    let trip: Trip
    let members: [TripMember]
    let existingSplits: [ExpenseSplit]

    @State private var instructionText: String = ""
    @State private var errorMessage: String?

    private var livePlan: ExpenseTriagePlan {
        ExpenseTriageAgentService.parseInstruction(instructionText, expense: expense, members: members)
    }

    private var quickPresets: [String] {
        let count = max(members.count, 4)
        return [
            "全员\(count)人AA",
            "个人消费，自己花的",
            "4人份一起吃的饭",
            "3人份门票",
            "拼车油费大家平摊"
        ]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    expenseSummaryCard
                    instructionInputCard
                    parsedPreviewCard
                    confirmButton
                }
                .padding(16)
            }
            .background(AppTheme.Colors.screenBackground)
            .navigationTitle("一句话智能归账")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("稍后") { dismiss() }
                }
            }
            .onChange(of: speechService.transcript) { _, newValue in
                if !newValue.isEmpty {
                    instructionText = newValue
                }
            }
            .onDisappear {
                speechService.stopRecording()
            }
            .alert("归账失败", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("确定") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "请稍后重试。")
            }
        }
    }

    private var expenseSummaryCard: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(AppTheme.Colors.mintTintSurface)
                    .frame(width: 44, height: 44)
                Image(systemName: expense.sourceTag == "apple_pay" ? "applelogo" : "creditcard.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(BrandColor.tiffanyBlue)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(expense.title)
                    .font(.headline)
                    .lineLimit(1)
                Text("\(expense.paidAt.formatted(.dateTime.month().day().hour().minute())) · \(expense.notes)")
                    .font(.caption)
                    .foregroundStyle(AppTheme.Colors.secondaryText)
                    .lineLimit(1)
            }

            Spacer()

            Text(AppTheme.Currency.formatted(minorUnits: expense.amountMinorUnits, currencyCode: expense.currencyCode))
                .font(.title3.monospacedDigit().weight(.bold))
                .foregroundStyle(BrandColor.tiffanyBlue)
        }
        .padding(14)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(BrandColor.tiffanyBlue.opacity(0.35), lineWidth: 0.9)
        }
    }

    private var instructionInputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("说说这笔钱是谁花的", systemImage: "sparkles")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(BrandColor.tiffanyBlue)
                Spacer()
                Button {
                    toggleVoiceInput()
                } label: {
                    Label(speechService.isRecording ? "停止说话" : "语音输入", systemImage: speechService.isRecording ? "stop.circle.fill" : "mic.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(speechService.isRecording ? BrandColor.portraitCoral : BrandColor.tiffanyBlue, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            TextField("例如：这是4人份晚饭 / 我和小明3人的船票 / 个人消费", text: $instructionText, axis: .vertical)
                .lineLimit(2...4)
                .font(.subheadline)
                .padding(12)
                .background(AppTheme.Colors.elevatedBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quickPresets, id: \.self) { preset in
                        Button {
                            instructionText = preset
                        } label: {
                            Text(preset)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(AppTheme.Colors.elevatedBackground, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !members.isEmpty {
                Text("当前旅伴：\(members.map(\.name).joined(separator: "、"))（点名即可精准分摊）")
                    .font(.caption2)
                    .foregroundStyle(AppTheme.Colors.secondaryText)
            }
        }
        .padding(14)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AppTheme.Colors.border, lineWidth: 0.75)
        }
    }

    private var parsedPreviewCard: some View {
        let plan = livePlan
        let isTeam: Bool = {
            if case .team = plan.allocation { return true }
            return false
        }()

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("实时归账预览", systemImage: "checkmark.seal.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(BrandColor.tiffanyBlue)
                Spacer()
                Text(isTeam ? "团队分账" : "个人消费")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(isTeam ? BrandColor.tiffanyBlue : AppTheme.Colors.secondaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(isTeam ? AppTheme.Colors.mintTintSurface : AppTheme.Colors.elevatedBackground, in: Capsule())
            }

            Text(plan.summaryText)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            if let cat = plan.suggestedCategory {
                Label("自动分类：\(cat.displayName)", systemImage: cat.iconName)
                    .font(.caption)
                    .foregroundStyle(AppTheme.Colors.secondaryText)
            }
        }
        .padding(14)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(BrandColor.tiffanyBlue.opacity(0.4), lineWidth: 1)
        }
    }

    private var confirmButton: some View {
        Button {
            applyAndDismiss()
        } label: {
            Label("确认归账并更新分账", systemImage: "checkmark.circle.fill")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(BrandColor.tiffanyBlue, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func toggleVoiceInput() {
        if speechService.isRecording {
            speechService.stopRecording()
        } else {
            Task {
                await speechService.startRecording()
            }
        }
    }

    private func applyAndDismiss() {
        do {
            try ExpenseTriageAgentService.applyPlan(
                livePlan,
                to: expense,
                in: trip,
                existingMembers: members,
                existingSplits: existingSplits,
                modelContext: modelContext
            )
            dismiss()
        } catch {
            errorMessage = "保存归账结果失败：\(error.localizedDescription)"
        }
    }
}

/// Apple Pay 快捷指令 30 秒本地接入引导 + 模拟测试弹窗
struct ApplePayAutomationGuideSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSimulateCapture: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("100% 本地隐私 · 零银行密码", systemImage: "lock.shield.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(BrandColor.tiffanyBlue)
                        Text("通过 iOS 原生「快捷指令」监听 Apple Pay 刷卡事件，直接在本机写入旅行账本，不经任何云端，且仅在当前处于旅行日期内时才记录。")
                            .font(.caption)
                            .foregroundStyle(AppTheme.Colors.secondaryText)
                    }
                    .padding(14)
                    .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(alignment: .leading, spacing: 12) {
                        Text("4 步完成 iPhone 配置")
                            .font(.headline)
                        stepRow(number: "1", text: "打开 iPhone 自带的「快捷指令」App → 底部切到「自动化」→ 点右上角「+」。")
                        stepRow(number: "2", text: "选择「交易（Transaction）」触发器，勾选你常用的 Apple Pay 卡片，设为「立即运行」。")
                        stepRow(number: "3", text: "新建空白自动化 → 搜索「玩啥儿」→ 添加「记录 Apple Pay 旅行消费」。")
                        stepRow(number: "4", text: "将参数「消费金额」设为「快捷指令输入 · 金额」，「商户名称」设为「快捷指令输入 · 商户」即可完成。")
                    }
                    .padding(14)
                    .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    Button {
                        onSimulateCapture()
                        dismiss()
                    } label: {
                        Label("现在模拟一笔 Apple Pay 刷卡试试归账", systemImage: "wand.and.stars")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(BrandColor.tiffanyBlue, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
            }
            .background(AppTheme.Colors.screenBackground)
            .navigationTitle("Apple Pay 自动记账")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func stepRow(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption.monospacedDigit().weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(BrandColor.tiffanyBlue, in: Circle())
            Text(text)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
