import SwiftData
import SwiftUI
import UIKit

struct TripDashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var allMembers: [TripMember]
    @Query private var allSplits: [ExpenseSplit]
    @AppStorage(ExpenseDisplayScope.storageKey) private var displayScopeRaw: String = ExpenseDisplayScope.personal.rawValue

    @State private var activeQuickActionSheet: DashboardQuickActionSheet?
    @State private var quickPhotoErrorMessage: String?
    @State private var cloudConfig: CloudInboxConfig = CloudTripInboxService.loadConfig()
    @State private var showingCloudInbox = false
    @State private var showingBudgetEditor = false
    @State private var isSyncingCloud = false
    @State private var cloudSyncBannerText: String?
    @State private var cloudSyncBannerIsError = false
    @State private var cachedGuideCount: Int = 0
    @State private var cachedEcoFootnote: String = "路边高频树木与鸟兽"
    @State private var cachedGeoMetric: String = "地貌预警"
    @State private var cachedGeoFootnote: String = "地貌 · 落石预警 · 化石"

    let trip: Trip

    private var displayScope: ExpenseDisplayScope {
        ExpenseDisplayScope(rawValue: displayScopeRaw) ?? .personal
    }

    private var tripMembers: [TripMember] {
        allMembers.filter { $0.tripID == trip.id }
    }

    private var tripSplits: [ExpenseSplit] {
        allSplits.filter { $0.tripID == trip.id }
    }

    private var personalSpentMinorUnits: Int {
        SplitSettlementService.totalMinorUnits(
            for: trip.expenses,
            scope: .personal,
            members: tripMembers,
            splits: tripSplits
        )
    }

    private var teamSpentMinorUnits: Int {
        SplitSettlementService.totalMinorUnits(
            for: trip.expenses,
            scope: .team,
            members: tripMembers,
            splits: tripSplits
        )
    }

    private var groupSize: Int {
        SplitSettlementService.effectiveGroupSize(
            expenses: trip.expenses,
            members: tripMembers,
            splits: tripSplits
        )
    }

    private var hasTeamSplitDifference: Bool {
        teamSpentMinorUnits != personalSpentMinorUnits || groupSize > 1
    }

    private var teamAveragePerPersonMinorUnits: Int {
        guard groupSize > 0 else { return teamSpentMinorUnits }
        return Int((Double(teamSpentMinorUnits) / Double(groupSize)).rounded())
    }

    private var coverPhotoFileName: String? {
        trip.photos.first?.imageFileName
    }

    private var placesDigest: String {
        "\(trip.places.count)-\(trip.places.first?.id.uuidString ?? "")-\(trip.updatedAt.timeIntervalSince1970)"
    }

    private var budgetRatio: Double {
        guard trip.budgetMinorUnits > 0 else { return 0 }
        return min(1.0, Double(personalSpentMinorUnits) / Double(trip.budgetMinorUnits))
    }

    private var isOverBudget: Bool {
        trip.budgetMinorUnits > 0 && personalSpentMinorUnits > trip.budgetMinorUnits
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let cloudSyncBannerText {
                    HStack(spacing: 8) {
                        Image(systemName: cloudSyncBannerIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.caption.weight(.bold))
                        Text(cloudSyncBannerText)
                            .font(.caption.weight(.semibold))
                        Spacer()
                    }
                    .foregroundStyle(cloudSyncBannerIsError ? BrandColor.portraitCoral : BrandColor.tiffanyBlue)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke((cloudSyncBannerIsError ? BrandColor.portraitCoral : BrandColor.tiffanyBlue).opacity(0.4), lineWidth: 0.85)
                    }
                }

                heroStudioCard
                quickActionRibbon
                smartGuideGridSection
                bentoModulesGrid
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 76)
        }
        .refreshable {
            await triggerManualCloudSync()
        }
        .navigationTitle(trip.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showingBudgetEditor = true
                    } label: {
                        Label("编辑个人预算", systemImage: "slider.horizontal.3")
                    }
                    Divider()
                    if cloudConfig.isConfigured {
                        Button {
                            Task { await triggerManualCloudSync() }
                        } label: {
                            Label("立即手动同步云端", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    Button {
                        showingCloudInbox = true
                    } label: {
                        Label(cloudConfig.isConfigured ? "管理云端收件箱" : "接入云端收件箱", systemImage: "icloud.and.arrow.down")
                    }
                } label: {
                    if isSyncingCloud {
                        ProgressView()
                            .tint(BrandColor.tiffanyBlue)
                    } else {
                        Image(systemName: cloudConfig.isConfigured ? "icloud.fill" : "icloud")
                            .foregroundStyle(cloudConfig.isConfigured ? BrandColor.tiffanyBlue : AppTheme.Colors.secondaryText)
                    }
                }
                .accessibilityLabel("云端同步菜单")
            }
        }
        .background(AppTheme.Colors.screenBackground)
        .onAppear {
            cloudConfig = CloudTripInboxService.loadConfig()
        }
        .task(id: placesDigest) {
            let guideSections = TripGuideService.buildGuideSections(for: trip)
            let primaryStop = TripWeatherService.weatherStops(for: trip).first
            let ecoProfile = primaryStop.map { TripEcosystemService.regionalProfile(for: $0) }
            let geoProfile = primaryStop.map { TripGeologyService.regionalProfile(for: $0) }
            cachedGuideCount = guideSections.count
            cachedEcoFootnote = ecoProfile?.curatedSpecies.prefix(2).map(\.commonName).joined(separator: " · ") ?? "路边高频树木与鸟兽"
            cachedGeoMetric = geoProfile.map { "\($0.fossilLevel.emoji) \($0.hazardLevel.rawValue)" } ?? "地貌预警"
            cachedGeoFootnote = geoProfile?.landformBadge ?? "地貌 · 落石预警 · 化石"
        }
        .sheet(isPresented: $showingCloudInbox, onDismiss: {
            cloudConfig = CloudTripInboxService.loadConfig()
        }) {
            AITripImportView(initialTab: 1) { _ in
                cloudConfig = CloudTripInboxService.loadConfig()
            }
        }
        .sheet(isPresented: $showingBudgetEditor) {
            TripBudgetEditorSheet(
                trip: trip,
                personalSpentMinorUnits: personalSpentMinorUnits
            )
        }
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

    // MARK: - 1. 顶部视觉 Hero + 预算仪表整合卡

    private var heroStudioCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 封面视觉区
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let coverPhotoFileName {
                        LocalAsyncImage(fileName: coverPhotoFileName, maxPixelSize: 960, contentMode: .fill) {
                            BrandColor.studioBannerGradient
                        }
                    } else {
                        ZStack {
                            BrandColor.studioBannerGradient
                            // 摄影镜头刻度线细节
                            HStack(spacing: 9) {
                                ForEach(0..<22, id: \.self) { i in
                                    Capsule()
                                        .fill(.white.opacity(i % 5 == 0 ? 0.24 : 0.10))
                                        .frame(width: 1.5, height: i % 5 == 0 ? 20 : 10)
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(.top, 16)
                            .padding(.trailing, 18)
                        }
                    }
                }
                .frame(height: 146)
                .clipped()

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.68)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Label(statusPresentation.fullText, systemImage: statusPresentation.systemImage)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay {
                                Capsule().stroke(BrandColor.tiffanyBlue.opacity(0.7), lineWidth: 0.8)
                            }
                        Spacer()
                        Button {
                            if cloudConfig.isConfigured {
                                Task { await triggerManualCloudSync() }
                            } else {
                                showingCloudInbox = true
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if isSyncingCloud {
                                    ProgressView()
                                        .scaleEffect(0.68)
                                        .tint(.white)
                                } else {
                                    Circle()
                                        .fill(cloudConfig.isConfigured ? BrandColor.tiffanyBlue : Color.white.opacity(0.5))
                                        .frame(width: 6, height: 6)
                                }
                                Text(isSyncingCloud ? "同步中" : (cloudConfig.isConfigured ? "已接入云端 · 同步" : "接入云端"))
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay {
                                Capsule().stroke(BrandColor.tiffanyBlue.opacity(cloudConfig.isConfigured ? 0.85 : 0.35), lineWidth: 0.85)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(isSyncingCloud)
                    }
                    Spacer()
                    Text(trip.name)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    HStack(spacing: 10) {
                        if !trip.destination.isEmpty {
                            Label(trip.destination, systemImage: "mappin.and.ellipse")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                        Label(dateRangeText, systemImage: "calendar")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(BrandColor.mistMint)
                    }
                }
                .padding(16)
            }

            // 预算三列指标 + 双视角切换（我的花费 ↔ 团队总计）
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    scopeSwitcherPill
                    Spacer(minLength: 4)
                    if hasTeamSplitDifference {
                        Text(
                            displayScope == .personal
                                ? "团队 \(formattedMoney(teamSpentMinorUnits))"
                                : "我的 \(formattedMoney(personalSpentMinorUnits))"
                        )
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(AppTheme.Colors.secondaryText)
                        .lineLimit(1)
                    }
                }

                if displayScope == .personal {
                    HStack(spacing: 0) {
                        budgetColumn(
                            title: "我的花费",
                            value: formattedMoney(personalSpentMinorUnits),
                            accent: isOverBudget ? BrandColor.portraitCoral : BrandColor.tiffanyBlue
                        )
                        verticalHairline
                        Button {
                            showingBudgetEditor = true
                        } label: {
                            VStack(spacing: 4) {
                                HStack(spacing: 3) {
                                    Text("个人预算")
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(AppTheme.Colors.secondaryText)
                                    Image(systemName: "pencil")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(BrandColor.tiffanyBlue)
                                }
                                Text(trip.budgetMinorUnits > 0 ? formattedMoney(trip.budgetMinorUnits) : "点此设定")
                                    .font(.subheadline.monospacedDigit().weight(.bold))
                                    .foregroundStyle(trip.budgetMinorUnits > 0 ? .primary : BrandColor.tiffanyBlue)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("编辑个人预算")
                        verticalHairline
                        budgetColumn(
                            title: isOverBudget ? "已超支" : "剩余可用",
                            value: trip.budgetMinorUnits > 0 ? formattedMoney(abs(remainingBudgetMinorUnits)) : "—",
                            accent: isOverBudget ? BrandColor.portraitCoral : AppTheme.Colors.secondaryText
                        )
                    }
                } else {
                    HStack(spacing: 0) {
                        budgetColumn(
                            title: groupSize > 1 ? "团队总花费（\(groupSize)人）" : "团队总花费",
                            value: formattedMoney(teamSpentMinorUnits),
                            accent: BrandColor.tiffanyBlue
                        )
                        verticalHairline
                        budgetColumn(
                            title: "团队人均",
                            value: formattedMoney(teamAveragePerPersonMinorUnits),
                            accent: .primary
                        )
                        verticalHairline
                        budgetColumn(
                            title: "我的分摊",
                            value: formattedMoney(personalSpentMinorUnits),
                            accent: isOverBudget ? BrandColor.portraitCoral : BrandColor.tiffanyBlue
                        )
                    }
                }

                if trip.budgetMinorUnits > 0 {
                    VStack(spacing: 5) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(AppTheme.Colors.elevatedBackground)
                                Capsule()
                                    .fill(isOverBudget ? BrandColor.portraitCoral : BrandColor.tiffanyBlue)
                                    .frame(width: max(8, geo.size.width * budgetRatio))
                                    .animation(.spring(response: 0.35, dampingFraction: 0.85), value: budgetRatio)
                            }
                        }
                        .frame(height: 6)

                        HStack {
                            Text(displayScope == .personal ? "个人预算进度" : "我的预算进度（\(formattedMoney(personalSpentMinorUnits)) / \(formattedMoney(trip.budgetMinorUnits))）")
                                .font(.caption2)
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                                .lineLimit(1)
                            Spacer()
                            Text("\(Int((Double(personalSpentMinorUnits) / Double(max(trip.budgetMinorUnits, 1)) * 100).rounded()))%")
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundStyle(isOverBudget ? BrandColor.portraitCoral : BrandColor.tiffanyBlue)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AppTheme.Colors.border, lineWidth: 0.75)
        }
    }

    private func budgetColumn(title: String, value: String, accent: Color) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(AppTheme.Colors.secondaryText)
            Text(value)
                .font(.subheadline.monospacedDigit().weight(.bold))
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }

    private var scopeSwitcherPill: some View {
        HStack(spacing: 2) {
            ForEach(ExpenseDisplayScope.allCases) { scope in
                let isSelected = displayScope == scope
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        displayScopeRaw = scope.rawValue
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: scope.systemImage)
                            .font(.system(size: 10, weight: .bold))
                        Text(scope == .team && groupSize > 1 ? "团队总计·\(groupSize)人" : scope.shortLabel)
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(isSelected ? .white : AppTheme.Colors.secondaryText)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        isSelected ? BrandColor.tiffanyBlue : Color.clear,
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(AppTheme.Colors.elevatedBackground, in: Capsule())
        .overlay {
            Capsule().stroke(AppTheme.Colors.border, lineWidth: 0.75)
        }
    }

    private var verticalHairline: some View {
        Rectangle()
            .fill(AppTheme.Colors.border)
            .frame(width: 0.75, height: 28)
    }

    // MARK: - 2. 单行横向快捷操作胶囊条（替代 5 个大灰框）

    private var quickActionRibbon: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button {
                    activeQuickActionSheet = .expense
                } label: {
                    Label("记一笔", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(BrandColor.tiffanyBlue, in: Capsule())
                }
                .buttonStyle(.plain)

                quickPillButton(title: "加地点", icon: "mappin.and.ellipse") {
                    activeQuickActionSheet = .place
                }

                quickPillButton(title: "拍照片", icon: "camera.fill") {
                    activeQuickActionSheet = .photo(.camera)
                }

                quickPillButton(title: "写笔记", icon: "square.and.pencil") {
                    activeQuickActionSheet = .note
                }

                NavigationLink {
                    TripMapView(trip: trip)
                } label: {
                    Label("看地图", systemImage: "map.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(AppTheme.Colors.cardBackground, in: Capsule())
                        .overlay {
                            Capsule().stroke(AppTheme.Colors.border, lineWidth: 0.75)
                        }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func quickPillButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(AppTheme.Colors.cardBackground, in: Capsule())
                .overlay {
                    Capsule().stroke(AppTheme.Colors.border, lineWidth: 0.75)
                }
        }
        .buttonStyle(.plain)
    }

    // MARK: - 3. 出行向导（两列 2×2 紧凑小块：天气穿衣 / 行程向导 / 沿途生态 / 地质化石）

    private var smartGuideGridSection: some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("出行向导")
                    .font(.headline.weight(.bold))
                Spacer()
                Text(cachedGuideCount == 0 ? "智能感知" : "\(cachedGuideCount) 个大区")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AppTheme.Colors.secondaryText)
            }

            LazyVGrid(columns: columns, spacing: 12) {
                TripWeatherBentoTile(trip: trip)

                BentoCompactCard(
                    title: "行程向导",
                    metric: cachedGuideCount == 0 ? "待生成" : "\(cachedGuideCount) 站清单",
                    footnote: "动植物 · 化石 · 特色美食",
                    icon: "safari.fill",
                    tint: BrandColor.tiffanyBlue
                ) {
                    TripGuideModeView(trip: trip)
                }

                BentoCompactCard(
                    title: "沿途生态",
                    metric: "🌳 🐦 🦘",
                    footnote: cachedEcoFootnote,
                    icon: "leaf.fill",
                    tint: BrandColor.landscapeTeal
                ) {
                    TripEcosystemView(trip: trip)
                }

                BentoCompactCard(
                    title: "地质与化石",
                    metric: cachedGeoMetric,
                    footnote: cachedGeoFootnote,
                    icon: "mountain.2.fill",
                    tint: BrandColor.goldenAmber
                ) {
                    TripGeologyView(trip: trip)
                }
            }
        }
    }

    // MARK: - 4. 旅程工作台（两列 2×3 整齐小块）

    private var bentoModulesGrid: some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("旅程工作台")
                    .font(.headline.weight(.bold))
                Spacer()
                Text("\(timelineItemCount) 条记录")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AppTheme.Colors.secondaryText)
            }

            LazyVGrid(columns: columns, spacing: 12) {
                BentoCompactCard(
                    title: "消费分账",
                    metric: "\(trip.expenses.count) 笔",
                    footnote: "我的 \(formattedMoney(personalSpentMinorUnits))",
                    icon: "creditcard.fill",
                    tint: BrandColor.tiffanyBlue
                ) {
                    ExpensesListView(trip: trip)
                }

                BentoCompactCard(
                    title: "行程地点",
                    metric: "\(trip.places.count) 处",
                    footnote: trip.places.first?.name ?? "添加沿途打卡点",
                    icon: "mappin.and.ellipse",
                    tint: BrandColor.tiffanyBlue
                ) {
                    PlacesListView(trip: trip)
                }

                BentoCompactCard(
                    title: "行程地图",
                    metric: trip.places.isEmpty ? "待标记" : "路线预览",
                    footnote: "主线导航与周边点位",
                    icon: "map.fill",
                    tint: BrandColor.landscapeTeal
                ) {
                    TripMapView(trip: trip)
                }

                NavigationLink {
                    PhotosListView(trip: trip)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(BrandColor.portraitCoral)
                                .frame(width: 30, height: 30)
                                .background(BrandColor.portraitCoral.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            Spacer()
                            Text("\(trip.photos.count) 张")
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(BrandColor.portraitCoral)
                        }

                        if trip.photos.isEmpty {
                            Spacer(minLength: 2)
                            Text("旅行相册")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                            Text("收纳旅途样片与回忆")
                                .font(.caption2)
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                                .lineLimit(1)
                        } else {
                            HStack(spacing: 4) {
                                ForEach(trip.photos.prefix(3)) { photo in
                                    LocalAsyncImage(fileName: photo.imageFileName, maxPixelSize: 220, contentMode: .fill) {
                                        AppTheme.Colors.elevatedBackground
                                    }
                                    .frame(height: 36)
                                    .frame(maxWidth: .infinity)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                }
                            }
                            Text("旅行相册")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
                    .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(AppTheme.Colors.border, lineWidth: 0.75)
                    }
                }
                .buttonStyle(.plain)

                BentoCompactCard(
                    title: "旅行时间线",
                    metric: "\(timelineItemCount) 条",
                    footnote: "按时间回看整段旅程",
                    icon: "clock.arrow.circlepath",
                    tint: BrandColor.goldenAmber
                ) {
                    TripTimelineView(trip: trip)
                }

                BentoCompactCard(
                    title: "旅行笔记",
                    metric: "\(trip.notes.count) 篇",
                    footnote: trip.notes.first?.title.trimmedNonEmpty ?? "攻略心得与备忘",
                    icon: "note.text",
                    tint: BrandColor.twilightIndigo
                ) {
                    NotesListView(trip: trip)
                }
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
        let start = trip.startDate.formatted(.dateTime.month().day())
        let end = trip.endDate.formatted(.dateTime.month().day())
        return "\(start) — \(end)"
    }

    private var remainingBudgetMinorUnits: Int {
        trip.budgetMinorUnits - personalSpentMinorUnits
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

    @MainActor
    private func triggerManualCloudSync() async {
        cloudConfig = CloudTripInboxService.loadConfig()
        guard cloudConfig.isConfigured else {
            showingCloudInbox = true
            return
        }
        guard !isSyncingCloud else { return }
        isSyncingCloud = true
        cloudSyncBannerIsError = false
        defer { isSyncingCloud = false }

        do {
            let result = try await CloudTripInboxService.manualSyncNow(in: modelContext)
            cloudSyncBannerIsError = false
            let text = result.wasUpdated
                ? "已从云端同步最新行程（共 \(result.syncedCount) 段）"
                : "云端已是最新（已校验 \(result.syncedCount) 段行程）"
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                cloudSyncBannerText = text
            }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            withAnimation(.easeOut(duration: 0.25)) {
                if cloudSyncBannerText == text {
                    cloudSyncBannerText = nil
                }
            }
        } catch {
            cloudSyncBannerIsError = true
            cloudSyncBannerText = "云端同步失败，请检查网络后重试"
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
        case .expense: "expense"
        case .place: "place"
        case .photo(let source): "photo-\(source.rawValue)"
        case .note: "note"
        }
    }
}

private struct BentoCompactCard<Destination: View>: View {
    let title: String
    let metric: String
    let footnote: String
    let icon: String
    let tint: Color
    let destination: () -> Destination

    init(
        title: String,
        metric: String,
        footnote: String,
        icon: String,
        tint: Color,
        @ViewBuilder destination: @escaping () -> Destination
    ) {
        self.title = title
        self.metric = metric
        self.footnote = footnote
        self.icon = icon
        self.tint = tint
        self.destination = destination
    }

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                        .frame(width: 30, height: 30)
                        .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    Spacer()
                    Text(metric)
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(tint)
                }

                Spacer(minLength: 2)

                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)

                Text(footnote)
                    .font(.caption2)
                    .foregroundStyle(AppTheme.Colors.secondaryText)
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(AppTheme.Colors.border, lineWidth: 0.75)
            }
        }
        .buttonStyle(.plain)
    }
}

struct TripBudgetEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let trip: Trip
    let personalSpentMinorUnits: Int

    @State private var budgetText: String
    @State private var currencyCode: String
    @State private var saveError: String?
    @FocusState private var isAmountFocused: Bool

    init(trip: Trip, personalSpentMinorUnits: Int) {
        self.trip = trip
        self.personalSpentMinorUnits = personalSpentMinorUnits
        _budgetText = State(initialValue: MoneyUtilities.inputText(fromMinorUnits: trip.budgetMinorUnits, currencyCode: trip.currencyCode))
        _currencyCode = State(initialValue: trip.currencyCode)
    }

    private var parsedDecimal: Decimal? {
        let trimmed = budgetText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .zero }
        return MoneyUtilities.decimal(fromUserInput: trimmed)
    }

    private var previewBudgetMinorUnits: Int {
        guard let decimal = parsedDecimal, decimal >= 0 else { return 0 }
        return MoneyUtilities.minorUnits(from: decimal, currencyCode: currencyCode)
    }

    private var validationError: String? {
        guard let decimal = parsedDecimal else { return "请输入有效数字。" }
        if decimal < 0 { return "预算不能为负数。" }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    MoneyInputField(
                        "个人预算",
                        text: $budgetText,
                        currencyCode: currencyCode,
                        errorMessage: validationError,
                        accessibilityLabel: "个人预算金额"
                    )
                    .focused($isAmountFocused)

                    Picker("币种", selection: $currencyCode) {
                        ForEach(AppPreferences.supportedCurrencyCodes, id: \.self) { code in
                            Text(code).tag(code)
                        }
                    }
                } header: {
                    Text("个人预算设定")
                } footer: {
                    budgetPreviewFooter
                }

                Section("快捷调整") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            quickStepButton(title: "-500", delta: -500)
                            quickStepButton(title: "+500", delta: 500)
                            quickStepButton(title: "+1000", delta: 1000)
                            if personalSpentMinorUnits > 0 {
                                Button {
                                    let suggested = Int((Double(personalSpentMinorUnits) * 1.2).rounded())
                                    let roundedHundred = ((suggested + 9999) / 10000) * 10000
                                    budgetText = MoneyUtilities.inputText(fromMinorUnits: roundedHundred, currencyCode: currencyCode)
                                } label: {
                                    Text("按已花+20%")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(BrandColor.tiffanyBlue)
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6)
                                        .background(AppTheme.Colors.mintTintSurface, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                            Button {
                                budgetText = "0"
                            } label: {
                                Text("不设限")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(AppTheme.Colors.elevatedBackground, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 2)
                    }
                }

                if let saveError {
                    Section {
                        Label(saveError, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(BrandColor.portraitCoral)
                    }
                }
            }
            .navigationTitle("编辑个人预算")
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(AppTheme.Colors.screenBackground)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { saveBudget() }
                        .fontWeight(.bold)
                        .disabled(validationError != nil)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { isAmountFocused = false }
                }
            }
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    isAmountFocused = true
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private var budgetPreviewFooter: some View {
        let spentText = AppTheme.Currency.formatted(minorUnits: personalSpentMinorUnits, currencyCode: currencyCode)
        if previewBudgetMinorUnits > 0 {
            let diff = previewBudgetMinorUnits - personalSpentMinorUnits
            let pct = Int((Double(personalSpentMinorUnits) / Double(previewBudgetMinorUnits) * 100).rounded())
            let diffText = AppTheme.Currency.formatted(minorUnits: abs(diff), currencyCode: currencyCode)
            Text("当前我的已花 \(spentText) · 调整后\(diff >= 0 ? "剩余 \(diffText)" : "超支 \(diffText)")（\(pct)%）")
                .foregroundStyle(diff >= 0 ? BrandColor.tiffanyBlue : BrandColor.portraitCoral)
        } else {
            Text("当前我的已花 \(spentText) · 设为 0 表示不限制预算进度条。")
        }
    }

    private func quickStepButton(title: String, delta: Int) -> some View {
        Button {
            let currentMajor = NSDecimalNumber(decimal: parsedDecimal ?? 0).doubleValue
            let nextMajor = max(0, currentMajor + Double(delta))
            let nextMinor = MoneyUtilities.minorUnits(from: Decimal(nextMajor), currencyCode: currencyCode)
            budgetText = MoneyUtilities.inputText(fromMinorUnits: nextMinor, currencyCode: currencyCode)
        } label: {
            Text(title)
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(.primary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(AppTheme.Colors.elevatedBackground, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func saveBudget() {
        guard validationError == nil else { return }
        trip.budgetMinorUnits = previewBudgetMinorUnits
        trip.currencyCode = currencyCode
        trip.updatedAt = .now
        do {
            try modelContext.save()
            dismiss()
        } catch {
            saveError = "预算保存失败，请稍后重试。"
        }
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
                title: "未找到该旅行",
                message: "这段旅行可能已被删除。",
                systemImage: "exclamationmark.triangle"
            )
            .navigationTitle("旅行")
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
