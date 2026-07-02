import SwiftData
import SwiftUI

struct PlacesListView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var isShowingPlaceForm = false
    @State private var searchText = ""
    @State private var selectedCategoryFilter: PlaceCategoryFilter = .all
    @State private var deleteErrorMessage: String?

    let trip: Trip

    var body: some View {
        Group {
            if sortedPlaces.isEmpty {
                emptyPlacesContent
            } else {
                filteredPlacesContent
            }
        }
        .navigationTitle("行程地点")
        .searchable(text: $searchText, prompt: "搜索地点")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isShowingPlaceForm = true
                } label: {
                    Image(systemName: "plus")
                        .accessibilityTapTarget()
                }
                .accessibilityLabel("添加地点")
            }
        }
        .sheet(isPresented: $isShowingPlaceForm) {
            NavigationStack {
                PlaceFormView(mode: .create(trip))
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

    private var emptyPlacesContent: some View {
        EmptyStateView(
            title: "还没有地点",
            message: "添加景点、餐厅、酒店或交通点，开始规划你的旅行。",
            systemImage: "mappin.and.ellipse",
            actionTitle: "添加地点",
            actionAccessibilityLabel: "添加地点"
        ) {
            isShowingPlaceForm = true
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, AppTheme.Spacing.medium)
    }

    private var filteredPlacesContent: some View {
        VStack(spacing: 0) {
            categoryFilterBar

            if filteredPlaces.isEmpty {
                EmptyStateView(
                    title: "没有匹配地点",
                    message: "试试调整关键词或分类。",
                    systemImage: "magnifyingglass"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, AppTheme.Spacing.medium)
            } else {
                placesList
            }
        }
    }

    private var categoryFilterBar: some View {
        HStack(spacing: AppTheme.Spacing.medium) {
            Label("分类", systemImage: "line.3.horizontal.decrease.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            Spacer(minLength: AppTheme.Spacing.small)

            Picker("地点分类", selection: $selectedCategoryFilter) {
                ForEach(PlaceCategoryFilter.allCases) { filter in
                    Text(filter.displayName).tag(filter)
                }
            }
            .pickerStyle(.menu)
            .accessibilityLabel("地点分类筛选")
        }
        .padding(.horizontal, AppTheme.Spacing.medium)
        .padding(.vertical, AppTheme.Spacing.small)
        .background(AppTheme.Colors.screenBackground)
    }

    private var placesList: some View {
        List {
            ForEach(filteredPlaces) { place in
                NavigationLink {
                    PlaceDetailView(place: place)
                } label: {
                    PlaceCardView(place: place)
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
            .onDelete(perform: deletePlaces)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(AppTheme.Colors.screenBackground)
    }

    private var filteredPlaces: [TripPlace] {
        sortedPlaces.filter { place in
            matchesSelectedCategory(place) && matchesSearchText(place)
        }
    }

    private var sortedPlaces: [TripPlace] {
        trip.places.sorted { lhs, rhs in
            switch (lhs.visitDate, rhs.visitDate) {
            case let (lhsDate?, rhsDate?):
                return lhsDate < rhsDate
            case (.some, .none):
                return true
            case (.none, .some):
                return false
            case (.none, .none):
                return lhs.createdAt > rhs.createdAt
            }
        }
    }

    private var trimmedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func matchesSelectedCategory(_ place: TripPlace) -> Bool {
        guard let category = selectedCategoryFilter.category else {
            return true
        }

        return place.category == category
    }

    private func matchesSearchText(_ place: TripPlace) -> Bool {
        guard !trimmedSearchText.isEmpty else {
            return true
        }

        return [
            place.name,
            place.address,
            place.notes
        ].contains { value in
            value.localizedCaseInsensitiveContains(trimmedSearchText)
        }
    }

    private func deletePlaces(at offsets: IndexSet) {
        let placesToDelete = offsets.map { filteredPlaces[$0] }

        for place in placesToDelete {
            trip.places.removeAll { $0.id == place.id }
            modelContext.delete(place)
        }

        trip.updatedAt = .now
        do {
            try modelContext.save()
        } catch {
            deleteErrorMessage = "地点没有删除成功，请稍后重试。"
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

private enum PlaceCategoryFilter: String, CaseIterable, Identifiable {
    case all
    case attraction
    case restaurant
    case hotel
    case transport
    case shopping
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all:
            "全部"
        case .attraction:
            TripPlaceCategory.attraction.displayName
        case .restaurant:
            TripPlaceCategory.restaurant.displayName
        case .hotel:
            TripPlaceCategory.hotel.displayName
        case .transport:
            TripPlaceCategory.transport.displayName
        case .shopping:
            TripPlaceCategory.shopping.displayName
        case .other:
            TripPlaceCategory.other.displayName
        }
    }

    var category: TripPlaceCategory? {
        switch self {
        case .all:
            nil
        case .attraction:
            .attraction
        case .restaurant:
            .restaurant
        case .hotel:
            .hotel
        case .transport:
            .transport
        case .shopping:
            .shopping
        case .other:
            .other
        }
    }
}

private struct PlaceCardView: View {
    let place: TripPlace

    var body: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AppTheme.Spacing.small) {
                    VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                        Text(place.name)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(2)

                        Text(place.category.displayName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                    }

                    Spacer(minLength: AppTheme.Spacing.small)

                    CoordinateBadge(hasCoordinate: place.hasValidCoordinate)
                }

                VStack(alignment: .leading, spacing: AppTheme.Spacing.xSmall) {
                    PlaceInfoRow(
                        title: "地址",
                        value: place.address.isEmpty ? "未填写地址" : place.address,
                        systemImage: "location"
                    )

                    PlaceInfoRow(
                        title: "计划访问",
                        value: visitDateText,
                        systemImage: "calendar"
                    )
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var visitDateText: String {
        if let visitDate = place.visitDate {
            AppTheme.DateFormats.string(visitDate, format: AppTheme.DateFormats.dateTime)
        } else {
            "未安排时间"
        }
    }

    private var accessibilityLabel: String {
        "\(place.name), \(place.category.displayName), \(place.address), \(visitDateText), \(place.hasValidCoordinate ? "有坐标" : "无坐标")"
    }
}

private struct PlaceInfoRow: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        Label {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .foregroundStyle(.secondary)
                Spacer(minLength: AppTheme.Spacing.small)
                Text(value)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.subheadline)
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

private struct CoordinateBadge: View {
    let hasCoordinate: Bool

    var body: some View {
        Label(hasCoordinate ? "有坐标" : "无坐标", systemImage: hasCoordinate ? "location.fill" : "location.slash")
            .font(.caption.weight(.semibold))
            .foregroundStyle(hasCoordinate ? Color.accentColor : AppTheme.Colors.secondaryText)
            .padding(.horizontal, AppTheme.Spacing.small)
            .padding(.vertical, AppTheme.Spacing.xSmall)
            .background(
                AppTheme.Colors.elevatedBackground,
                in: Capsule()
            )
    }
}

#Preview {
    NavigationStack {
        PlacesListView(trip: TripModulePreviewData.trip)
    }
    .modelContainer(TripModulePreviewData.container)
}
