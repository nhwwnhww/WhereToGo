import SwiftData
import SwiftUI

struct TripFormView: View {
    enum Mode {
        case create
        case edit(Trip)
    }

    private static let currencyCodes = AppPreferences.supportedCurrencyCodes

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyCodeKey) private var defaultCurrencyCode = AppPreferences.defaultCurrencyCode

    private let mode: Mode
    private let onCreated: ((Trip) -> Void)?

    @State private var name: String
    @State private var destination: String
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var budgetText: String
    @State private var currencyCode: String
    @State private var saveError: String?
    @State private var didApplyDefaultCurrencyPreference: Bool
    @FocusState private var focusedField: Field?

    init(mode: Mode, onCreated: ((Trip) -> Void)? = nil) {
        self.mode = mode
        self.onCreated = onCreated

        switch mode {
        case .create:
            _name = State(initialValue: "")
            _destination = State(initialValue: "")
            _startDate = State(initialValue: .now)
            _endDate = State(initialValue: .now)
            _budgetText = State(initialValue: "0")
            _currencyCode = State(initialValue: "AUD")
            _didApplyDefaultCurrencyPreference = State(initialValue: false)
        case .edit(let trip):
            _name = State(initialValue: trip.name)
            _destination = State(initialValue: trip.destination)
            _startDate = State(initialValue: trip.startDate)
            _endDate = State(initialValue: trip.endDate)
            _budgetText = State(initialValue: Self.budgetText(from: trip))
            _currencyCode = State(initialValue: trip.currencyCode)
            _didApplyDefaultCurrencyPreference = State(initialValue: true)
        }
    }

    var body: some View {
        Form {
            Section("Trip") {
                TextField("旅行名称", text: $name)
                    .textInputAutocapitalization(.words)
                    .focused($focusedField, equals: .name)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .destination }

                TextField("目的地", text: $destination)
                    .textInputAutocapitalization(.words)
                    .focused($focusedField, equals: .destination)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .budget }
            }

            Section("Dates") {
                DatePicker("开始日期", selection: $startDate, displayedComponents: .date)
                DatePicker("结束日期", selection: $endDate, displayedComponents: .date)
            }

            Section("Budget") {
                MoneyInputField(
                    "总预算",
                    text: $budgetText,
                    currencyCode: currencyCode,
                    errorMessage: budgetValidationMessage,
                    accessibilityLabel: "总预算金额"
                )
                    .focused($focusedField, equals: .budget)

                Picker("主币种", selection: $currencyCode) {
                    ForEach(Self.currencyCodes, id: \.self) { code in
                        Text(code).tag(code)
                    }
                }
            }

            if !validationMessages.isEmpty || saveError != nil {
                Section {
                    ForEach(validationMessages, id: \.self) { message in
                        Label(message, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }

                    if let saveError {
                        Label(saveError, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }
                }
            }
        }
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(AppTheme.Colors.screenBackground)
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            applyDefaultCurrencyPreferenceIfNeeded()
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
                .accessibilityLabel("取消编辑旅行")
            }

            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    save()
                }
                .disabled(!canSave)
                .accessibilityLabel("保存旅行")
            }

            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    focusedField = nil
                }
                .accessibilityLabel("收起键盘")
            }
        }
    }

    private var navigationTitle: String {
        switch mode {
        case .create:
            "New Trip"
        case .edit:
            "Edit Trip"
        }
    }

    private var validationMessages: [String] {
        var messages: [String] = []

        if trimmedName.isEmpty {
            messages.append("旅行名称不能为空。")
        }

        if trimmedDestination.isEmpty {
            messages.append("目的地不能为空。")
        }

        if endDate < startDate {
            messages.append("结束日期不能早于开始日期。")
        }

        return messages
    }

    private var canSave: Bool {
        validationMessages.isEmpty && budgetValidationMessage == nil
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedDestination: String {
        destination.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var budgetDecimal: Decimal? {
        let trimmed = budgetText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .zero }

        return MoneyUtilities.decimal(fromUserInput: trimmed)
    }

    private var budgetValidationMessage: String? {
        guard let budgetDecimal else {
            return "总预算请输入有效数字。"
        }

        if budgetDecimal < 0 {
            return "总预算不能为负数。"
        }

        return nil
    }

    private func save() {
        guard canSave, let budgetDecimal else { return }

        let now = Date()
        let budgetMinorUnits = MoneyUtilities.minorUnits(
            from: budgetDecimal,
            currencyCode: currencyCode
        )
        let createdTrip: Trip?

        switch mode {
        case .create:
            let trip = Trip(
                name: trimmedName,
                destination: trimmedDestination,
                startDate: startDate,
                endDate: endDate,
                budgetMinorUnits: budgetMinorUnits,
                currencyCode: currencyCode,
                createdAt: now,
                updatedAt: now
            )
            modelContext.insert(trip)
            createdTrip = trip
        case .edit(let trip):
            trip.name = trimmedName
            trip.destination = trimmedDestination
            trip.startDate = startDate
            trip.endDate = endDate
            trip.budgetMinorUnits = budgetMinorUnits
            trip.currencyCode = currencyCode
            trip.updatedAt = now
            createdTrip = nil
        }

        do {
            try modelContext.save()
            if let createdTrip, let onCreated {
                onCreated(createdTrip)
            } else {
                dismiss()
            }
        } catch {
            saveError = "保存失败，请稍后重试。"
        }
    }

    private static func budgetText(from trip: Trip) -> String {
        MoneyUtilities.inputText(
            fromMinorUnits: trip.budgetMinorUnits,
            currencyCode: trip.currencyCode
        )
    }

    private func applyDefaultCurrencyPreferenceIfNeeded() {
        guard case .create = mode, !didApplyDefaultCurrencyPreference else {
            return
        }

        currencyCode = AppPreferences.normalizedCurrencyCode(defaultCurrencyCode)
        didApplyDefaultCurrencyPreference = true
    }
}

private enum Field: Hashable {
    case name
    case destination
    case budget
}

#Preview("Create") {
    NavigationStack {
        TripFormView(mode: .create)
    }
    .modelContainer(try! SampleDataFactory.makeInMemoryContainer())
}

#Preview("Edit") {
    NavigationStack {
        TripFormView(mode: .edit(TripFormPreviewData.trip))
    }
    .modelContainer(TripFormPreviewData.container)
}

@MainActor
private enum TripFormPreviewData {
    static let container: ModelContainer = {
        try! SampleDataFactory.makeInMemoryContainer()
    }()

    static let trip: Trip = {
        let trips = try! container.mainContext.fetch(FetchDescriptor<Trip>())
        return trips[0]
    }()
}
