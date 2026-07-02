import SwiftData
import SwiftUI

struct TripsListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Trip.startDate, order: .forward) private var trips: [Trip]
    @State private var path: [TripsRoute] = []
    @State private var editingTrip: Trip?
    @State private var operationErrorMessage: String?

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if trips.isEmpty {
                    emptyState
                } else {
                    tripsList
                }
            }
            .navigationTitle("旅行")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        path.append(.createTrip)
                    } label: {
                        Image(systemName: "plus")
                            .accessibilityTapTarget()
                    }
                    .accessibilityLabel("创建旅行")
                }
            }
            .navigationDestination(for: TripsRoute.self) { route in
                switch route {
                case .createTrip:
                    TripFormView(mode: .create) { trip in
                        path = [.dashboard(trip.id)]
                    }
                case .dashboard(let tripID):
                    TripDashboardRouteView(tripID: tripID)
                }
            }
            .sheet(item: $editingTrip) { trip in
                NavigationStack {
                    TripFormView(mode: .edit(trip))
                }
            }
            .alert("操作失败", isPresented: isShowingOperationError) {
                Button("确定") {
                    operationErrorMessage = nil
                }
            } message: {
                Text(operationErrorMessage ?? "请稍后重试。")
            }
            .background(AppTheme.Colors.screenBackground)
        }
    }

    private var emptyState: some View {
        VStack(spacing: AppTheme.Spacing.medium) {
            EmptyStateView(
                title: "还没有旅行",
                message: "创建第一段旅行，开始规划地点、记录消费和保存旅行笔记。",
                systemImage: "map",
                actionTitle: "创建旅行",
                actionAccessibilityLabel: "创建第一段旅行"
            ) {
                path.append(.createTrip)
            }

            #if DEBUG
            SecondaryActionButton(
                "插入示例数据",
                systemImage: "wand.and.sparkles",
                accessibilityLabel: "插入示例旅行数据"
            ) {
                insertSampleDataIfNeeded()
            }
            .frame(maxWidth: 260)
            #endif
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, AppTheme.Spacing.medium)
    }

    private var tripsList: some View {
        List {
            ForEach(trips) { trip in
                TripCardView(
                    trip: trip,
                    onOpen: {
                        path.append(.dashboard(trip.id))
                    },
                    onEdit: {
                        editingTrip = trip
                    }
                )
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
            .onDelete(perform: deleteTrips)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(AppTheme.Colors.screenBackground)
    }

    private func deleteTrips(at offsets: IndexSet) {
        let tripsToDelete = offsets.map { trips[$0] }
        let fileNamesToDelete = imageFileNames(in: tripsToDelete)

        do {
            for trip in tripsToDelete {
                modelContext.delete(trip)
            }

            try modelContext.save()
        } catch {
            operationErrorMessage = "删除旅行失败，请稍后重试。"
            return
        }

        do {
            try ImageStorageService.deleteImages(fileNames: fileNamesToDelete)
        } catch {
            operationErrorMessage = "旅行已删除，但部分本地图片文件未能清理。"
        }
    }

    #if DEBUG
    private func insertSampleDataIfNeeded() {
        do {
            _ = try SampleDataFactory.insertSampleTripIfNeeded(in: modelContext)
        } catch {
            operationErrorMessage = "无法插入示例数据，请稍后重试。"
        }
    }
    #endif

    private var isShowingOperationError: Binding<Bool> {
        Binding(
            get: { operationErrorMessage != nil },
            set: { newValue in
                if !newValue {
                    operationErrorMessage = nil
                }
            }
        )
    }

    private func imageFileNames(in trips: [Trip]) -> [String] {
        trips.flatMap { trip in
            trip.photos.map(\.imageFileName)
                + trip.expenses.compactMap { $0.receiptImageFileName }
        }
    }
}

private enum TripsRoute: Hashable {
    case createTrip
    case dashboard(UUID)
}

private struct TripCardView: View {
    let trip: Trip
    let onOpen: () -> Void
    let onEdit: () -> Void

    var body: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AppTheme.Spacing.small) {
                    Button(action: onOpen) {
                        VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                            Text(trip.name)
                                .font(.headline)
                                .foregroundStyle(.primary)
                                .lineLimit(2)

                            if !trip.destination.isEmpty {
                                Label(trip.destination, systemImage: "location")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("打开 \(trip.name)")

                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .frame(width: AppTheme.IconSize.medium, height: AppTheme.IconSize.medium)
                            .accessibilityTapTarget()
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("编辑 \(trip.name)")
                }

                Button(action: onOpen) {
                    VStack(alignment: .leading, spacing: AppTheme.Spacing.xSmall) {
                        TripMetricRow(
                            title: "Dates",
                            value: dateRangeText,
                            systemImage: "calendar"
                        )

                        TripMetricRow(
                            title: "状态",
                            value: statusPresentation.fullText,
                            systemImage: statusPresentation.systemImage
                        )

                        TripMetricRow(
                            title: "Budget",
                            value: trip.budgetDisplayText,
                            systemImage: "creditcard",
                            valueFont: .footnote.weight(.semibold)
                        )
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("打开 \(trip.name) 详情，\(dateRangeText)，\(statusPresentation.fullText)，预算 \(trip.budgetDisplayText)")

                Button(action: onOpen) {
                    HStack(spacing: AppTheme.Spacing.small) {
                        CountPill(
                            title: "Places",
                            count: trip.places.count,
                            systemImage: "mappin.and.ellipse"
                        )

                        CountPill(
                            title: "Expenses",
                            count: trip.expenses.count,
                            systemImage: "list.bullet.rectangle"
                        )
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("打开 \(trip.name) 总览，\(trip.places.count) 个地点，\(trip.expenses.count) 笔消费")
            }
        }
    }

    private var dateRangeText: String {
        "\(AppTheme.DateFormats.string(trip.startDate)) - \(AppTheme.DateFormats.string(trip.endDate))"
    }

    private var statusPresentation: TripStatusPresentation {
        TripStatusFormatter.presentation(for: trip)
    }
}

private struct TripMetricRow: View {
    let title: String
    let value: String
    let systemImage: String
    var valueFont: Font = .subheadline

    var body: some View {
        Label {
            HStack {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer(minLength: AppTheme.Spacing.small)
                Text(value)
                    .font(valueFont)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: AppTheme.IconSize.medium, height: AppTheme.IconSize.medium)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)，\(value)")
    }
}

private struct CountPill: View {
    let title: String
    let count: Int
    let systemImage: String

    var body: some View {
        Label {
            Text("\(count) \(title)")
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        } icon: {
            Image(systemName: systemImage)
                .imageScale(.small)
                .accessibilityHidden(true)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, AppTheme.Spacing.small)
        .padding(.vertical, AppTheme.Spacing.xSmall)
        .background(
            AppTheme.Colors.elevatedBackground,
            in: Capsule()
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)，\(count)")
    }
}

private extension Trip {
    var budgetDisplayText: String {
        let spentText = AppTheme.Currency.formatted(
            minorUnits: totalSpentMinorUnits,
            currencyCode: currencyCode
        )

        guard budgetMinorUnits > 0 else {
            return "\(spentText) / 未设预算"
        }

        let budgetText = AppTheme.Currency.formatted(
            minorUnits: budgetMinorUnits,
            currencyCode: currencyCode
        )

        return "\(spentText) / \(budgetText)"
    }
}

#Preview("Empty") {
    TripsListView()
        .modelContainer(try! AppModelContainerFactory.makeInMemoryContainer())
}

#Preview("Trips") {
    TripsListView()
        .modelContainer(try! SampleDataFactory.makeInMemoryContainer())
}
