import SwiftUI

// MARK: - 旅行详情页沿途生态物种概览卡

struct TripEcosystemSummaryCard: View {
    let trip: Trip

    private var primaryStop: TripWeatherStop? {
        TripWeatherService.weatherStops(for: trip).first
    }

    private var previewProfile: EcosystemRegionProfile? {
        guard let stop = primaryStop else { return nil }
        return TripEcosystemService.regionalProfile(for: stop)
    }

    var body: some View {
        NavigationLink {
            TripEcosystemView(trip: trip)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(BrandColor.landscapeTeal.opacity(0.16))
                            .frame(width: 48, height: 48)
                        Image(systemName: "leaf.fill")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(BrandColor.landscapeTeal)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text("沿途生态与物种分布")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("🌳 植物 · 🐦 鸟类 · 🦘 动物")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(BrandColor.landscapeTeal)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(BrandColor.landscapeTeal.opacity(0.14), in: Capsule())
                        }

                        Text(previewProfile?.regionTitle ?? "按路段查看路边高频树木、鸟类与野生动物")
                            .font(.caption)
                            .foregroundStyle(AppTheme.Colors.secondaryText)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(BrandColor.landscapeTeal)
                }

                if let profile = previewProfile, !profile.curatedSpecies.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(profile.curatedSpecies.prefix(4)) { item in
                                Text("\(item.category.emoji) \(item.commonName)")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(AppTheme.Colors.elevatedBackground, in: Capsule())
                            }
                        }
                    }
                }
            }
            .padding(14)
            .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(BrandColor.landscapeTeal.opacity(0.32), lineWidth: 0.9)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 沿途生态与物种分布详情页

struct TripEcosystemView: View {
    let trip: Trip

    @State private var stops: [TripWeatherStop] = []
    @State private var selectedStopID: String?
    @State private var selectedCategory: EcosystemSpeciesCategory = .all
    @State private var report: TripEcosystemReport?
    @State private var isLoading = false

    private var selectedStop: TripWeatherStop? {
        stops.first { $0.id == selectedStopID } ?? stops.first
    }

    private var filteredSpecies: [EcosystemSpeciesItem] {
        guard let report else { return [] }
        if selectedCategory == .all { return report.species }
        return report.species.filter { $0.category == selectedCategory }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if stops.count > 1 {
                    stopSelectorStrip
                }

                if let report {
                    regionOverviewCard(report)
                    categoryFilterBar
                    speciesListSection
                } else if isLoading {
                    loadingCard
                } else {
                    EmptyStateView(
                        title: "还没有带坐标的行程站点",
                        message: "添加带坐标的景点或住宿后，这里会自动展示沿途生态大区与路边高频物种。",
                        systemImage: "leaf"
                    )
                    .padding(.top, 36)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
        .refreshable {
            await loadSelectedStop(forceRefresh: true)
        }
        .navigationTitle("沿途生态图鉴")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppTheme.Colors.screenBackground)
        .task {
            await initializeStopsAndLoad()
        }
    }

    // MARK: - 路段/大区切换条

    private var stopSelectorStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(stops) { stop in
                    let isSelected = stop.id == selectedStop?.id
                    Button {
                        guard selectedStopID != stop.id else { return }
                        selectedStopID = stop.id
                        Task { await loadSelectedStop(forceRefresh: false) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "leaf.circle.fill")
                                .font(.caption2)
                            Text(stop.name)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? .white : .primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            isSelected ? BrandColor.landscapeTeal : AppTheme.Colors.cardBackground,
                            in: Capsule()
                        )
                        .overlay {
                            Capsule().stroke(
                                isSelected ? BrandColor.landscapeTeal : AppTheme.Colors.border,
                                lineWidth: 0.75
                            )
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - 生态大区总览卡

    private func regionOverviewCard(_ report: TripEcosystemReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(report.biomeBadge)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(BrandColor.mistMint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.16), in: Capsule())

                        if report.isLiveObservationBacked {
                            Text("iNaturalist 实时分布")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }

                    Text(report.regionTitle)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                }

                Spacer()

                if isLoading {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: "tree.fill")
                        .font(.title2)
                        .foregroundStyle(BrandColor.mistMint)
                }
            }

            Text(report.roadsideBrief)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "car.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(BrandColor.goldenAmber)
                    .padding(.top, 1)
                Text("自驾与观兽提示：\(report.drivingSafetyTip)")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(16)
        .background(BrandColor.studioBannerGradient, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(BrandColor.landscapeTeal.opacity(0.5), lineWidth: 0.9)
        }
    }

    // MARK: - 分类筛选条（全部 / 植物树木 / 鸟类 / 野生动物）

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(EcosystemSpeciesCategory.allCases) { category in
                    let isSelected = selectedCategory == category
                    let count = countForCategory(category)
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedCategory = category
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(category.emoji)
                                .font(.caption)
                            Text(category.rawValue)
                                .font(.caption.weight(.semibold))
                            if count > 0 {
                                Text("\(count)")
                                    .font(.caption2.monospacedDigit().weight(.bold))
                                    .foregroundStyle(isSelected ? .white.opacity(0.9) : AppTheme.Colors.secondaryText)
                            }
                        }
                        .foregroundStyle(isSelected ? .white : .primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            isSelected ? BrandColor.tiffanyBlue : AppTheme.Colors.cardBackground,
                            in: Capsule()
                        )
                        .overlay {
                            Capsule().stroke(
                                isSelected ? BrandColor.tiffanyBlue : AppTheme.Colors.border,
                                lineWidth: 0.75
                            )
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - 物种分布卡片列表

    private var speciesListSection: some View {
        LazyVStack(spacing: 12) {
            if filteredSpecies.isEmpty {
                EmptyStateView(
                    title: "该分类暂无记录",
                    message: "切换其他分类或下拉刷新周边 25km 物种分布。",
                    systemImage: "binoculars"
                )
                .padding(.top, 20)
            } else {
                ForEach(filteredSpecies) { item in
                    EcosystemSpeciesRowCard(item: item)
                }
            }
        }
    }

    private var loadingCard: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(BrandColor.landscapeTeal)
            Text("正在检索周边 25km 生态物种分布…")
                .font(.subheadline)
                .foregroundStyle(AppTheme.Colors.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func countForCategory(_ category: EcosystemSpeciesCategory) -> Int {
        guard let report else { return 0 }
        if category == .all { return report.species.count }
        return report.species.filter { $0.category == category }.count
    }

    @MainActor
    private func initializeStopsAndLoad() async {
        var resolved = TripWeatherService.weatherStops(for: trip)
        if resolved.isEmpty, let fallback = await TripWeatherService.resolveFallbackStop(for: trip.destination) {
            resolved = [fallback]
        }
        stops = resolved
        if selectedStopID == nil {
            selectedStopID = resolved.first?.id
        }
        await loadSelectedStop(forceRefresh: false)
    }

    @MainActor
    private func loadSelectedStop(forceRefresh: Bool) async {
        guard let stop = selectedStop else { return }
        isLoading = true
        defer { isLoading = false }
        report = await TripEcosystemService.shared.fetchEcosystemReport(
            for: stop,
            forceRefresh: forceRefresh
        )
    }
}

// MARK: - 单条物种分布卡片

private struct EcosystemSpeciesRowCard: View {
    let item: EcosystemSpeciesItem

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            speciesThumbnail

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 6) {
                    Text(item.commonName)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if item.isEndemic {
                        Text("特有种")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(BrandColor.goldenAmber)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(BrandColor.goldenAmber.opacity(0.16), in: Capsule())
                    }

                    Spacer(minLength: 2)

                    Text(item.frequencyLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(BrandColor.tiffanyBlue)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(AppTheme.Colors.mintTintSurface, in: Capsule())
                }

                Text("\(item.category.emoji) \(item.scientificName)")
                    .font(.caption2.italic())
                    .foregroundStyle(AppTheme.Colors.secondaryText)
                    .lineLimit(1)

                Text(item.spottingHint)
                    .font(.caption)
                    .foregroundStyle(.primary.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(AppTheme.Colors.border, lineWidth: 0.75)
        }
    }

    private var speciesThumbnail: some View {
        Group {
            if let imageURL = item.imageURL {
                AsyncImage(url: imageURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    default:
                        placeholderThumb
                    }
                }
            } else {
                placeholderThumb
            }
        }
        .frame(width: 64, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var placeholderThumb: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(AppTheme.Colors.elevatedBackground)
            Text(item.category.emoji)
                .font(.title2)
        }
    }
}
