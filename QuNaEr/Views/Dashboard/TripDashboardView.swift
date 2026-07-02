import SwiftData
import SwiftUI
import UIKit

struct TripDashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var activeQuickActionSheet: DashboardQuickActionSheet?
    @State private var quickPhotoErrorMessage: String?

    let trip: Trip

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
                dashboardHeader

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: AppTheme.Spacing.medium),
                        GridItem(.flexible(), spacing: AppTheme.Spacing.medium)
                    ],
                    spacing: AppTheme.Spacing.medium
                ) {
                    StatCard(
                        title: "总预算",
                        value: formattedMoney(trip.budgetMinorUnits),
                        systemImage: "creditcard",
                        accessibilityLabel: "总预算，\(formattedMoney(trip.budgetMinorUnits))"
                    )

                    StatCard(
                        title: "已花费",
                        value: formattedMoney(totalSpentMinorUnits),
                        systemImage: "chart.line.uptrend.xyaxis",
                        accessibilityLabel: "已花费，\(formattedMoney(totalSpentMinorUnits))"
                    )

                    StatCard(
                        title: "剩余预算",
                        value: formattedMoney(remainingBudgetMinorUnits),
                        systemImage: "banknote",
                        accessibilityLabel: "剩余预算，\(formattedMoney(remainingBudgetMinorUnits))"
                    )

                    StatCard(
                        title: "地点数量",
                        value: "\(trip.places.count)",
                        systemImage: "mappin.and.ellipse",
                        accessibilityLabel: "地点数量，\(trip.places.count) 个地点"
                    )

                    StatCard(
                        title: "照片数量",
                        value: "\(trip.photos.count)",
                        systemImage: "photo.on.rectangle",
                        accessibilityLabel: "照片数量，\(trip.photos.count) 张照片"
                    )
                }

                quickActionsSection

                VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                    SectionHeaderView(
                        title: "旅行模块",
                        subtitle: "进入时间线、地点、地图、消费、相册和笔记"
                    )

                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 150), spacing: AppTheme.Spacing.medium)],
                        spacing: AppTheme.Spacing.medium
                    ) {
                        ModuleNavigationCard(
                            title: "旅行时间线",
                            subtitle: "\(timelineItemCount) 条记录",
                            systemImage: "list.bullet.rectangle.portrait"
                        ) {
                            TripTimelineView(trip: trip)
                        }

                        ModuleNavigationCard(
                            title: "行程地点",
                            subtitle: "\(trip.places.count) 个地点",
                            systemImage: "mappin.and.ellipse"
                        ) {
                            PlacesListView(trip: trip)
                        }

                        ModuleNavigationCard(
                            title: "地图",
                            subtitle: "查看旅行地点",
                            systemImage: "map"
                        ) {
                            TripMapView(trip: trip)
                        }

                        ModuleNavigationCard(
                            title: "消费",
                            subtitle: "\(trip.expenses.count) 笔记录",
                            systemImage: "creditcard"
                        ) {
                            ExpensesListView(trip: trip)
                        }

                        ModuleNavigationCard(
                            title: "相册",
                            subtitle: "\(trip.photos.count) 张照片",
                            systemImage: "photo.on.rectangle"
                        ) {
                            PhotosListView(trip: trip)
                        }

                        ModuleNavigationCard(
                            title: "笔记",
                            subtitle: "\(trip.notes.count) 条笔记",
                            systemImage: "note.text"
                        ) {
                            NotesListView(trip: trip)
                        }
                    }
                }
            }
            .padding(AppTheme.Spacing.medium)
        }
        .navigationTitle(trip.name)
        .background(AppTheme.Colors.screenBackground)
        .sheet(item: $activeQuickActionSheet) { sheet in
            quickActionSheetContent(for: sheet)
        }
        .alert("保存照片失败", isPresented: isShowingQuickPhotoError) {
            Button("确定") {
                quickPhotoErrorMessage = nil
            }
        } message: {
            Text(quickPhotoErrorMessage ?? "请稍后重试。")
        }
    }

    private var dashboardHeader: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AppTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: AppTheme.Spacing.xSmall) {
                        Text(trip.name)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)

                        Label(trip.destination, systemImage: "location")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)

                        Label(dateRangeText, systemImage: "calendar")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: AppTheme.Spacing.small)

                    TripStatusBadge(status: statusPresentation)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(trip.name)，目的地 \(trip.destination)，日期 \(dateRangeText)，\(statusPresentation.fullText)")
    }

    private var quickActionsSection: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
            SectionHeaderView(
                title: "快速操作",
                subtitle: "旅行中常用记录入口"
            )

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 130), spacing: AppTheme.Spacing.medium)],
                spacing: AppTheme.Spacing.medium
            ) {
                DashboardQuickActionButton(
                    title: "快速记账",
                    systemImage: "plus.circle"
                ) {
                    activeQuickActionSheet = .expense
                }

                DashboardQuickActionButton(
                    title: "添加地点",
                    systemImage: "mappin.and.ellipse"
                ) {
                    activeQuickActionSheet = .place
                }

                DashboardQuickActionButton(
                    title: "拍旅行照片",
                    systemImage: "camera"
                ) {
                    activeQuickActionSheet = .photo(.camera)
                }

                DashboardQuickActionButton(
                    title: "写笔记",
                    systemImage: "square.and.pencil"
                ) {
                    activeQuickActionSheet = .note
                }

                NavigationLink {
                    TripMapView(trip: trip)
                } label: {
                    DashboardQuickActionCard(
                        title: "打开地图",
                        systemImage: "map"
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("打开地图")
            }
        }
    }

    @ViewBuilder
    private func quickActionSheetContent(for sheet: DashboardQuickActionSheet) -> some View {
        switch sheet {
        case .expense:
            NavigationStack {
                ExpenseFormView(mode: .create(trip))
            }
        case .place:
            NavigationStack {
                PlaceFormView(mode: .create(trip))
            }
        case .photo(let source):
            ImagePickerView(source: source) { image in
                activeQuickActionSheet = nil
                saveQuickPhoto(image)
            } onCancel: {
                activeQuickActionSheet = nil
            }
        case .note:
            NavigationStack {
                NoteFormView(mode: .create(trip))
            }
        }
    }

    private var dateRangeText: String {
        "\(AppTheme.DateFormats.string(trip.startDate)) - \(AppTheme.DateFormats.string(trip.endDate))"
    }

    private var totalSpentMinorUnits: Int {
        trip.expenses.reduce(0) { total, expense in
            total + expense.amountMinorUnits
        }
    }

    private var remainingBudgetMinorUnits: Int {
        trip.budgetMinorUnits - totalSpentMinorUnits
    }

    private var timelineItemCount: Int {
        trip.places.count + trip.expenses.count + trip.photos.count + trip.notes.count
    }

    private var statusPresentation: TripStatusPresentation {
        TripStatusFormatter.presentation(for: trip)
    }

    private func formattedMoney(_ minorUnits: Int) -> String {
        AppTheme.Currency.formatted(
            minorUnits: minorUnits,
            currencyCode: trip.currencyCode
        )
    }

    private var isShowingQuickPhotoError: Binding<Bool> {
        Binding(
            get: { quickPhotoErrorMessage != nil },
            set: { newValue in
                if !newValue {
                    quickPhotoErrorMessage = nil
                }
            }
        )
    }

    private func saveQuickPhoto(_ image: UIImage) {
        do {
            try PhotoEntryService.addPhoto(image, to: trip, in: modelContext)
        } catch let error as PhotoEntrySaveError {
            quickPhotoErrorMessage = error.userMessage
        } catch {
            quickPhotoErrorMessage = "照片没有保存成功，请稍后重试。"
        }
    }
}

private enum DashboardQuickActionSheet: Identifiable {
    case expense
    case place
    case photo(ImagePickerSource)
    case note

    var id: String {
        switch self {
        case .expense:
            "expense"
        case .place:
            "place"
        case .photo(let source):
            "photo-\(source.rawValue)"
        case .note:
            "note"
        }
    }
}

private struct DashboardQuickActionButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DashboardQuickActionCard(
                title: title,
                systemImage: systemImage
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

private struct DashboardQuickActionCard: View {
    let title: String
    let systemImage: String

    var body: some View {
        CardContainer(padding: AppTheme.Layout.compactCardPadding) {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                Image(systemName: systemImage)
                    .font(.system(size: AppTheme.IconSize.medium, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: AppTheme.IconSize.large, height: AppTheme.IconSize.large, alignment: .leading)
                    .accessibilityHidden(true)

                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }
}

private struct TripStatusBadge: View {
    let status: TripStatusPresentation

    var body: some View {
        VStack(alignment: .trailing, spacing: AppTheme.Spacing.xxSmall) {
            Label(status.title, systemImage: status.systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tint)

            Text(status.detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, AppTheme.Spacing.small)
        .padding(.vertical, AppTheme.Spacing.xSmall)
        .background(
            AppTheme.Colors.elevatedBackground,
            in: RoundedRectangle(cornerRadius: AppTheme.Radius.small, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }
}

private struct ModuleNavigationCard<Destination: View>: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let destination: () -> Destination

    init(
        title: String,
        subtitle: String,
        systemImage: String,
        @ViewBuilder destination: @escaping () -> Destination
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.destination = destination
    }

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            CardContainer(padding: AppTheme.Layout.compactCardPadding) {
                VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                    Image(systemName: systemImage)
                        .font(.system(size: AppTheme.IconSize.medium, weight: .semibold))
                        .foregroundStyle(.tint)
                        .frame(width: AppTheme.IconSize.large, height: AppTheme.IconSize.large, alignment: .leading)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(.primary)

                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(subtitle)")
    }
}

struct TripDashboardRouteView: View {
    @Query private var trips: [Trip]

    init(tripID: UUID) {
        let targetID = tripID
        _trips = Query(filter: #Predicate<Trip> { trip in
            trip.id == targetID
        })
    }

    var body: some View {
        if let trip = trips.first {
            TripDashboardView(trip: trip)
        } else {
            EmptyStateView(
                title: "Trip not found",
                message: "This trip may have been deleted.",
                systemImage: "exclamationmark.triangle"
            )
            .navigationTitle("Trip")
            .background(AppTheme.Colors.screenBackground)
        }
    }
}

#Preview {
    NavigationStack {
        TripDashboardView(trip: TripDashboardPreviewData.trip)
    }
    .modelContainer(TripDashboardPreviewData.container)
}

@MainActor
private enum TripDashboardPreviewData {
    static let container: ModelContainer = {
        try! SampleDataFactory.makeInMemoryContainer()
    }()

    static let trip: Trip = {
        let trips = try! container.mainContext.fetch(FetchDescriptor<Trip>())
        return trips[0]
    }()
}
