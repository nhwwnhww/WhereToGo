import SwiftData
import SwiftUI

struct NoteDetailView: View {
    @State private var isShowingEditForm = false

    let note: NoteEntry

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                headerCard
                contentCard
                metadataCard
            }
            .padding(AppTheme.Spacing.medium)
        }
        .navigationTitle(note.title.isEmpty ? "笔记详情" : note.title)
        .navigationBarTitleDisplayMode(.inline)
        .background(AppTheme.Colors.screenBackground)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("编辑") {
                    isShowingEditForm = true
                }
                .accessibilityLabel("编辑笔记")
            }
        }
        .sheet(isPresented: $isShowingEditForm) {
            NavigationStack {
                NoteFormView(mode: .edit(note))
            }
        }
    }

    private var headerCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                Text(titleText)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Label("更新时间 \(updatedAtText)", systemImage: "clock")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private var contentCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                SectionHeaderView(title: "内容")

                Text(contentText)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("笔记内容，\(contentText)")
    }

    private var metadataCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                SectionHeaderView(title: "时间")
                NoteDetailRow(title: "创建时间", value: createdAtText, systemImage: "calendar")
                NoteDetailRow(title: "更新时间", value: updatedAtText, systemImage: "clock")
            }
        }
    }

    private var titleText: String {
        note.title.isEmpty ? "未命名笔记" : note.title
    }

    private var contentText: String {
        note.content.isEmpty ? "未填写内容" : note.content
    }

    private var createdAtText: String {
        AppTheme.DateFormats.string(note.createdAt, format: AppTheme.DateFormats.dateTime)
    }

    private var updatedAtText: String {
        AppTheme.DateFormats.string(note.updatedAt, format: AppTheme.DateFormats.dateTime)
    }
}

private struct NoteDetailRow: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppTheme.Spacing.small) {
            Image(systemName: systemImage)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: AppTheme.IconSize.small)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text(value)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)，\(value)")
    }
}

#Preview {
    NavigationStack {
        NoteDetailView(note: NoteDetailPreviewData.note)
    }
    .modelContainer(NoteDetailPreviewData.container)
}

@MainActor
private enum NoteDetailPreviewData {
    static let container: ModelContainer = {
        try! SampleDataFactory.makeInMemoryContainer()
    }()

    static let note: NoteEntry = {
        let trips = try! container.mainContext.fetch(FetchDescriptor<Trip>())
        return trips[0].notes[0]
    }()
}
