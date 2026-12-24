import SwiftData
import SwiftUI

struct QuickVoiceAssistantSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Trip.startDate, order: .reverse) private var trips: [Trip]
    @Query private var allMembers: [TripMember]

    let onSwitchExplore: (ExploreMode, String?) -> Void
    let onOpenRadar: () -> Void
    let onActionFeedback: (String) -> Void

    @StateObject private var speech = SpeechRecognizerService()
    @State private var parsedIntent: AssistantCommandIntent?
    @State private var isParsing = false

    private let examplePrompts = [
        "刚才打车 48 刀我付的，四个人平摊",
        "加油 65 AUD 拼车 3 个人",
        "附近适合拍人像的地方"
    ]

    private var activeTrip: Trip? {
        trips.first
    }

    private var defaultCurrency: String {
        activeTrip?.currencyCode ?? UserDefaults.standard.string(forKey: AppPreferences.defaultCurrencyCodeKey) ?? "AUD"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                    micHeaderCard
                    inputEditorCard
                    exampleChipsSection
                    if let parsedIntent {
                        parsedResultCard(parsedIntent)
                    }
                }
                .padding(AppTheme.Spacing.medium)
            }
            .background(AppTheme.Colors.screenBackground)
            .navigationTitle("语音 / 速记助手")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        speech.stopRecording()
                        dismiss()
                    }
                }
            }
            .onDisappear {
                speech.stopRecording()
            }
            .onChange(of: speech.transcript) { _, newValue in
                if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Task { await parseCurrentInput() }
                }
            }
        }
    }

    private var micHeaderCard: some View {
        CardContainer {
            VStack(spacing: 12) {
                Button {
                    speech.toggleRecording()
                } label: {
                    ZStack {
                        Circle()
                            .fill(speech.isRecording ? BrandColor.portraitCoral : BrandColor.primaryBlue)
                            .frame(width: 72, height: 72)
                            .shadow(color: (speech.isRecording ? BrandColor.portraitCoral : BrandColor.primaryBlue).opacity(0.4), radius: 12)

                        Image(systemName: speech.isRecording ? "stop.fill" : "mic.fill")
                            .font(.title)
                            .foregroundStyle(.white)
                    }
                }
                .buttonStyle(.plain)

                Text(speech.isRecording ? "正在聆听… 点击停止" : "点击说话，或在下方直接输入")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(speech.isRecording ? BrandColor.portraitCoral : .primary)

                if let err = speech.errorMessage {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var inputEditorCard: some View {
        CardContainer(padding: AppTheme.Layout.compactCardPadding) {
            VStack(alignment: .leading, spacing: 8) {
                Text("指令内容")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                TextField("例如：刚才加油 65 刀我付的，四个人拼车平摊", text: $speech.transcript, axis: .vertical)
                    .lineLimit(2...4)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    if !speech.transcript.isEmpty {
                        Button("清空") {
                            speech.transcript = ""
                            parsedIntent = nil
                        }
                        .font(.caption)
                    }
                    Spacer()
                    Button {
                        Task { await parseCurrentInput() }
                    } label: {
                        Label(isParsing ? "解析中…" : "解析指令", systemImage: "sparkles")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(speech.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isParsing)
                }
            }
        }
    }

    private var exampleChipsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("试试这样说")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ForEach(examplePrompts, id: \.self) { prompt in
                Button {
                    speech.transcript = prompt
                    Task { await parseCurrentInput() }
                } label: {
                    HStack {
                        Image(systemName: "quote.bubble")
                            .foregroundStyle(BrandColor.primaryBlue)
                        Text(prompt)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "arrow.up.left")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func parsedResultCard(_ intent: AssistantCommandIntent) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 10) {
                switch intent {
                case .createExpense(let cmd):
                    Label("识别为快速记账", systemImage: "creditcard.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(BrandColor.landscapeTeal)

                    let minor = MoneyUtilities.minorUnits(from: cmd.amountDecimal, currencyCode: cmd.currencyCode)
                    let formattedTotal = AppTheme.Currency.formatted(minorUnits: minor, currencyCode: cmd.currencyCode)

                    Text("\(cmd.title) · \(formattedTotal)（\(cmd.category.displayName)）")
                        .font(.headline)

                    if let mode = cmd.splitMode {
                        let count = cmd.participantCount ?? max(2, activeTripMembers.count)
                        let perPerson = AppTheme.Currency.formatted(minorUnits: minor / max(count, 1), currencyCode: cmd.currencyCode)
                        Text("\(mode.displayName)：\(count) 人参与，人均约 \(perPerson)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let trip = activeTrip {
                        Button {
                            commitExpense(cmd, to: trip)
                        } label: {
                            Label("确认写入「\(trip.name)」", systemImage: "checkmark.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(BrandColor.landscapeTeal)
                    } else {
                        Text("当前还没有行程，请先在「旅行」Tab 创建一个行程后再入账。")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                case .switchExplore(let mode, let subFilter):
                    Label("识别为地图探索指令", systemImage: mode.systemImage)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(mode.tintColor)

                    Text("切换到「\(mode.displayName)\(subFilter.map { " · \($0)" } ?? "")」并自动搜索周边")
                        .font(.subheadline)

                    Button {
                        onSwitchExplore(mode, subFilter)
                        dismiss()
                    } label: {
                        Label("立即在地图查看", systemImage: "map.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(mode.tintColor)

                case .openRadar:
                    Label("识别为场景雷达指令", systemImage: "sparkles")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(BrandColor.goldenAmber)

                    Button {
                        dismiss()
                        onOpenRadar()
                    } label: {
                        Label("打开当下场景雷达", systemImage: "sparkles")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(BrandColor.goldenAmber)

                case .unknown(let msg):
                    Label(msg, systemImage: "questionmark.circle")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var activeTripMembers: [TripMember] {
        guard let tripID = activeTrip?.id else { return [] }
        return allMembers.filter { $0.tripID == tripID }
    }

    private func parseCurrentInput() async {
        isParsing = true
        defer { isParsing = false }
        parsedIntent = await NaturalLanguageCommandService.parse(
            input: speech.transcript,
            defaultCurrency: defaultCurrency
        )
    }

    private func commitExpense(_ cmd: ParsedExpenseCommand, to trip: Trip) {
        let now = Date()
        let minorUnits = MoneyUtilities.minorUnits(from: cmd.amountDecimal, currencyCode: cmd.currencyCode)
        let expense = Expense(
            title: cmd.title,
            amountMinorUnits: minorUnits,
            currencyCode: cmd.currencyCode,
            category: cmd.category,
            paidAt: now,
            notes: "语音速记：\(speech.transcript)",
            createdAt: now,
            updatedAt: now
        )
        modelContext.insert(expense)
        trip.expenses.append(expense)
        trip.updatedAt = now

        if let splitMode = cmd.splitMode {
            var members = allMembers.filter { $0.tripID == trip.id }
            if members.isEmpty {
                let me = TripMember(tripID: trip.id, name: "我", isSelf: true)
                modelContext.insert(me)
                members.append(me)
            }
            let targetCount = max(cmd.participantCount ?? members.count, 2)
            while members.count < targetCount {
                let extra = TripMember(tripID: trip.id, name: "同行人\(members.count)", isSelf: false)
                modelContext.insert(extra)
                members.append(extra)
            }
            let participants = Array(members.prefix(targetCount))
            let payerID = participants.first(where: \.isSelf)?.id ?? participants[0].id
            let shares = SplitSettlementService.equalShares(
                totalMinorUnits: minorUnits,
                memberIDs: participants.map(\.id)
            )
            for (memberID, shareMinor) in shares {
                let split = ExpenseSplit(
                    expenseID: expense.id,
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

        try? modelContext.save()
        let formatted = AppTheme.Currency.formatted(minorUnits: minorUnits, currencyCode: cmd.currencyCode)
        onActionFeedback("已入账：\(cmd.title) \(formatted)")
        dismiss()
    }
}
