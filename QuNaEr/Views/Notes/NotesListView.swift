import SwiftData
import SwiftUI

struct NotesListView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var isShowingNoteForm = false
    @State private var deleteErrorMessage: String?

    let trip: Trip

    var body: some View {
        Group {
            if sortedNotes.isEmpty {
                EmptyStateView(
                    title: "还没有旅行笔记",
                    message: "记录路线经验、避坑提醒、餐厅评价或每日心情。",
                    systemImage: "note.text",
                    actionTitle: "添加笔记",
                    actionAccessibilityLabel: "添加旅行笔记"
                ) {
                    isShowingNoteForm = true
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, AppTheme.Spacing.medium)
            } else {
                notesList
            }
        }
        .navigationTitle("笔记")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isShowingNoteForm = true
                } label: {
                    Image(systemName: "plus")
                        .accessibilityTapTarget()
                }
                .accessibilityLabel("添加旅行笔记")
            }
        }
        .sheet(isPresented: $isShowingNoteForm) {
            NavigationStack {
                NoteFormView(mode: .create(trip))
            }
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

    private var notesList: some View {
        List {
            ForEach(sortedNotes) { note in
                NavigationLink {
                    NoteDetailView(note: note)
                } label: {
                    NoteCardView(note: note)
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
            .onDelete(perform: deleteNotes)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(AppTheme.Colors.screenBackground)
    }

    private var sortedNotes: [NoteEntry] {
        trip.notes.sorted { lhs, rhs in
            lhs.updatedAt > rhs.updatedAt
        }
    }

    private func deleteNotes(at offsets: IndexSet) {
        let notesToDelete = offsets.map { sortedNotes[$0] }

        for note in notesToDelete {
            trip.notes.removeAll { $0.id == note.id }
            modelContext.delete(note)
        }

        trip.updatedAt = .now
        do {
            try modelContext.save()
        } catch {
            deleteErrorMessage = "笔记没有删除成功，请稍后重试。"
        }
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
}

private struct NoteCardView: View {
    let note: NoteEntry

    var body: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                Text(titleText)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Text(contentPreview)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Label(updatedAtText, systemImage: "clock")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(titleText), \(contentPreview), 更新时间 \(updatedAtText)")
    }

    private var titleText: String {
        note.title.isEmpty ? "未命名笔记" : note.title
    }

    private var contentPreview: String {
        note.content.isEmpty ? "未填写内容" : note.content
    }

    private var updatedAtText: String {
        AppTheme.DateFormats.string(note.updatedAt, format: AppTheme.DateFormats.dateTime)
    }
}

#Preview {
    NavigationStack {
        NotesListView(trip: TripModulePreviewData.trip)
    }
    .modelContainer(TripModulePreviewData.container)
}
