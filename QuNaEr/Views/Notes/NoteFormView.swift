import SwiftData
import SwiftUI

struct NoteFormView: View {
    enum Mode {
        case create(Trip)
        case edit(NoteEntry)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    private let mode: Mode

    @State private var title: String
    @State private var content: String
    @State private var saveError: String?
    @FocusState private var focusedField: Field?

    init(mode: Mode) {
        self.mode = mode

        switch mode {
        case .create:
            _title = State(initialValue: "")
            _content = State(initialValue: "")
        case .edit(let note):
            _title = State(initialValue: note.title)
            _content = State(initialValue: note.content)
        }
    }

    var body: some View {
        Form {
            Section("标题") {
                TextField("笔记标题", text: $title)
                    .textInputAutocapitalization(.sentences)
                    .focused($focusedField, equals: .title)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .content }
                    .accessibilityLabel("笔记标题")
            }

            Section("内容") {
                ZStack(alignment: .topLeading) {
                    if content.isEmpty {
                        Text("记录路线经验、避坑提醒或每日心情")
                            .foregroundStyle(.secondary)
                            .padding(.top, AppTheme.Spacing.xSmall)
                            .padding(.leading, AppTheme.Spacing.xxSmall)
                            .accessibilityHidden(true)
                    }

                    TextEditor(text: $content)
                        .frame(minHeight: 180)
                        .focused($focusedField, equals: .content)
                        .accessibilityLabel("笔记内容")
                }
                .padding(.vertical, AppTheme.Spacing.xxSmall)
            }

            if !validationMessages.isEmpty {
                Section {
                    ForEach(validationMessages, id: \.self) { message in
                        Label(message, systemImage: "exclamationmark.circle")
                            .foregroundStyle(.red)
                    }
                }
            }

            if let saveError {
                Section {
                    Label(saveError, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(AppTheme.Colors.screenBackground)
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: title) { _, _ in
            saveError = nil
        }
        .onChange(of: content) { _, _ in
            saveError = nil
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") {
                    dismiss()
                }
                .accessibilityLabel("取消编辑笔记")
            }

            ToolbarItem(placement: .confirmationAction) {
                Button("保存") {
                    save()
                }
                .disabled(!canSave)
                .accessibilityLabel("保存笔记")
            }

            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    focusedField = nil
                }
                .accessibilityLabel("收起键盘")
            }
        }
    }

    private var navigationTitle: String {
        switch mode {
        case .create:
            "添加笔记"
        case .edit:
            "编辑笔记"
        }
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedContent: String {
        content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var validationMessages: [String] {
        var messages: [String] = []

        if trimmedTitle.isEmpty {
            messages.append("请输入笔记标题。")
        }

        if trimmedContent.isEmpty {
            messages.append("请输入笔记内容。")
        }

        return messages
    }

    private var canSave: Bool {
        validationMessages.isEmpty
    }

    private func save() {
        guard canSave else { return }

        let now = Date()

        switch mode {
        case .create(let trip):
            let note = NoteEntry(
                title: trimmedTitle,
                content: trimmedContent,
                createdAt: now,
                updatedAt: now
            )
            modelContext.insert(note)
            trip.notes.append(note)
            trip.updatedAt = now
        case .edit(let note):
            note.title = trimmedTitle
            note.content = trimmedContent
            note.updatedAt = now
        }

        do {
            try modelContext.save()
            dismiss()
        } catch {
            saveError = "保存失败，请稍后重试。"
        }
    }
}

private enum Field: Hashable {
    case title
    case content
}

#Preview("Create") {
    NavigationStack {
        NoteFormView(mode: .create(TripModulePreviewData.trip))
    }
    .modelContainer(TripModulePreviewData.container)
}

#Preview("Edit") {
    NavigationStack {
        NoteFormView(mode: .edit(NoteFormPreviewData.note))
    }
    .modelContainer(NoteFormPreviewData.container)
}

@MainActor
private enum NoteFormPreviewData {
    static let container: ModelContainer = {
        try! SampleDataFactory.makeInMemoryContainer()
    }()

    static let note: NoteEntry = {
        let trips = try! container.mainContext.fetch(FetchDescriptor<Trip>())
        return trips[0].notes[0]
    }()
}
