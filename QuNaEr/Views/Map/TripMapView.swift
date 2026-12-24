import CoreLocation
import MapKit
import SwiftUI
import UIKit

struct TripMapView: View {
    @AppStorage("qunaer.map.splitRatio") private var savedMapRatio: Double = 0.46
    @AppStorage("qunaer.map.detailHeight") private var savedDetailHeight: Double = 136
    @ObservedObject private var networkMonitor = NetworkMonitor.shared
    @StateObject private var locationService = LocationService()

    @State private var cameraPosition: MapCameraPosition
    @State private var selectedPlaceID: UUID?
    @State private var showRouteLine: Bool = true
    @State private var showOptionalSpots: Bool = true
    @State private var routeLegs: [String: RouteLegSummary] = [:]
    @State private var isCalculatingRoute: Bool = false
    @State private var showOfflineSnapshotSheet: Bool = false
    @State private var hasOverviewSnapshot: Bool = false

    // 主边界（地图 <-> 下方行程区）拖拽状态
    @State private var mapDragDelta: CGFloat = 0
    @State private var isDraggingMapDivider: Bool = false

    // 次边界（当前站点详情 <-> 路线列表区）拖拽状态
    @State private var detailDragDelta: CGFloat = 0
    @State private var isDraggingDetailDivider: Bool = false

    let trip: Trip

    init(trip: Trip) {
        self.trip = trip
        let partition = Self.partitionMappedPlaces(in: trip)
        let primaryStops = partition.routeStops
        if primaryStops.count >= 2 {
            _cameraPosition = State(initialValue: .region(Self.boundingRegion(for: primaryStops.map(\.coordinate))))
            _selectedPlaceID = State(initialValue: primaryStops.first?.id)
        } else if let firstPlace = primaryStops.first ?? partition.optionalSpots.first {
            _cameraPosition = State(initialValue: .region(Self.focusRegion(for: firstPlace.coordinate)))
            _selectedPlaceID = State(initialValue: firstPlace.id)
        } else {
            _cameraPosition = State(initialValue: .automatic)
            _selectedPlaceID = State(initialValue: nil)
        }
    }

    var body: some View {
        Group {
            if allMappedPlaces.isEmpty {
                EmptyStateView(
                    title: "还没有带坐标的地点",
                    message: "无坐标地点会保留在地点列表中，地图页只显示带有效坐标的地点。",
                    systemImage: "map"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, AppTheme.Spacing.medium)
            } else {
                resizableSplitLayout
            }
        }
        .navigationTitle("预计路线")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppTheme.Colors.screenBackground)
    }

    // MARK: - 可自由拖拽调节边界的分屏主容器

    private var resizableSplitLayout: some View {
        GeometryReader { proxy in
            let totalHeight = max(proxy.size.height, 420)
            let primaryDividerHeight: CGFloat = 20
            let usableHeight = max(totalHeight - primaryDividerHeight, 260)

            let minMapHeight = usableHeight * 0.22
            let maxMapHeight = usableHeight * 0.78
            let rawMapHeight = usableHeight * CGFloat(savedMapRatio) + mapDragDelta
            let clampedMapHeight = min(max(rawMapHeight, minMapHeight), maxMapHeight)
            let bottomPanelHeight = max(usableHeight - clampedMapHeight, 120)

            VStack(spacing: 0) {
                // 1) 上半区：地图 + 主干预计路线 + 周边美食/备选点 + 顶部总览浮条
                mapRegionView
                    .frame(height: clampedMapHeight)
                    .clipped()

                // 2) 主拖拽边界：极简横杠，调节地图与下方行程区比例
                primaryResizeHandle(usableHeight: usableHeight)
                    .frame(height: primaryDividerHeight)

                // 3) 下半区：当前站点详情（可二次调高） + 主路线串行列表/时间轴
                bottomResizablePanel(availableHeight: bottomPanelHeight)
                    .frame(height: bottomPanelHeight)
                    .background(AppTheme.Colors.screenBackground)
            }
            .coordinateSpace(name: "tripMapSplitSpace")
        }
        .onAppear {
            ensureSelectedPlace()
            locationService.requestPermissionAndStart()
        }
        .onDisappear {
            locationService.stopUpdating()
        }
        .onChange(of: routeStopIDs) { _, _ in
            ensureSelectedPlace()
        }
        .task(id: routeStopIDs) {
            await calculateDrivingRouteLegs()
        }
        .sheet(isPresented: $showOfflineSnapshotSheet) {
            OfflineMapSnapshotSheet(trip: trip, selectedPlace: selectedPlace)
        }
    }

    // MARK: - 地图与路线渲染

    private var mapRegionView: some View {
        ZStack(alignment: .top) {
            Map(position: $cameraPosition, selection: $selectedPlaceID) {
                // 实时 GPS 卫星蓝点（离线无网状态下同样保持正常定位）
                UserAnnotation()

                // 主干行程驾车路线（仅串联核心主线站点，避免绕行餐饮备选点）
                if showRouteLine, routeStops.count >= 2 {
                    ForEach(0..<(routeStops.count - 1), id: \.self) { idx in
                        let start = routeStops[idx]
                        let end = routeStops[idx + 1]
                        let key = legKey(from: start.id, to: end.id)
                        let isActiveLeg = (selectedPlaceID == start.id || selectedPlaceID == end.id)

                        if let leg = routeLegs[key], let polyline = leg.polyline {
                            MapPolyline(polyline)
                                .stroke(
                                    Color.black.opacity(0.32),
                                    style: StrokeStyle(lineWidth: isActiveLeg ? 8 : 6.5, lineCap: .round, lineJoin: .round)
                                )
                            MapPolyline(polyline)
                                .stroke(
                                    isActiveLeg ? BrandColor.goldenAmber : BrandColor.tiffanyBlue,
                                    style: StrokeStyle(lineWidth: isActiveLeg ? 5 : 4, lineCap: .round, lineJoin: .round)
                                )
                        } else {
                            MapPolyline(coordinates: [start.coordinate, end.coordinate])
                                .stroke(
                                    (isActiveLeg ? BrandColor.goldenAmber : BrandColor.tiffanyBlue).opacity(0.8),
                                    style: StrokeStyle(lineWidth: 3.0, lineCap: .round, dash: [7, 6])
                                )
                        }
                    }
                }

                // 周边美食/购物/备选点（不编入主线序号，保持地图清爽）
                if showOptionalSpots {
                    ForEach(optionalSpots) { spot in
                        Annotation(spot.displayName, coordinate: spot.coordinate, anchor: .bottom) {
                            OptionalSpotPinView(
                                symbolName: spot.place.category.mapSymbolName,
                                isSelected: spot.id == selectedPlaceID
                            )
                            .onTapGesture {
                                focus(on: spot)
                            }
                        }
                        .tag(spot.id)
                    }
                }

                // 主线行程站点（带 1...N 序号）
                ForEach(routeStops) { mapPlace in
                    Annotation(mapPlace.displayName, coordinate: mapPlace.coordinate, anchor: .bottom) {
                        RouteStopPinView(
                            stopIndex: mapPlace.stopIndex ?? 0,
                            symbolName: mapPlace.place.category.mapSymbolName,
                            isSelected: mapPlace.id == selectedPlaceID
                        )
                        .onTapGesture {
                            focus(on: mapPlace)
                        }
                    }
                    .tag(mapPlace.id)
                }
            }
            .mapControls {
                MapUserLocationButton()
                MapCompass()
                MapScaleView()
            }

            // 顶部悬浮预计路线总览条 + 离线 GPS 状态提示
            VStack(spacing: 6) {
                routeSummaryOverlay

                if !networkMonitor.isOnline {
                    HStack(spacing: 8) {
                        Label("离线模式 · GPS 卫星定位正常", systemImage: "location.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(BrandColor.deepGraphite)

                        if hasOverviewSnapshot {
                            Button {
                                showOfflineSnapshotSheet = true
                            } label: {
                                Text("离线快照")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(BrandColor.deepGraphite, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(BrandColor.goldenAmber.opacity(0.92), in: Capsule())
                    .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                }
            }
            .padding(.horizontal, AppTheme.Spacing.small)
            .padding(.top, AppTheme.Spacing.xSmall)
        }
    }

    private var routeSummaryOverlay: some View {
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                if isCalculatingRoute {
                    ProgressView()
                        .scaleEffect(0.75)
                        .tint(BrandColor.tiffanyBlue)
                } else {
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(BrandColor.tiffanyBlue)
                }

                Text(routeSummaryText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if !optionalSpots.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showOptionalSpots.toggle()
                        if !showOptionalSpots,
                           let current = selectedPlace,
                           current.stopIndex == nil {
                            selectedPlaceID = routeStops.first?.id
                        }
                    }
                    triggerLightHaptic()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "fork.knife")
                            .font(.system(size: 10, weight: .bold))
                        Text("\(optionalSpots.count)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                    }
                    .foregroundStyle(showOptionalSpots ? BrandColor.goldenAmber : .secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 5)
                    .background(
                        (showOptionalSpots ? BrandColor.goldenAmber.opacity(0.16) : Color.secondary.opacity(0.12)),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showOptionalSpots ? "隐藏周边推荐点" : "显示周边推荐点")
            }

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showRouteLine.toggle()
                }
                triggerLightHaptic()
            } label: {
                Image(systemName: showRouteLine ? "line.diagonal" : "circle.dotted")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(showRouteLine ? BrandColor.tiffanyBlue : .secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        (showRouteLine ? BrandColor.tiffanyBlue.opacity(0.16) : Color.secondary.opacity(0.12)),
                        in: Capsule()
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showRouteLine ? "隐藏预计路线连线" : "显示预计路线连线")

            Button {
                fitEntireRoute()
                triggerLightHaptic()
            } label: {
                Label("全览", systemImage: "arrow.up.left.and.arrow.down.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BrandColor.tiffanyBlue)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(BrandColor.tiffanyBlue.opacity(0.16), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("缩放地图以全览整条预计路线")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .glassCard(cornerRadius: AppTheme.Radius.medium)
    }

    // MARK: - 主拖拽边界手柄（极简横杠）

    private func primaryResizeHandle(usableHeight: CGFloat) -> some View {
        ZStack {
            Rectangle()
                .fill(AppTheme.Colors.screenBackground)

            Capsule()
                .fill(isDraggingMapDivider ? BrandColor.tiffanyBlue : Color.secondary.opacity(0.45))
                .frame(width: isDraggingMapDivider ? 50 : 38, height: 4.5)
                .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isDraggingMapDivider)
        }
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 2, coordinateSpace: .named("tripMapSplitSpace"))
                .onChanged { value in
                    if !isDraggingMapDivider {
                        isDraggingMapDivider = true
                        triggerLightHaptic()
                    }
                    mapDragDelta = value.translation.height
                }
                .onEnded { value in
                    let finalHeight = usableHeight * CGFloat(savedMapRatio) + value.translation.height
                    let velocityDelta = value.predictedEndTranslation.height - value.translation.height
                    var targetRatio = Double(finalHeight / usableHeight)

                    // 快速轻扫吸附到三档；慢速精准拖拽则停在用户松手位置
                    if abs(velocityDelta) > 120 {
                        if velocityDelta > 0 {
                            targetRatio = targetRatio < 0.45 ? 0.46 : 0.72
                        } else {
                            targetRatio = targetRatio > 0.52 ? 0.46 : 0.26
                        }
                    }

                    targetRatio = min(max(targetRatio, 0.22), 0.78)
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
                        savedMapRatio = targetRatio
                        mapDragDelta = 0
                        isDraggingMapDivider = false
                    }
                    triggerLightHaptic()
                }
        )
        .onTapGesture(count: 2) {
            let nextRatio: Double
            if savedMapRatio > 0.60 {
                nextRatio = 0.26
            } else if savedMapRatio < 0.36 {
                nextRatio = 0.46
            } else {
                nextRatio = 0.72
            }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                savedMapRatio = nextRatio
            }
            triggerLightHaptic()
        }
        .accessibilityLabel("拖动调整地图与行程区大小，双击切换预设比例")
    }

    // MARK: - 下半区（选中卡片 + 次拖拽边界 + 主路线串行列表）

    private func bottomResizablePanel(availableHeight: CGFloat) -> some View {
        let innerDividerHeight: CGFloat = 14
        let hasSelected = selectedPlace != nil
        let minDetail: CGFloat = 62
        let maxDetail: CGFloat = min(204, max(minDetail, availableHeight - 108))
        let rawDetail = CGFloat(savedDetailHeight) + detailDragDelta
        let effectiveDetailHeight = hasSelected ? min(max(rawDetail, minDetail), maxDetail) : 0
        let routeListHeight = max(availableHeight - effectiveDetailHeight - (hasSelected ? innerDividerHeight : 0), 88)
        let useVerticalTimeline = routeListHeight >= 220

        return VStack(spacing: 0) {
            if let selectedPlace {
                SelectedRouteStopCard(
                    mapPlace: selectedPlace,
                    totalStops: routeStops.count,
                    nextLeg: nextLegSummary(for: selectedPlace),
                    isCompact: effectiveDetailHeight < 102,
                    showNotes: effectiveDetailHeight >= 162,
                    onPrevious: stepToPreviousStop,
                    onNext: stepToNextStop,
                    onNavigate: {
                        openNavigation(mapPlace: selectedPlace)
                    }
                )
                .padding(.horizontal, AppTheme.Spacing.medium)
                .padding(.vertical, 4)
                .frame(height: effectiveDetailHeight)
                .clipped()

                // 次拖拽边界：极简横杠，调节选中卡片与下方路线列表的比例
                innerResizeHandle(minDetail: minDetail, maxDetail: maxDetail)
                    .frame(height: innerDividerHeight)
            }

            // 路线串行列表：高度宽裕时自动切为纵向预计路线时间轴，高度紧凑时切为横向连线卡片条
            if useVerticalTimeline {
                verticalRouteTimeline
                    .frame(height: routeListHeight)
            } else {
                horizontalConnectedRouteStrip
                    .frame(height: routeListHeight)
            }
        }
    }

    private func innerResizeHandle(minDetail: CGFloat, maxDetail: CGFloat) -> some View {
        ZStack {
            Rectangle()
                .fill(AppTheme.Colors.screenBackground)

            Capsule()
                .fill(isDraggingDetailDivider ? BrandColor.tiffanyBlue : Color.secondary.opacity(0.32))
                .frame(width: isDraggingDetailDivider ? 38 : 26, height: 3.5)
                .animation(.spring(response: 0.22, dampingFraction: 0.8), value: isDraggingDetailDivider)
        }
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 2, coordinateSpace: .named("tripMapSplitSpace"))
                .onChanged { value in
                    if !isDraggingDetailDivider {
                        isDraggingDetailDivider = true
                    }
                    detailDragDelta = value.translation.height
                }
                .onEnded { value in
                    let finalHeight = min(max(CGFloat(savedDetailHeight) + value.translation.height, minDetail), maxDetail)
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        savedDetailHeight = Double(finalHeight)
                        detailDragDelta = 0
                        isDraggingDetailDivider = false
                    }
                    triggerLightHaptic()
                }
        )
        .onTapGesture(count: 2) {
            let nextHeight: Double = savedDetailHeight < 102 ? 138 : 70
            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                savedDetailHeight = min(max(nextHeight, Double(minDetail)), Double(maxDetail))
            }
            triggerLightHaptic()
        }
        .accessibilityLabel("拖动调整选中站点详情区与路线列表区高度")
    }

    // MARK: - 横向串行路线卡片条（均衡 / 大图模式）

    private var horizontalConnectedRouteStrip: some View {
        ScrollViewReader { scrollProxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(Array(routeStops.enumerated()), id: \.element.id) { idx, mapPlace in
                        TripMapPlaceCard(
                            mapPlace: mapPlace,
                            isSelected: mapPlace.id == selectedPlaceID,
                            onFocus: {
                                focus(on: mapPlace)
                            },
                            onNavigate: {
                                openNavigation(mapPlace: mapPlace)
                            }
                        )
                        .id(mapPlace.id)

                        if idx < routeStops.count - 1 {
                            let nextPlace = routeStops[idx + 1]
                            let leg = routeLegs[legKey(from: mapPlace.id, to: nextPlace.id)]
                            HorizontalRouteConnector(leg: leg, fallbackMeters: directDistance(from: mapPlace.coordinate, to: nextPlace.coordinate))
                        }
                    }
                }
                .padding(.horizontal, AppTheme.Spacing.medium)
                .padding(.top, 2)
                .padding(.bottom, 12)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .onChange(of: selectedPlaceID) { _, newID in
                guard let newID, routeStops.contains(where: { $0.id == newID }) else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    scrollProxy.scrollTo(newID, anchor: .center)
                }
            }
        }
    }

    // MARK: - 纵向预计路线时间轴（列表展开模式）

    private var verticalRouteTimeline: some View {
        ScrollViewReader { scrollProxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(routeStops.enumerated()), id: \.element.id) { idx, mapPlace in
                        let isLast = idx == routeStops.count - 1
                        let nextLeg: RouteLegSummary? = isLast ? nil : routeLegs[legKey(from: mapPlace.id, to: routeStops[idx + 1].id)]
                        let fallbackDist: CLLocationDistance? = isLast ? nil : directDistance(from: mapPlace.coordinate, to: routeStops[idx + 1].coordinate)

                        VerticalRouteTimelineRow(
                            mapPlace: mapPlace,
                            isSelected: mapPlace.id == selectedPlaceID,
                            isLast: isLast,
                            nextLeg: nextLeg,
                            fallbackDistanceMeters: fallbackDist,
                            onFocus: {
                                focus(on: mapPlace)
                            },
                            onNavigate: {
                                openNavigation(mapPlace: mapPlace)
                            }
                        )
                        .id(mapPlace.id)
                    }
                }
                .padding(.horizontal, AppTheme.Spacing.medium)
                .padding(.top, 4)
                .padding(.bottom, 76)
            }
            .onChange(of: selectedPlaceID) { _, newID in
                guard let newID, routeStops.contains(where: { $0.id == newID }) else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    scrollProxy.scrollTo(newID, anchor: .center)
                }
            }
        }
    }

    // MARK: - 数据与路线计算

    private var partitionedPlaces: (routeStops: [TripMapPlace], optionalSpots: [TripMapPlace]) {
        Self.partitionMappedPlaces(in: trip)
    }

    private var routeStops: [TripMapPlace] {
        partitionedPlaces.routeStops
    }

    private var optionalSpots: [TripMapPlace] {
        partitionedPlaces.optionalSpots
    }

    private var allMappedPlaces: [TripMapPlace] {
        routeStops + optionalSpots
    }

    private var routeStopIDs: [UUID] {
        routeStops.map(\.id)
    }

    private var selectedPlace: TripMapPlace? {
        guard let selectedPlaceID else { return nil }
        return allMappedPlaces.first { $0.id == selectedPlaceID }
    }

    private var routeSummaryText: String {
        let count = routeStops.count
        guard count >= 2 else {
            return "主线 \(count) 站"
        }

        var totalMeters: CLLocationDistance = 0
        var totalSeconds: TimeInterval = 0
        var hasDrivingTime = false

        for idx in 0..<(count - 1) {
            let start = routeStops[idx]
            let end = routeStops[idx + 1]
            let key = legKey(from: start.id, to: end.id)
            if let leg = routeLegs[key] {
                totalMeters += leg.distanceMeters
                if let time = leg.expectedTravelTime {
                    totalSeconds += time
                    hasDrivingTime = true
                }
            } else {
                totalMeters += directDistance(from: start.coordinate, to: end.coordinate)
            }
        }

        let kmText = Self.formatDistance(totalMeters)
        if hasDrivingTime, totalSeconds > 60 {
            return "\(count) 站 · \(kmText) · 约 \(Self.formatDuration(totalSeconds))"
        }
        return "\(count) 站 · 直线约 \(kmText)"
    }

    private func nextLegSummary(for place: TripMapPlace) -> (destinationName: String, distanceText: String, durationText: String?)? {
        guard let idx = routeStops.firstIndex(where: { $0.id == place.id }),
              idx + 1 < routeStops.count else {
            return nil
        }
        let next = routeStops[idx + 1]
        let key = legKey(from: place.id, to: next.id)
        if let leg = routeLegs[key] {
            return (
                destinationName: next.displayName,
                distanceText: Self.formatDistance(leg.distanceMeters),
                durationText: leg.expectedTravelTime.map(Self.formatDuration)
            )
        }
        let fallback = directDistance(from: place.coordinate, to: next.coordinate)
        return (
            destinationName: next.displayName,
            distanceText: "约 \(Self.formatDistance(fallback))",
            durationText: nil
        )
    }

    private func legKey(from: UUID, to: UUID) -> String {
        "\(from.uuidString)->\(to.uuidString)"
    }

    private func directDistance(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) -> CLLocationDistance {
        CLLocation(latitude: from.latitude, longitude: from.longitude)
            .distance(from: CLLocation(latitude: to.latitude, longitude: to.longitude))
    }

    private func calculateDrivingRouteLegs() async {
        let places = routeStops
        guard places.count >= 2 else {
            routeLegs = [:]
            isCalculatingRoute = false
            return
        }

        isCalculatingRoute = true
        defer { isCalculatingRoute = false }

        // 主干行程站点一般较少，最多请求 18 段驾车路径，避免触发 Apple MKDirections 限频
        let legCount = min(places.count - 1, 18)

        let overviewKey = "trip_overview_\(trip.id.uuidString)"
        hasOverviewSnapshot = OfflineCacheManager.shared.hasMapSnapshot(key: overviewKey)

        // 1) 优先从异步磁盘/内存离线缓存秒开已保存的真实道路折线与耗时（零主线程阻塞）
        for idx in 0..<legCount {
            let key = legKey(from: places[idx].id, to: places[idx + 1].id)
            if routeLegs[key] == nil, let cached = await OfflineCacheManager.shared.loadRouteLegAsync(key: key) {
                routeLegs[key] = RouteLegSummary(
                    polyline: cached.makePolyline(),
                    distanceMeters: cached.distanceMeters,
                    expectedTravelTime: cached.expectedTravelTime
                )
            }
        }

        // 2) 在线时补算尚未缓存的路段并持久化，供后续离线直接渲染
        for idx in 0..<legCount {
            if Task.isCancelled { return }
            let start = places[idx]
            let end = places[idx + 1]
            let key = legKey(from: start.id, to: end.id)
            if routeLegs[key] != nil { continue }

            if !networkMonitor.isOnline {
                routeLegs[key] = RouteLegSummary(
                    polyline: nil,
                    distanceMeters: directDistance(from: start.coordinate, to: end.coordinate),
                    expectedTravelTime: nil
                )
                continue
            }

            let request = MKDirections.Request()
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: start.coordinate))
            request.destination = MKMapItem(placemark: MKPlacemark(coordinate: end.coordinate))
            request.transportType = .automobile

            do {
                let response = try await MKDirections(request: request).calculate()
                if let route = response.routes.first {
                    routeLegs[key] = RouteLegSummary(
                        polyline: route.polyline,
                        distanceMeters: route.distance,
                        expectedTravelTime: route.expectedTravelTime
                    )
                    let cachedLeg = CachedRouteLeg.from(
                        key: key,
                        polyline: route.polyline,
                        distanceMeters: route.distance,
                        expectedTravelTime: route.expectedTravelTime
                    )
                    OfflineCacheManager.shared.saveRouteLeg(cachedLeg)
                } else {
                    routeLegs[key] = RouteLegSummary(
                        polyline: nil,
                        distanceMeters: directDistance(from: start.coordinate, to: end.coordinate),
                        expectedTravelTime: nil
                    )
                }
            } catch {
                // 离线或跨海轮渡段自动保留直线距离与虚线连线
                routeLegs[key] = RouteLegSummary(
                    polyline: nil,
                    distanceMeters: directDistance(from: start.coordinate, to: end.coordinate),
                    expectedTravelTime: nil
                )
            }
        }

        // 3) 在线且未缓存全览快照时，静默生成一张轻量离线地图快照备用
        if networkMonitor.isOnline,
           OfflineCacheManager.shared.isAutoCacheEnabled,
           !hasOverviewSnapshot {
            let region = Self.boundingRegion(for: places.map(\.coordinate))
            if await OfflineCacheManager.shared.generateAndCacheSnapshot(region: region, key: overviewKey) != nil {
                hasOverviewSnapshot = true
            }
        }
    }

    // MARK: - 交互动作

    private func ensureSelectedPlace() {
        guard !allMappedPlaces.isEmpty else {
            selectedPlaceID = nil
            return
        }
        if let selectedPlaceID, allMappedPlaces.contains(where: { $0.id == selectedPlaceID }) {
            return
        }
        selectedPlaceID = routeStops.first?.id ?? optionalSpots.first?.id
    }

    private func focus(on mapPlace: TripMapPlace) {
        selectedPlaceID = mapPlace.id
        withAnimation(.easeInOut(duration: 0.28)) {
            cameraPosition = .region(Self.focusRegion(for: mapPlace.coordinate))
        }
    }

    private func fitEntireRoute() {
        let coords = (routeStops.isEmpty ? allMappedPlaces : routeStops).map(\.coordinate)
        guard !coords.isEmpty else { return }
        withAnimation(.easeInOut(duration: 0.35)) {
            if coords.count == 1 {
                cameraPosition = .region(Self.focusRegion(for: coords[0]))
            } else {
                cameraPosition = .region(Self.boundingRegion(for: coords))
            }
        }
    }

    private func stepToPreviousStop() {
        guard let selectedPlaceID,
              let idx = routeStops.firstIndex(where: { $0.id == selectedPlaceID }),
              idx > 0 else { return }
        focus(on: routeStops[idx - 1])
        triggerLightHaptic()
    }

    private func stepToNextStop() {
        guard let selectedPlaceID,
              let idx = routeStops.firstIndex(where: { $0.id == selectedPlaceID }),
              idx + 1 < routeStops.count else { return }
        focus(on: routeStops[idx + 1])
        triggerLightHaptic()
    }

    private func openNavigation(mapPlace: TripMapPlace) {
        MapNavigationService.navigate(name: mapPlace.displayName, coordinate: mapPlace.coordinate, mode: .driving)
    }

    private func triggerLightHaptic() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    // MARK: - 静态工具方法

    private static func isCoreRouteCategory(_ category: TripPlaceCategory) -> Bool {
        switch category {
        case .transport, .hotel, .attraction:
            return true
        case .restaurant, .shopping, .other:
            return false
        }
    }

    private static func partitionMappedPlaces(in trip: Trip) -> (routeStops: [TripMapPlace], optionalSpots: [TripMapPlace]) {
        let sorted = trip.places
            .filter { $0.validCoordinate != nil }
            .sorted { lhs, rhs in
                switch (lhs.visitDate, rhs.visitDate) {
                case let (lDate?, rDate?):
                    if lDate != rDate { return lDate < rDate }
                    return lhs.createdAt < rhs.createdAt
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                case (nil, nil):
                    return lhs.createdAt < rhs.createdAt
                }
            }

        let coreRaw = sorted.filter { isCoreRouteCategory($0.category) }
        // 若整个行程没有交通/住宿/景点（例如纯探店行程），则将全部地点作为主线展示
        let routeRaw = coreRaw.isEmpty ? sorted : coreRaw
        let routeIDs = Set(routeRaw.map(\.id))
        let optionalRaw = coreRaw.isEmpty ? [] : sorted.filter { !routeIDs.contains($0.id) }

        let calendar = Calendar.current
        let tripStartDay = calendar.startOfDay(for: trip.startDate)

        func makeBadge(for place: TripPlace) -> String? {
            guard let visitDate = place.visitDate else { return nil }
            let visitDay = calendar.startOfDay(for: visitDate)
            let offset = calendar.dateComponents([.day], from: tripStartDay, to: visitDay).day ?? 0
            let md = visitDate.formatted(.dateTime.month(.twoDigits).day(.twoDigits))
            if offset >= 0 && offset <= 60 {
                return "D\(offset + 1) · \(md)"
            }
            return md
        }

        let routeStops = routeRaw.enumerated().compactMap { index, place -> TripMapPlace? in
            guard let coordinate = place.validCoordinate else { return nil }
            return TripMapPlace(
                place: place,
                coordinate: coordinate,
                stopIndex: index + 1,
                dayBadgeText: makeBadge(for: place)
            )
        }

        let optionalSpots = optionalRaw.compactMap { place -> TripMapPlace? in
            guard let coordinate = place.validCoordinate else { return nil }
            return TripMapPlace(
                place: place,
                coordinate: coordinate,
                stopIndex: nil,
                dayBadgeText: makeBadge(for: place)
            )
        }

        return (routeStops, optionalSpots)
    }

    private static func focusRegion(for coordinate: CLLocationCoordinate2D) -> MKCoordinateRegion {
        MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 2200,
            longitudinalMeters: 2200
        )
    }

    private static func boundingRegion(for coordinates: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        guard let first = coordinates.first else {
            return MKCoordinateRegion()
        }
        var minLat = first.latitude
        var maxLat = first.latitude
        var minLon = first.longitude
        var maxLon = first.longitude

        for coord in coordinates {
            minLat = min(minLat, coord.latitude)
            maxLat = max(maxLat, coord.latitude)
            minLon = min(minLon, coord.longitude)
            maxLon = max(maxLon, coord.longitude)
        }

        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2.0,
            longitude: (minLon + maxLon) / 2.0
        )
        let latDelta = max((maxLat - minLat) * 1.38, 0.04)
        let lonDelta = max((maxLon - minLon) * 1.38, 0.04)
        return MKCoordinateRegion(
            center: center,
            span: MKCoordinateSpan(latitudeDelta: latDelta, longitudeDelta: lonDelta)
        )
    }

    fileprivate static func formatDistance(_ meters: CLLocationDistance) -> String {
        if meters >= 1000 {
            let km = meters / 1000.0
            return km >= 100 ? String(format: "%.0f km", km) : String(format: "%.1f km", km)
        }
        return "\(Int(meters.rounded())) m"
    }

    fileprivate static func formatDuration(_ seconds: TimeInterval) -> String {
        let totalMinutes = max(1, Int((seconds / 60.0).rounded()))
        let hours = totalMinutes / 60
        let mins = totalMinutes % 60
        if hours > 0 {
            return mins > 0 ? "\(hours)小时\(mins)分" : "\(hours)小时"
        }
        return "\(mins)分钟"
    }
}

// MARK: - 数据结构

private struct RouteLegSummary {
    let polyline: MKPolyline?
    let distanceMeters: CLLocationDistance
    let expectedTravelTime: TimeInterval?
}

private struct TripMapPlace: Identifiable {
    let place: TripPlace
    let coordinate: CLLocationCoordinate2D
    let stopIndex: Int?
    let dayBadgeText: String?

    var id: UUID { place.id }
    var displayName: String { place.name.isEmpty ? "地点" : place.name }
    var categoryText: String { place.category.displayName }
    var addressText: String { place.address.isEmpty ? "未填写地址" : place.address }
    var notesText: String { place.notes.trimmingCharacters(in: .whitespacesAndNewlines) }
}

// MARK: - 地图序号路线站点大头针

private struct RouteStopPinView: View {
    let stopIndex: Int
    let symbolName: String
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                if isSelected {
                    Circle()
                        .fill(BrandColor.tiffanyBlue.opacity(0.26))
                        .frame(width: 46, height: 46)
                }

                Circle()
                    .fill(isSelected ? BrandColor.tiffanyBlue : BrandColor.matteCharcoal)
                    .frame(width: isSelected ? 34 : 28, height: isSelected ? 34 : 28)
                    .overlay {
                        Circle()
                            .stroke(isSelected ? Color.white : BrandColor.tiffanyBlue, lineWidth: isSelected ? 2.5 : 1.8)
                    }
                    .shadow(color: .black.opacity(0.3), radius: 4, x: 0, y: 2)

                Text("\(stopIndex)")
                    .font(.system(size: isSelected ? 14 : 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .overlay(alignment: .topTrailing) {
                Image(systemName: symbolName)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(isSelected ? BrandColor.deepGraphite : .white)
                    .padding(3.5)
                    .background(isSelected ? BrandColor.mistMint : BrandColor.tiffanyBlue, in: Circle())
                    .offset(x: 4, y: -3)
            }

            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 8))
                .foregroundStyle(isSelected ? BrandColor.tiffanyBlue : BrandColor.matteCharcoal)
                .offset(y: -2)
        }
        .scaleEffect(isSelected ? 1.08 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.72), value: isSelected)
    }
}

// MARK: - 周边美食/备选点轻量大头针（不占主线序号）

private struct OptionalSpotPinView: View {
    let symbolName: String
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                if isSelected {
                    Circle()
                        .fill(BrandColor.goldenAmber.opacity(0.28))
                        .frame(width: 38, height: 38)
                }

                Circle()
                    .fill(isSelected ? BrandColor.goldenAmber : BrandColor.matteCharcoal.opacity(0.92))
                    .frame(width: isSelected ? 28 : 22, height: isSelected ? 28 : 22)
                    .overlay {
                        Circle()
                            .stroke(isSelected ? Color.white : BrandColor.goldenAmber, lineWidth: isSelected ? 2.2 : 1.4)
                    }
                    .shadow(color: .black.opacity(0.28), radius: 3, x: 0, y: 1.5)

                Image(systemName: symbolName)
                    .font(.system(size: isSelected ? 11 : 9.5, weight: .bold))
                    .foregroundStyle(isSelected ? BrandColor.deepGraphite : BrandColor.goldenAmber)
            }

            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 6))
                .foregroundStyle(isSelected ? BrandColor.goldenAmber : BrandColor.matteCharcoal.opacity(0.92))
                .offset(y: -1.5)
        }
        .scaleEffect(isSelected ? 1.08 : 1.0)
        .animation(.spring(response: 0.22, dampingFraction: 0.75), value: isSelected)
    }
}

// MARK: - 选中站点详情卡片（支持紧凑/标准/展开三态自适应）

private struct SelectedRouteStopCard: View {
    let mapPlace: TripMapPlace
    let totalStops: Int
    let nextLeg: (destinationName: String, distanceText: String, durationText: String?)?
    let isCompact: Bool
    let showNotes: Bool
    let onPrevious: () -> Void
    let onNext: () -> Void
    let onNavigate: () -> Void

    var body: some View {
        CardContainer(padding: isCompact ? 10 : AppTheme.Layout.compactCardPadding) {
            if isCompact {
                // 紧凑单行模式：给路线列表或地图腾出最大空间
                HStack(spacing: 10) {
                    stopNumberBadge

                    VStack(alignment: .leading, spacing: 2) {
                        Text(mapPlace.displayName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            if mapPlace.stopIndex == nil {
                                Text("周边备选")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(BrandColor.goldenAmber)
                            } else if let day = mapPlace.dayBadgeText {
                                Text(day)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(BrandColor.tiffanyBlue)
                            }
                            Text(mapPlace.categoryText)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer(minLength: 4)

                    NavigationLink {
                        PlaceDetailView(place: mapPlace.place)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.bordered)
                    .clipShape(Circle())

                    Button(action: onNavigate) {
                        Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.borderedProminent)
                    .clipShape(Circle())
                }
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .top, spacing: 10) {
                        stopNumberBadge

                        VStack(alignment: .leading, spacing: 2) {
                            Text(mapPlace.displayName)
                                .font(.headline)
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            HStack(spacing: 6) {
                                if mapPlace.stopIndex == nil {
                                    Text("周边备选")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(BrandColor.goldenAmber)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(BrandColor.goldenAmber.opacity(0.14), in: Capsule())
                                } else if let day = mapPlace.dayBadgeText {
                                    Text(day)
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(BrandColor.tiffanyBlue)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(BrandColor.tiffanyBlue.opacity(0.14), in: Capsule())
                                }

                                Text(mapPlace.categoryText)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)

                                if let nextLeg {
                                    Text("· 下一站 \(nextLeg.distanceText)\(nextLeg.durationText.map { " / \($0)" } ?? "")")
                                        .font(.caption2)
                                        .foregroundStyle(BrandColor.goldenAmber)
                                        .lineLimit(1)
                                }
                            }
                        }

                        Spacer(minLength: 4)

                        NavigationLink {
                            PlaceDetailView(place: mapPlace.place)
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .frame(width: 30, height: 30)
                        }
                        .buttonStyle(.bordered)
                        .clipShape(Circle())
                    }

                    Label(mapPlace.addressText, systemImage: "location")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    if showNotes, !mapPlace.notesText.isEmpty {
                        Text(mapPlace.notesText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

                    HStack(spacing: 8) {
                        if let stopIndex = mapPlace.stopIndex {
                            Button(action: onPrevious) {
                                Image(systemName: "chevron.left")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 34, height: 34)
                            }
                            .buttonStyle(.bordered)
                            .disabled(stopIndex <= 1)
                            .accessibilityLabel("上一站")
                        }

                        Button(action: onNavigate) {
                            Label(mapPlace.stopIndex == nil ? "导航到此地" : "导航到此站", systemImage: "arrow.triangle.turn.up.right.diamond")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 34)
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.medium))

                        if let stopIndex = mapPlace.stopIndex {
                            Button(action: onNext) {
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 34, height: 34)
                            }
                            .buttonStyle(.bordered)
                            .disabled(stopIndex >= totalStops)
                            .accessibilityLabel("下一站")
                        }
                    }
                }
            }
        }
    }

    private var stopNumberBadge: some View {
        ZStack {
            Circle()
                .fill(mapPlace.stopIndex != nil ? BrandColor.tiffanyBlue : BrandColor.goldenAmber)
                .frame(width: 28, height: 28)

            if let stopIndex = mapPlace.stopIndex {
                Text("\(stopIndex)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
            } else {
                Image(systemName: mapPlace.place.category.mapSymbolName)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(BrandColor.deepGraphite)
            }
        }
    }
}

// MARK: - 横向路线连接线 + 路段里程标签

private struct HorizontalRouteConnector: View {
    let leg: RouteLegSummary?
    let fallbackMeters: CLLocationDistance

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 0) {
                Rectangle()
                    .fill(BrandColor.tiffanyBlue.opacity(0.65))
                    .frame(width: 12, height: 2)

                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(BrandColor.tiffanyBlue)

                Rectangle()
                    .fill(BrandColor.tiffanyBlue.opacity(0.65))
                    .frame(width: 12, height: 2)
            }

            Text(distanceLabel)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if let duration = leg?.expectedTravelTime {
                Text(TripMapView.formatDuration(duration))
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(BrandColor.tiffanyBlue)
                    .lineLimit(1)
            }
        }
        .frame(width: 54)
    }

    private var distanceLabel: String {
        TripMapView.formatDistance(leg?.distanceMeters ?? fallbackMeters)
    }
}

// MARK: - 横向路线站点卡片（紧凑排版，避开底部浮窗导航栏）

private struct TripMapPlaceCard: View {
    let mapPlace: TripMapPlace
    let isSelected: Bool
    let onFocus: () -> Void
    let onNavigate: () -> Void

    var body: some View {
        CardContainer(padding: 8) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    if let stopIndex = mapPlace.stopIndex {
                        Text("\(stopIndex)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .frame(width: 18, height: 18)
                            .background(isSelected ? BrandColor.tiffanyBlue : BrandColor.deepSlate, in: Circle())
                    }

                    if let day = mapPlace.dayBadgeText {
                        Text(day)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(BrandColor.tiffanyBlue)
                            .lineLimit(1)
                    } else {
                        Text(mapPlace.categoryText)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 2)

                    Image(systemName: mapPlace.place.category.mapSymbolName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isSelected ? BrandColor.tiffanyBlue : .secondary)
                }

                Text(mapPlace.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(mapPlace.addressText)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Button(action: onFocus) {
                        Label("定位", systemImage: "scope")
                            .font(.caption2.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 3)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button(action: onNavigate) {
                        Label("导航", systemImage: "arrow.triangle.turn.up.right.diamond")
                            .font(.caption2.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 3)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
        }
        .frame(width: 178)
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous)
                    .stroke(BrandColor.tiffanyBlue, lineWidth: 1.5)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous))
        .onTapGesture(perform: onFocus)
    }
}

// MARK: - 纵向预计路线时间轴行（列表展开模式）

private struct VerticalRouteTimelineRow: View {
    let mapPlace: TripMapPlace
    let isSelected: Bool
    let isLast: Bool
    let nextLeg: RouteLegSummary?
    let fallbackDistanceMeters: CLLocationDistance?
    let onFocus: () -> Void
    let onNavigate: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // 左侧连续路线时间轴节点 + 连线
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(isSelected ? BrandColor.tiffanyBlue : BrandColor.matteCharcoal)
                        .frame(width: 26, height: 26)
                        .overlay {
                            Circle()
                                .stroke(BrandColor.tiffanyBlue, lineWidth: isSelected ? 0 : 1.5)
                        }
                    Text("\(mapPlace.stopIndex ?? 0)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                }

                if !isLast {
                    Rectangle()
                        .fill(BrandColor.tiffanyBlue.opacity(0.45))
                        .frame(width: 2)
                        .frame(minHeight: 46)
                }
            }
            .padding(.top, 4)

            // 右侧站点内容 + 到下一站的路段信息
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            if let day = mapPlace.dayBadgeText {
                                Text(day)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(BrandColor.tiffanyBlue)
                            }
                            Text(mapPlace.categoryText)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Text(mapPlace.displayName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text(mapPlace.addressText)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Button(action: onNavigate) {
                        Image(systemName: "arrow.triangle.turn.up.right.diamond")
                            .font(.caption.weight(.semibold))
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.bordered)
                    .clipShape(Circle())
                }
                .padding(10)
                .background(
                    isSelected ? AppTheme.Colors.mintTintSurface : AppTheme.Colors.cardBackground,
                    in: RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous)
                        .stroke(isSelected ? BrandColor.tiffanyBlue : AppTheme.Colors.border.opacity(0.6), lineWidth: isSelected ? 1.4 : 0.75)
                }
                .contentShape(Rectangle())
                .onTapGesture(perform: onFocus)

                if !isLast, let distMeters = nextLeg?.distanceMeters ?? fallbackDistanceMeters {
                    HStack(spacing: 6) {
                        Image(systemName: nextLeg?.expectedTravelTime != nil ? "car.fill" : "arrow.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(BrandColor.tiffanyBlue)

                        Text(TripMapView.formatDistance(distMeters))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)

                        if let duration = nextLeg?.expectedTravelTime {
                            Text("· 预计 \(TripMapView.formatDuration(duration))")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(BrandColor.tiffanyBlue)
                        }
                    }
                    .padding(.leading, 6)
                    .padding(.bottom, 8)
                }
            }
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

// MARK: - 离线地图快照弹窗

private struct OfflineMapSnapshotSheet: View {
    @Environment(\.dismiss) private var dismiss
    let trip: Trip
    let selectedPlace: TripMapPlace?

    private var overviewImage: UIImage? {
        OfflineCacheManager.shared.loadMapSnapshot(key: "trip_overview_\(trip.id.uuidString)")
    }

    private var selectedPlaceImage: UIImage? {
        guard let selectedPlace else { return nil }
        return OfflineCacheManager.shared.loadMapSnapshot(key: "place_\(selectedPlace.id.uuidString)")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                    if let overviewImage {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("全程路线离线快照", systemImage: "map.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(BrandColor.tiffanyBlue)

                            Image(uiImage: overviewImage)
                                .resizable()
                                .scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous)
                                        .stroke(AppTheme.Colors.border.opacity(0.6), lineWidth: 1)
                                }
                        }
                    }

                    if let selectedPlace, let selectedPlaceImage {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("当前站点：\(selectedPlace.displayName)", systemImage: "mappin.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(BrandColor.goldenAmber)

                            Image(uiImage: selectedPlaceImage)
                                .resizable()
                                .scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous)
                                        .stroke(AppTheme.Colors.border.opacity(0.6), lineWidth: 1)
                                }
                        }
                    }

                    if overviewImage == nil && selectedPlaceImage == nil {
                        EmptyStateView(
                            title: "暂无离线地图快照",
                            message: "联网状态下打开地图页，或前往「设置 → 离线模式与缓存管理」一键预缓存即可生成离线快照。",
                            systemImage: "photo.on.rectangle.angled"
                        )
                    }

                    CardContainer(padding: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("离线 GPS 与完整底图提示", systemImage: "location.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(BrandColor.tiffanyBlue)

                            Text("无网络时手机 GPS 卫星定位仍可正常工作。如需离线缩放与完整街道导航，建议提前在系统「Apple 地图」中下载目的地离线区域（详见「设置 → 离线地图提前下载说明」）。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(AppTheme.Spacing.medium)
            }
            .background(AppTheme.Colors.screenBackground)
            .navigationTitle("离线地图快照")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        TripMapView(trip: TripModulePreviewData.trip)
    }
    .modelContainer(TripModulePreviewData.container)
}
