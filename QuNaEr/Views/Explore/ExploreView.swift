import CoreLocation
import MapKit
import SwiftData
import SwiftUI

enum ExploreMode: String, CaseIterable, Identifiable {
    case nearby
    case landscape
    case portrait

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .nearby:
            "吃玩"
        case .landscape:
            "风光机位"
        case .portrait:
            "人像机位"
        }
    }

    var systemImage: String {
        switch self {
        case .nearby:
            "fork.knife"
        case .landscape:
            "mountain.2.fill"
        case .portrait:
            "person.crop.rectangle.fill"
        }
    }

    var tintColor: Color {
        switch self {
        case .nearby:
            BrandColor.primaryBlue
        case .landscape:
            BrandColor.landscapeTeal
        case .portrait:
            BrandColor.portraitCoral
        }
    }
}

private enum NearbySubFilter: String, CaseIterable, Identifiable {
    case attraction = "景点"
    case restaurant = "美食"
    case cafe = "咖啡"

    var id: String { rawValue }

    var queries: [String] {
        switch self {
        case .attraction:
            ["tourist attraction", "scenic lookout", "national park", "botanic garden", "museum", "art gallery", "beach"]
        case .restaurant:
            ["restaurant", "brunch", "asian restaurant", "steakhouse", "bakery"]
        case .cafe:
            ["cafe", "coffee", "dessert"]
        }
    }

    var placeCategory: TripPlaceCategory {
        switch self {
        case .attraction:
            .attraction
        case .restaurant, .cafe:
            .restaurant
        }
    }
}

struct ExploreView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Trip.startDate, order: .reverse) private var trips: [Trip]
    @Query(sort: \PhotoSpot.createdAt, order: .reverse) private var savedSpots: [PhotoSpot]

    @StateObject private var locationService = LocationService()
    @State private var mode: ExploreMode = .nearby
    @State private var nearbyFilter: NearbySubFilter = .attraction
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var visibleRegion: MKCoordinateRegion?
    @State private var lastSearchedRegion: MKCoordinateRegion?
    @State private var showSearchThisAreaButton = false

    @State private var isLoading = false
    @State private var statusBanner: String?
    @State private var showingRadarSheet = false
    @State private var showingVoiceSheet = false
    @State private var showingImportSpot = false
    @State private var showingFramingCoach = false
    @State private var liveWeather: LiveWeatherSnapshot?

    @State private var nearbyPlaces: [NearbyPlaceItem] = []
    @State private var photoCandidates: [PhotoSpotCandidate] = []

    @State private var selectedPhotoCandidate: PhotoSpotCandidate?
    @State private var selectedNearbyPlace: NearbyPlaceItem?
    @State private var selectedSavedSpot: PhotoSpot?
    @State private var expandedDetailTarget: ExploreDetailTarget?
    @State private var toastMessage: String?

    @State private var cachedSolarSnapshot: SolarSnapshot?
    @State private var cachedRadarRecommendation: ContextRadarRecommendation?
    @State private var hasStartedInitialLoad = false
    @State private var activeSearchTask: Task<Void, Never>?

    private var activeCoordinate: CLLocationCoordinate2D? {
        locationService.currentLocation?.coordinate
    }

    private var solarSnapshot: SolarSnapshot? {
        cachedSolarSnapshot
    }

    private var radarRecommendation: ContextRadarRecommendation? {
        cachedRadarRecommendation
    }

    private func recomputeRadarContext() {
        guard let loc = locationService.currentLocation else {
            cachedSolarSnapshot = nil
            cachedRadarRecommendation = nil
            return
        }
        let solar = SolarCalculator.snapshot(for: loc.coordinate)
        cachedSolarSnapshot = solar
        cachedRadarRecommendation = ContextRadarService.buildRecommendation(
            userLocation: loc,
            solar: solar,
            weather: liveWeather,
            nearbyPlaces: nearbyPlaces,
            photoCandidates: photoCandidates
        )
    }

    private var filteredSavedSpots: [PhotoSpot] {
        switch mode {
        case .nearby:
            return []
        case .landscape:
            return savedSpots.filter { $0.mode == .landscape || $0.mode == .both }
        case .portrait:
            return savedSpots.filter { $0.mode == .portrait || $0.mode == .both }
        }
    }

    private var activeTrip: Trip? {
        trips.first
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                mapLayer
                    .ignoresSafeArea(edges: .bottom)

                VStack(spacing: AppTheme.Spacing.xSmall) {
                    solarStatusBar
                    modeSwitcherBar
                    if mode == .nearby {
                        nearbySubFilterBar
                    }

                    HStack(spacing: 8) {
                        if let statusBanner {
                            Text(statusBanner)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .glassCard(cornerRadius: 999)
                        }

                        if showSearchThisAreaButton {
                            Button {
                                showSearchThisAreaButton = false
                                triggerModeSearch(useVisibleRegion: true)
                            } label: {
                                Label("搜此区域", systemImage: "magnifyingglass")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(mode.tintColor, in: Capsule())
                                    .shadow(radius: 4)
                            }
                            .buttonStyle(.plain)
                            .transition(.scale.combined(with: .opacity))
                        }
                    }

                    Spacer()
                    HStack {
                        Spacer()
                        Button {
                            showingVoiceSheet = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "mic.fill")
                                    .font(.subheadline.weight(.bold))
                                Text("语音速记")
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(BrandColor.heroGradient, in: Capsule())
                            .shadow(color: .black.opacity(0.22), radius: 8, x: 0, y: 4)
                        }
                        .buttonStyle(.plain)
                        .opacity(expandedDetailTarget == nil ? 1.0 : 0.0)
                        .allowsHitTesting(expandedDetailTarget == nil)
                        .accessibilityLabel("打开语音与自然语言速记助手")
                    }
                    bottomCarousel
                        .scaleEffect(expandedDetailTarget == nil ? 1.0 : 0.94)
                        .offset(y: expandedDetailTarget == nil ? 0 : 96)
                        .opacity(expandedDetailTarget == nil ? 1.0 : 0.0)
                        .allowsHitTesting(expandedDetailTarget == nil)
                        .animation(.spring(response: 0.36, dampingFraction: 0.84), value: expandedDetailTarget?.id)
                }
                .padding(.top, AppTheme.Spacing.xSmall)
                .padding(.horizontal, AppTheme.Spacing.medium)
                .padding(.bottom, AppTheme.Spacing.small)
            }
            .navigationTitle("探索")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showingFramingCoach = true
                    } label: {
                        Image(systemName: "viewfinder")
                    }
                    .accessibilityLabel("打开取景小助手")

                    Button {
                        showingImportSpot = true
                    } label: {
                        Image(systemName: "photo.badge.plus")
                    }
                    .accessibilityLabel("导入私人机位")
                }

                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSearchThisAreaButton = false
                        triggerFullRefresh(recenter: true)
                    } label: {
                        if isLoading {
                            ProgressView()
                        } else {
                            Image(systemName: "location.fill")
                        }
                    }
                    .accessibilityLabel("重新定位并刷新")
                }
            }
            .sheet(isPresented: $showingRadarSheet) {
                if let rec = radarRecommendation {
                    ContextRadarSheet(
                        recommendation: rec,
                        onApplyMode: { newMode in
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                mode = newMode
                            }
                        },
                        onNavigateStop: { stop in
                            openInAppleMaps(name: stop.name, coordinate: stop.coordinate)
                        }
                    )
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
            }
            .sheet(isPresented: $showingVoiceSheet) {
                QuickVoiceAssistantSheet(
                    onSwitchExplore: { targetMode, subFilterName in
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            mode = targetMode
                            if let subFilterName, let matched = NearbySubFilter(rawValue: subFilterName) {
                                nearbyFilter = matched
                            }
                        }
                    },
                    onOpenRadar: {
                        showingRadarSheet = true
                    },
                    onActionFeedback: { msg in
                        showToast(msg)
                    }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showingImportSpot) {
                PhotoSpotImportView(defaultCoordinate: activeCoordinate)
            }
            .sheet(isPresented: $showingFramingCoach) {
                FramingCoachView(
                    initialMode: mode == .portrait ? .portrait : .landscape,
                    currentLocation: locationService.currentLocation,
                    solarSnapshot: cachedSolarSnapshot,
                    liveWeather: liveWeather
                )
            }
            .sheet(item: $expandedDetailTarget) { target in
                ExploreSpotDetailSheet(
                    target: target,
                    userLocation: locationService.currentLocation,
                    hasActiveTrip: activeTrip != nil,
                    onNavigate: { name, coord in
                        openInAppleMaps(name: name, coordinate: coord)
                    },
                    onAddNearbyToTrip: { item in
                        addNearbyToTrip(item)
                    },
                    onSavePhotoCandidate: { spot in
                        savePhotoCandidateToLibrary(spot)
                    },
                    onToggleSavedSpotStatus: { spot in
                        toggleSavedSpotStatus(spot)
                    }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(28)
            }
            .overlay(alignment: .bottom) {
                if let toastMessage {
                    Text(toastMessage)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.black.opacity(0.82), in: Capsule())
                        .padding(.bottom, 180)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .onAppear {
                locationService.requestPermissionAndStart()
                guard !hasStartedInitialLoad else { return }
                hasStartedInitialLoad = true
                triggerFullRefresh(recenter: true)
            }
            .onDisappear {
                activeSearchTask?.cancel()
            }
            .onChange(of: locationService.currentLocation) { _, newLoc in
                guard newLoc != nil else { return }
                recomputeRadarContext()
                if nearbyPlaces.isEmpty && photoCandidates.isEmpty && !isLoading {
                    triggerFullRefresh(recenter: true)
                }
            }
            .onChange(of: mode) { _, _ in
                selectedNearbyPlace = nil
                selectedPhotoCandidate = nil
                selectedSavedSpot = nil
                expandedDetailTarget = nil
                showSearchThisAreaButton = false
                triggerModeSearch(useVisibleRegion: visibleRegion != nil)
            }
            .onChange(of: nearbyFilter) { _, _ in
                if mode == .nearby {
                    triggerModeSearch(useVisibleRegion: visibleRegion != nil)
                }
            }
        }
    }

    private var mapLayer: some View {
        Map(position: $cameraPosition) {
            UserAnnotation()

            if mode == .nearby {
                ForEach(nearbyPlaces) { item in
                    let isSelected = selectedNearbyPlace?.id == item.id
                    Annotation(item.name, coordinate: item.coordinate) {
                        Button {
                            openDetail(.nearby(item))
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(isSelected ? BrandColor.primaryBlue : BrandColor.primaryBlue.opacity(0.92))
                                    .frame(width: isSelected ? 38 : 30, height: isSelected ? 38 : 30)
                                    .overlay(Circle().stroke(.white, lineWidth: isSelected ? 2.5 : 1.5))
                                Image(systemName: item.category.iconName)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                ForEach(photoCandidates) { spot in
                    let isSelected = selectedPhotoCandidate?.id == spot.id
                    Annotation(spot.title, coordinate: spot.coordinate) {
                        Button {
                            openDetail(.photoCandidate(spot))
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(isSelected ? mode.tintColor : mode.tintColor.opacity(0.92))
                                    .frame(width: isSelected ? 38 : 30, height: isSelected ? 38 : 30)
                                    .overlay(Circle().stroke(.white, lineWidth: isSelected ? 2.5 : 1.5))
                                Image(systemName: spot.mode.systemImage)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                ForEach(filteredSavedSpots) { spot in
                    let isSelected = selectedSavedSpot?.id == spot.id
                    Annotation(spot.name, coordinate: spot.coordinate) {
                        Button {
                            openDetail(.savedSpot(spot))
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(BrandColor.goldenAmber)
                                    .frame(width: isSelected ? 36 : 28, height: isSelected ? 36 : 28)
                                    .overlay(Circle().stroke(.white, lineWidth: isSelected ? 2.5 : 1.5))
                                Image(systemName: "star.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            let newRegion = context.region
            visibleRegion = newRegion
            if let last = lastSearchedRegion, shouldOfferAreaSearch(old: last, new: newRegion) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    showSearchThisAreaButton = true
                }
            }
        }
        .mapControls {
            MapUserLocationButton()
            MapCompass()
            MapScaleView()
        }
    }

    private func shouldOfferAreaSearch(old: MKCoordinateRegion, new: MKCoordinateRegion) -> Bool {
        let oldLoc = CLLocation(latitude: old.center.latitude, longitude: old.center.longitude)
        let newLoc = CLLocation(latitude: new.center.latitude, longitude: new.center.longitude)
        let movedMeters = oldLoc.distance(from: newLoc)
        let spanRatio = max(new.span.latitudeDelta / max(old.span.latitudeDelta, 0.0001),
                            old.span.latitudeDelta / max(new.span.latitudeDelta, 0.0001))
        let threshold = max(3_000.0, old.span.latitudeDelta * 111_000.0 * 0.35)
        return movedMeters > threshold || spanRatio > 1.8
    }

    private var solarStatusBar: some View {
        Button {
            if radarRecommendation != nil {
                showingRadarSheet = true
            }
        } label: {
            HStack(spacing: AppTheme.Spacing.small) {
                if let snapshot = solarSnapshot {
                    Image(systemName: liveWeather?.systemImage ?? snapshot.phase.systemImage)
                        .font(.title3)
                        .foregroundStyle(phaseTint(snapshot.phase))

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            if let weather = liveWeather {
                                Text("\(Int(weather.temperatureC.rounded()))°C \(weather.conditionTitle)")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.primary)
                                Text("·")
                                    .foregroundStyle(.secondary)
                            }
                            Text(radarRecommendation?.headline ?? "\(snapshot.phase.rawValue) · 太阳\(snapshot.compassDirection)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }

                        Text(radarRecommendation?.summary ?? snapshot.nextHighlightLabel ?? snapshot.phase.shootingTip)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                } else {
                    Image(systemName: "location.slash")
                        .foregroundStyle(.secondary)
                    Text(locationService.isDeniedOrRestricted ? "请在设置中开启定位权限" : "正在获取当前 GPS 位置与光线信息…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassCard(cornerRadius: AppTheme.Radius.large)
        }
        .buttonStyle(.plain)
    }

    private var modeSwitcherBar: some View {
        HStack(spacing: 6) {
            ForEach(ExploreMode.allCases) { item in
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                        mode = item
                    }
                } label: {
                    Label(item.displayName, systemImage: item.systemImage)
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .foregroundStyle(mode == item ? .white : .primary)
                        .background(
                            mode == item ? item.tintColor : .clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .glassCard(cornerRadius: 999)
    }

    private var nearbySubFilterBar: some View {
        HStack(spacing: 8) {
            ForEach(NearbySubFilter.allCases) { filter in
                Button {
                    nearbyFilter = filter
                } label: {
                    Text(filter.rawValue)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .foregroundStyle(nearbyFilter == filter ? .white : .primary)
                        .background(
                            nearbyFilter == filter ? BrandColor.primaryBlue : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .glassCard(cornerRadius: 999)
    }

    @ViewBuilder
    private var bottomCarousel: some View {
        if mode == .nearby {
            if !nearbyPlaces.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: AppTheme.Spacing.small) {
                        ForEach(nearbyPlaces.prefix(25)) { item in
                            NearbyPlaceCard(
                                item: item,
                                isSelected: selectedNearbyPlace?.id == item.id,
                                hasActiveTrip: activeTrip != nil,
                                onExpand: { openDetail(.nearby(item)) },
                                onNavigate: { openInAppleMaps(name: item.name, coordinate: item.coordinate) },
                                onAddToTrip: { addNearbyToTrip(item) }
                            )
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollClipDisabled()
                .frame(height: 116)
            }
        } else {
            if !photoCandidates.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: AppTheme.Spacing.small) {
                        ForEach(photoCandidates.prefix(25)) { spot in
                            PhotoSpotCandidateCard(
                                spot: spot,
                                isSelected: selectedPhotoCandidate?.id == spot.id,
                                accentColor: mode.tintColor,
                                onExpand: { openDetail(.photoCandidate(spot)) },
                                onNavigate: { openInAppleMaps(name: spot.title, coordinate: spot.coordinate) },
                                onSaveSpot: { savePhotoCandidateToLibrary(spot) }
                            )
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollClipDisabled()
                .frame(height: 112)
            }
        }
    }

    private func openDetail(_ target: ExploreDetailTarget) {
        switch target {
        case .nearby(let item):
            selectedNearbyPlace = item
            selectedPhotoCandidate = nil
            selectedSavedSpot = nil
        case .photoCandidate(let spot):
            selectedPhotoCandidate = spot
            selectedNearbyPlace = nil
            selectedSavedSpot = nil
        case .savedSpot(let spot):
            selectedSavedSpot = spot
            selectedPhotoCandidate = nil
            selectedNearbyPlace = nil
        }

        focus(on: target.coordinate)
        withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
            expandedDetailTarget = target
        }
    }

    private func toggleSavedSpotStatus(_ spot: PhotoSpot) {
        spot.status = (spot.status == .wantToGo) ? .shot : .wantToGo
        spot.updatedAt = .now
        try? modelContext.save()
        showToast(spot.status == .shot ? "已标记为「已拍」" : "已标记为「想去」")
    }

    private func phaseTint(_ phase: LightPhase) -> Color {
        switch phase {
        case .morningGoldenHour, .eveningGoldenHour:
            BrandColor.goldenAmber
        case .morningBlueHour, .eveningBlueHour, .night:
            BrandColor.twilightIndigo
        case .daylight:
            BrandColor.primaryBlue
        }
    }

    private func focus(on coordinate: CLLocationCoordinate2D) {
        withAnimation(.easeInOut(duration: 0.3)) {
            cameraPosition = .region(
                MKCoordinateRegion(
                    center: coordinate,
                    latitudinalMeters: 1200,
                    longitudinalMeters: 1200
                )
            )
        }
    }

    private func triggerFullRefresh(recenter: Bool) {
        activeSearchTask?.cancel()
        activeSearchTask = Task {
            await refreshAll(recenter: recenter)
        }
    }

    private func triggerModeSearch(useVisibleRegion: Bool) {
        activeSearchTask?.cancel()
        activeSearchTask = Task {
            await refreshCurrentMode(useVisibleRegion: useVisibleRegion)
        }
    }

    private func refreshAll(recenter: Bool) async {
        guard let location = await locationService.requestOneTimeLocation() else {
            return
        }
        guard !Task.isCancelled else { return }
        recomputeRadarContext()
        if recenter {
            let initialRegion = MKCoordinateRegion(
                center: location.coordinate,
                latitudinalMeters: 8_000,
                longitudinalMeters: 8_000
            )
            visibleRegion = initialRegion
            lastSearchedRegion = initialRegion
            showSearchThisAreaButton = false
            withAnimation(.easeInOut(duration: 0.35)) {
                cameraPosition = .region(initialRegion)
            }
        }
        async let weatherTask: Void = {
            if let fetched = try? await WeatherService.fetchCurrentWeather(for: location.coordinate) {
                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    self.liveWeather = fetched
                    self.recomputeRadarContext()
                }
            }
        }()
        async let modeTask: Void = refreshCurrentMode(useVisibleRegion: false)
        _ = await (weatherTask, modeTask)
    }

    private func refreshCurrentMode(useVisibleRegion: Bool) async {
        if mode == .nearby {
            await loadNearbyPlaces(useVisibleRegion: useVisibleRegion)
        } else {
            await loadPhotoSpots(useVisibleRegion: useVisibleRegion)
        }
    }

    private func loadNearbyPlaces(useVisibleRegion: Bool) async {
        guard let userCoord = activeCoordinate ?? visibleRegion?.center else { return }
        isLoading = true
        defer { isLoading = false }

        let bounds = NearbyPlaceService.effectiveSearchBounds(
            userLocation: userCoord,
            visibleRegion: useVisibleRegion ? visibleRegion : nil
        )
        lastSearchedRegion = visibleRegion ?? MKCoordinateRegion(
            center: bounds.center,
            latitudinalMeters: 8_000,
            longitudinalMeters: 8_000
        )
        showSearchThisAreaButton = false

        let items = await NearbyPlaceService.searchNearbyCategory(
            queries: nearbyFilter.queries,
            category: nearbyFilter.placeCategory,
            center: bounds.center,
            userLocation: activeCoordinate,
            searchRadiusMeters: bounds.searchRadius,
            hardMaxDistanceMeters: bounds.hardMaxDistance
        )

        guard !Task.isCancelled else { return }
        nearbyPlaces = items
        recomputeRadarContext()
        let scopeText = bounds.isWideRegion ? "当前视野" : "\(Int(bounds.hardMaxDistance / 1000))km内"
        statusBanner = items.isEmpty ? "\(scopeText)暂未找到匹配地点" : "\(items.count) 个\(nearbyFilter.rawValue) · \(scopeText)"
    }

    private func loadPhotoSpots(useVisibleRegion: Bool) async {
        guard let userCoord = activeCoordinate ?? visibleRegion?.center else { return }
        isLoading = true
        defer { isLoading = false }

        let bounds = NearbyPlaceService.effectiveSearchBounds(
            userLocation: userCoord,
            visibleRegion: useVisibleRegion ? visibleRegion : nil
        )
        lastSearchedRegion = visibleRegion ?? MKCoordinateRegion(
            center: bounds.center,
            latitudinalMeters: 8_000,
            longitudinalMeters: 8_000
        )
        showSearchThisAreaButton = false

        let targetMode: PhotoSpotMode = (mode == .portrait) ? .portrait : .landscape
        let spots = await NearbyPlaceService.searchPhotoSpots(
            mode: targetMode,
            center: bounds.center,
            userLocation: activeCoordinate,
            searchRadiusMeters: bounds.searchRadius,
            hardMaxDistanceMeters: bounds.hardMaxDistance,
            isWideRegion: bounds.isWideRegion
        )

        guard !Task.isCancelled else { return }
        photoCandidates = spots
        recomputeRadarContext()
        let scopeText = bounds.isWideRegion ? "当前视野" : "\(Int(bounds.hardMaxDistance / 1000))km内"
        statusBanner = spots.isEmpty ? "\(scopeText)暂未找到\(mode.displayName)" : "\(spots.count) 个\(mode.displayName) · \(scopeText)"
    }

    private func openInAppleMaps(name: String, coordinate: CLLocationCoordinate2D) {
        MapNavigationService.navigate(name: name, coordinate: coordinate, mode: .driving)
    }

    private func addNearbyToTrip(_ item: NearbyPlaceItem) {
        guard let trip = activeTrip else {
            showToast("请先在「旅行」中创建一个行程")
            return
        }
        let place = TripPlace(
            name: item.name,
            category: item.category,
            address: item.address,
            latitude: item.latitude,
            longitude: item.longitude,
            sourceProvider: "MapKit",
            coordinateSource: "GPS nearby"
        )
        trip.places.append(place)
        trip.updatedAt = .now
        do {
            try modelContext.save()
            showToast("已加入「\(trip.name)」")
        } catch {
            showToast("保存失败，请重试")
        }
    }

    private func savePhotoCandidateToLibrary(_ candidate: PhotoSpotCandidate) {
        let spot = PhotoSpot(
            name: candidate.title,
            mode: candidate.mode,
            status: .wantToGo,
            latitude: candidate.latitude,
            longitude: candidate.longitude,
            address: candidate.subtitle,
            bestLightHint: candidate.shootingTip,
            notes: candidate.description ?? "",
            thumbnailURL: candidate.thumbnailURL,
            sourceURL: candidate.pageURL,
            sourceProvider: candidate.sourceProvider,
            tripID: activeTrip?.id
        )
        modelContext.insert(spot)
        do {
            try modelContext.save()
            showToast("已收藏到「机位」库")
        } catch {
            showToast("收藏失败，请重试")
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toastMessage = text }
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            await MainActor.run {
                withAnimation {
                    if toastMessage == text {
                        toastMessage = nil
                    }
                }
            }
        }
    }
}

private struct NearbyPlaceCard: View {
    let item: NearbyPlaceItem
    let isSelected: Bool
    let hasActiveTrip: Bool
    let onExpand: () -> Void
    let onNavigate: () -> Void
    let onAddToTrip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(item.name)
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                Spacer()
                if let distance = item.formattedDistance {
                    Text(distance)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(BrandColor.primaryBlue)
                }
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            Text(item.address.isEmpty ? item.category.displayName : item.address)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            HStack(spacing: 8) {
                Button(action: onNavigate) {
                    Label("导航", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button(action: onAddToTrip) {
                    Label(hasActiveTrip ? "加行程" : "建行程", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(12)
        .frame(width: 248)
        .glassCard(cornerRadius: AppTheme.Radius.large)
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: AppTheme.Radius.large, style: .continuous)
                    .stroke(BrandColor.primaryBlue, lineWidth: 1.5)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: AppTheme.Radius.large, style: .continuous))
        .onTapGesture(perform: onExpand)
    }
}

private struct PhotoSpotCandidateCard: View {
    let spot: PhotoSpotCandidate
    let isSelected: Bool
    let accentColor: Color
    let onExpand: () -> Void
    let onNavigate: () -> Void
    let onSaveSpot: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            if let urlStr = spot.thumbnailURL, let url = URL(string: urlStr) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    default:
                        fallbackBadge
                    }
                }
                .frame(width: 72, height: 82)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                fallbackBadge
                    .frame(width: 56, height: 82)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Text(spot.title)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                HStack(spacing: 6) {
                    Label(spot.mode.displayName, systemImage: spot.mode.systemImage)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(accentColor)
                    if let dist = spot.formattedDistance {
                        Text(dist)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }

                Text(spot.shootingTip)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Button(action: onNavigate) {
                        Label("导航", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accentColor)
                    .controlSize(.mini)

                    Button(action: onSaveSpot) {
                        Label("收藏", systemImage: "bookmark")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .frame(width: 280)
        .glassCard(cornerRadius: AppTheme.Radius.large)
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: AppTheme.Radius.large, style: .continuous)
                    .stroke(accentColor, lineWidth: 1.5)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: AppTheme.Radius.large, style: .continuous))
        .onTapGesture(perform: onExpand)
    }

    private var fallbackBadge: some View {
        ZStack {
            accentColor.opacity(0.16)
            Image(systemName: spot.mode.systemImage)
                .font(.title3)
                .foregroundStyle(accentColor)
        }
    }
}

private struct SolarDetailSheet: View {
    let snapshot: SolarSnapshot
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("当前光线") {
                    HStack {
                        Label(snapshot.phase.rawValue, systemImage: snapshot.phase.systemImage)
                            .font(.headline)
                        Spacer()
                        Text("高度 \(String(format: "%.1f°", snapshot.elevationDegrees))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    LabeledContent("太阳方位", value: "\(snapshot.compassDirection) (\(Int(snapshot.azimuthDegrees.rounded()))°)")
                    Text(snapshot.phase.shootingTip)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("今日黄金与蓝调时刻") {
                    if let morningBlue = snapshot.morningBlueStart {
                        LabeledContent("清晨蓝调开始", value: timeString(morningBlue))
                    }
                    if let sunrise = snapshot.sunrise {
                        LabeledContent("日出", value: timeString(sunrise))
                    }
                    if let morningGoldenEnd = snapshot.morningGoldenEnd {
                        LabeledContent("清晨黄金结束", value: timeString(morningGoldenEnd))
                    }
                    if let eveningGoldenStart = snapshot.eveningGoldenStart {
                        LabeledContent("傍晚黄金开始", value: timeString(eveningGoldenStart))
                    }
                    if let sunset = snapshot.sunset {
                        LabeledContent("日落", value: timeString(sunset))
                    }
                    if let eveningBlueEnd = snapshot.eveningBlueEnd {
                        LabeledContent("傍晚蓝调结束", value: timeString(eveningBlueEnd))
                    }
                }
            }
            .navigationTitle("太阳轨迹与光线")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func timeString(_ date: Date) -> String {
        AppTheme.DateFormats.string(date, format: AppTheme.DateFormats.timeOnly)
    }
}
