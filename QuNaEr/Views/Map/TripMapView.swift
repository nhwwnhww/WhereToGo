import MapKit
import SwiftUI

struct TripMapView: View {
    @State private var cameraPosition: MapCameraPosition
    @State private var selectedPlaceID: UUID?

    let trip: Trip

    init(trip: Trip) {
        self.trip = trip

        if let firstPlace = Self.mappedPlaces(in: trip).first {
            _cameraPosition = State(initialValue: .region(Self.mapRegion(for: firstPlace.coordinate)))
            _selectedPlaceID = State(initialValue: firstPlace.id)
        } else {
            _cameraPosition = State(initialValue: .automatic)
            _selectedPlaceID = State(initialValue: nil)
        }
    }

    var body: some View {
        Group {
            if mappedPlaces.isEmpty {
                EmptyStateView(
                    title: "还没有带坐标的地点",
                    message: "无坐标地点会保留在地点列表中，地图页只显示带有效坐标的地点。",
                    systemImage: "map"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, AppTheme.Spacing.medium)
            } else {
                mapContent
            }
        }
        .navigationTitle("地图")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppTheme.Colors.screenBackground)
    }

    private var mapContent: some View {
        Map(position: $cameraPosition, selection: $selectedPlaceID) {
            ForEach(mappedPlaces) { mapPlace in
                Marker(
                    mapPlace.displayName,
                    systemImage: mapPlace.place.category.mapSymbolName,
                    coordinate: mapPlace.coordinate
                )
                .tag(mapPlace.id)
            }
        }
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .safeAreaInset(edge: .bottom) {
            bottomPanel
        }
        .onAppear {
            ensureSelectedPlace()
        }
        .onChange(of: mappedPlaceIDs) { _, _ in
            ensureSelectedPlace()
        }
    }

    private var bottomPanel: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
            if let selectedPlace {
                SelectedMapPlaceCard(
                    mapPlace: selectedPlace,
                    onNavigate: {
                        openInAppleMaps(mapPlace: selectedPlace)
                    }
                )
                .padding(.horizontal, AppTheme.Spacing.medium)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppTheme.Spacing.small) {
                    ForEach(mappedPlaces) { mapPlace in
                        TripMapPlaceCard(
                            mapPlace: mapPlace,
                            isSelected: mapPlace.id == selectedPlaceID,
                            onFocus: {
                                focus(on: mapPlace)
                            },
                            onNavigate: {
                                openInAppleMaps(mapPlace: mapPlace)
                            }
                        )
                    }
                }
                .padding(.horizontal, AppTheme.Spacing.medium)
            }
        }
        .padding(.vertical, AppTheme.Spacing.small)
        .background(.regularMaterial)
    }

    private var mappedPlaces: [TripMapPlace] {
        Self.mappedPlaces(in: trip)
    }

    private var mappedPlaceIDs: [UUID] {
        mappedPlaces.map(\.id)
    }

    private var selectedPlace: TripMapPlace? {
        guard let selectedPlaceID else {
            return nil
        }

        return mappedPlaces.first { $0.id == selectedPlaceID }
    }

    private func ensureSelectedPlace() {
        guard !mappedPlaces.isEmpty else {
            selectedPlaceID = nil
            return
        }

        if let selectedPlaceID, mappedPlaces.contains(where: { $0.id == selectedPlaceID }) {
            return
        }

        if let firstPlace = mappedPlaces.first {
            focus(on: firstPlace)
        }
    }

    private func focus(on mapPlace: TripMapPlace) {
        selectedPlaceID = mapPlace.id

        withAnimation(.easeInOut(duration: 0.25)) {
            cameraPosition = .region(Self.mapRegion(for: mapPlace.coordinate))
        }
    }

    private func openInAppleMaps(mapPlace: TripMapPlace) {
        let placemark = MKPlacemark(coordinate: mapPlace.coordinate)
        let mapItem = MKMapItem(placemark: placemark)
        mapItem.name = mapPlace.place.name.isEmpty ? nil : mapPlace.place.name
        mapItem.openInMaps(
            launchOptions: [
                MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
            ]
        )
    }

    private static func mappedPlaces(in trip: Trip) -> [TripMapPlace] {
        trip.places.compactMap { place in
            guard let coordinate = coordinate(for: place) else {
                return nil
            }

            return TripMapPlace(place: place, coordinate: coordinate)
        }
    }

    private static func coordinate(for place: TripPlace) -> CLLocationCoordinate2D? {
        place.validCoordinate
    }

    private static func mapRegion(for coordinate: CLLocationCoordinate2D) -> MKCoordinateRegion {
        MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 1200,
            longitudinalMeters: 1200
        )
    }
}

private struct TripMapPlace: Identifiable {
    let place: TripPlace
    let coordinate: CLLocationCoordinate2D

    var id: UUID {
        place.id
    }

    var displayName: String {
        place.name.isEmpty ? "地点" : place.name
    }

    var categoryText: String {
        place.category.displayName
    }

    var addressText: String {
        place.address.isEmpty ? "未填写地址" : place.address
    }

    var coordinateText: String {
        String(format: "%.6f, %.6f", coordinate.latitude, coordinate.longitude)
    }
}

private struct SelectedMapPlaceCard: View {
    let mapPlace: TripMapPlace
    let onNavigate: () -> Void

    var body: some View {
        CardContainer(padding: AppTheme.Layout.compactCardPadding) {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                HStack(alignment: .top, spacing: AppTheme.Spacing.small) {
                    VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                        Text(mapPlace.displayName)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(2)

                        Text(mapPlace.categoryText)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                    }

                    Spacer(minLength: AppTheme.Spacing.small)

                    NavigationLink {
                        PlaceDetailView(place: mapPlace.place)
                    } label: {
                        Label("详情", systemImage: "chevron.right")
                            .labelStyle(.iconOnly)
                            .accessibilityTapTarget()
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("查看 \(mapPlace.displayName) 详情")
                }

                Label(mapPlace.addressText, systemImage: "location")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                Button {
                    onNavigate()
                } label: {
                    Label("导航", systemImage: "arrow.triangle.turn.up.right.diamond")
                        .frame(maxWidth: .infinity, minHeight: AppTheme.Layout.minimumTapTarget)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.medium))
                .accessibilityLabel("打开 Apple Maps 导航到 \(mapPlace.displayName)")
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct TripMapPlaceCard: View {
    let mapPlace: TripMapPlace
    let isSelected: Bool
    let onFocus: () -> Void
    let onNavigate: () -> Void

    var body: some View {
        CardContainer(padding: AppTheme.Layout.compactCardPadding) {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                HStack(alignment: .top, spacing: AppTheme.Spacing.small) {
                    Image(systemName: mapPlace.place.category.mapSymbolName)
                        .font(.system(size: AppTheme.IconSize.medium, weight: .semibold))
                        .foregroundStyle(.tint)
                        .frame(width: AppTheme.IconSize.large, height: AppTheme.IconSize.large)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                        Text(mapPlace.displayName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(mapPlace.categoryText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: AppTheme.Spacing.xSmall)
                }

                Text(mapPlace.addressText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: AppTheme.Spacing.xSmall) {
                    Button {
                        onFocus()
                    } label: {
                        Label("定位", systemImage: "scope")
                            .labelStyle(.iconOnly)
                            .accessibilityTapTarget()
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("地图定位到 \(mapPlace.displayName)")

                    Button {
                        onNavigate()
                    } label: {
                        Label("导航", systemImage: "arrow.triangle.turn.up.right.diamond")
                            .labelStyle(.iconOnly)
                            .accessibilityTapTarget()
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("打开 Apple Maps 导航到 \(mapPlace.displayName)")
                }
            }
        }
        .frame(width: 220)
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous)
                    .stroke(.tint, lineWidth: 1.5)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous))
        .onTapGesture {
            onFocus()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(mapPlace.displayName), \(mapPlace.categoryText), \(mapPlace.addressText), \(mapPlace.coordinateText)")
        .accessibilityAction(named: "定位") {
            onFocus()
        }
        .accessibilityAction(named: "导航") {
            onNavigate()
        }
    }
}

private extension TripPlaceCategory {
    var mapSymbolName: String {
        switch self {
        case .attraction:
            "camera.fill"
        case .restaurant:
            "fork.knife"
        case .hotel:
            "bed.double.fill"
        case .transport:
            "tram.fill"
        case .shopping:
            "bag.fill"
        case .other:
            "mappin"
        }
    }
}

#Preview {
    NavigationStack {
        TripMapView(trip: TripModulePreviewData.trip)
    }
    .modelContainer(TripModulePreviewData.container)
}
