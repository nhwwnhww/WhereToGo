import SwiftData
import SwiftUI

struct TripTimelineView: View {
    let trip: Trip

    private var items: [TimelineItem] {
        TimelineItem.items(for: trip)
    }

    var body: some View {
        Group {
            if items.isEmpty {
                EmptyStateView(
                    title: "还没有时间线记录",
                    message: "添加地点、消费、照片或笔记后，这里会按时间汇总显示。",
                    systemImage: "list.bullet.rectangle.portrait"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(AppTheme.Spacing.medium)
            } else {
                timelineList
            }
        }
        .navigationTitle("旅行时间线")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppTheme.Colors.screenBackground)
    }

    private var timelineList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(items.indices, id: \.self) { index in
                    let item = items[index]

                    NavigationLink {
                        destination(for: item)
                    } label: {
                        TimelineItemRow(
                            item: item,
                            isLast: index == items.count - 1
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.accessibilityLabel)
                }
            }
            .padding(AppTheme.Spacing.medium)
        }
    }

    @ViewBuilder
    private func destination(for item: TimelineItem) -> some View {
        switch item.source {
        case .place(let place):
            PlaceDetailView(place: place)
        case .expense(let expense):
            ExpenseDetailView(expense: expense)
        case .photo(let photo):
            PhotoDetailView(photo: photo, trip: trip)
        case .note(let note):
            NoteDetailView(note: note)
        }
    }
}

struct TimelineItem: Identifiable {
    let id: String
    let kind: TimelineItemKind
    let title: String
    let date: Date
    let summary: String
    let source: TimelineItemSource

    var dateText: String {
        AppTheme.DateFormats.string(date, format: AppTheme.DateFormats.dateTime)
    }

    var accessibilityLabel: String {
        "\(kind.displayName), \(title), \(dateText), \(summary)"
    }

    static func items(for trip: Trip) -> [TimelineItem] {
        let placeItems = trip.places.map { place in
            TimelineItem(
                id: "place-\(place.id.uuidString)",
                kind: .place,
                title: place.name.isEmpty ? "未命名地点" : place.name,
                date: place.visitDate ?? place.createdAt,
                summary: summary(
                    parts: [
                        place.category.displayName,
                        place.address.trimmedTimelineText,
                        place.notes.trimmedTimelineText
                    ],
                    fallback: place.visitDate == nil ? "未安排访问时间，按创建时间显示" : "已安排访问时间"
                ),
                source: .place(place)
            )
        }

        let expenseItems = trip.expenses.map { expense in
            TimelineItem(
                id: "expense-\(expense.id.uuidString)",
                kind: .expense,
                title: expense.title.isEmpty ? "未命名消费" : expense.title,
                date: expense.paidAt,
                summary: summary(
                    parts: [
                        expense.category.displayName,
                        AppTheme.Currency.formatted(
                            minorUnits: expense.amountMinorUnits,
                            currencyCode: expense.currencyCode
                        ),
                        expense.notes.trimmedTimelineText
                    ],
                    fallback: "消费记录"
                ),
                source: .expense(expense)
            )
        }

        let photoItems = trip.photos.map { photo in
            TimelineItem(
                id: "photo-\(photo.id.uuidString)",
                kind: .photo,
                title: photo.title.isEmpty ? "旅行照片" : photo.title,
                date: photo.capturedAt,
                summary: summary(
                    parts: [
                        photo.notes.trimmedTimelineText,
                        coordinateSummary(latitude: photo.latitude, longitude: photo.longitude)
                    ],
                    fallback: "照片记录"
                ),
                source: .photo(photo)
            )
        }

        let noteItems = trip.notes.map { note in
            TimelineItem(
                id: "note-\(note.id.uuidString)",
                kind: .note,
                title: note.title.isEmpty ? "未命名笔记" : note.title,
                date: note.updatedAt,
                summary: note.content.trimmedTimelineText ?? "笔记记录",
                source: .note(note)
            )
        }

        return (placeItems + expenseItems + photoItems + noteItems)
            .sorted { lhs, rhs in
                if lhs.date == rhs.date {
                    return lhs.title < rhs.title
                }

                return lhs.date > rhs.date
            }
    }

    private static func summary(parts: [String?], fallback: String) -> String {
        let text = parts
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        return text.isEmpty ? fallback : text
    }

    private static func coordinateSummary(latitude: Double?, longitude: Double?) -> String? {
        guard let latitude, let longitude else {
            return nil
        }

        return String(format: "%.4f, %.4f", latitude, longitude)
    }
}

enum TimelineItemKind {
    case place
    case expense
    case photo
    case note

    var displayName: String {
        switch self {
        case .place:
            "地点"
        case .expense:
            "消费"
        case .photo:
            "照片"
        case .note:
            "笔记"
        }
    }

    var systemImage: String {
        switch self {
        case .place:
            "mappin.and.ellipse"
        case .expense:
            "creditcard"
        case .photo:
            "photo"
        case .note:
            "note.text"
        }
    }
}

enum TimelineItemSource {
    case place(TripPlace)
    case expense(Expense)
    case photo(PhotoEntry)
    case note(NoteEntry)
}

private struct TimelineItemRow: View {
    let item: TimelineItem
    let isLast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: AppTheme.Spacing.medium) {
            timelineMarker

            CardContainer(padding: AppTheme.Layout.compactCardPadding) {
                VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                    HStack(alignment: .firstTextBaseline, spacing: AppTheme.Spacing.small) {
                        Text(item.kind.displayName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)

                        Spacer(minLength: AppTheme.Spacing.small)

                        Text(item.dateText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Text(item.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    Text(item.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.bottom, AppTheme.Spacing.medium)
        }
        .accessibilityElement(children: .ignore)
    }

    private var timelineMarker: some View {
        VStack(spacing: AppTheme.Spacing.xSmall) {
            ZStack {
                Circle()
                    .fill(AppTheme.Colors.elevatedBackground)
                    .frame(width: 36, height: 36)

                Image(systemName: item.kind.systemImage)
                    .font(.system(size: AppTheme.IconSize.small, weight: .semibold))
                    .foregroundStyle(.tint)
            }
            .overlay {
                Circle()
                    .stroke(AppTheme.Colors.border, lineWidth: 0.5)
            }
            .accessibilityHidden(true)

            if !isLast {
                Rectangle()
                    .fill(AppTheme.Colors.border)
                    .frame(width: 1)
                    .frame(height: 72)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: 36)
    }
}

private extension String {
    var trimmedTimelineText: String? {
        let text = trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}

#Preview {
    NavigationStack {
        TripTimelineView(trip: TripTimelinePreviewData.trip)
    }
    .modelContainer(TripTimelinePreviewData.container)
}

@MainActor
private enum TripTimelinePreviewData {
    static let container: ModelContainer = {
        try! SampleDataFactory.makeInMemoryContainer()
    }()

    static let trip: Trip = {
        let trips = try! container.mainContext.fetch(FetchDescriptor<Trip>())
        return trips[0]
    }()
}
