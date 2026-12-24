import SwiftUI

// MARK: - 旅行详情页地质地貌与化石概览卡

struct TripGeologySummaryCard: View {
    let trip: Trip

    private var primaryStop: TripWeatherStop? {
        TripWeatherService.weatherStops(for: trip).first
    }

    private var previewProfile: GeologyRegionProfile? {
        guard let stop = primaryStop else { return nil }
        return TripGeologyService.regionalProfile(for: stop)
    }

    var body: some View {
        NavigationLink {
            TripGeologyView(trip: trip)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(BrandColor.goldenAmber.opacity(0.16))
                            .frame(width: 48, height: 48)
                        Image(systemName: "mountain.2.fill")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(BrandColor.goldenAmber)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text("沿途地质与化石")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("地貌 · 落石预警 · 化石")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(BrandColor.goldenAmber)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(BrandColor.goldenAmber.opacity(0.14), in: Capsule())
                        }

                        Text(previewProfile?.regionTitle ?? "查看路过区域地貌、泥石流/落石风险与化石分布")
                            .font(.caption)
                            .foregroundStyle(AppTheme.Colors.secondaryText)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(BrandColor.goldenAmber)
                }

                if let profile = previewProfile {
                    HStack(spacing: 6) {
                        Label(profile.hazardLevel.rawValue, systemImage: profile.hazardLevel.systemImage)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(hazardTint(profile.hazardLevel))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(hazardTint(profile.hazardLevel).opacity(0.13), in: Capsule())

                        Text("\(profile.fossilLevel.emoji) \(profile.fossilLevel.rawValue)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(BrandColor.tiffanyBlue)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(AppTheme.Colors.mintTintSurface, in: Capsule())

                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(14)
            .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(BrandColor.goldenAmber.opacity(0.32), lineWidth: 0.9)
            }
        }
        .buttonStyle(.plain)
    }

    private func hazardTint(_ level: GeohazardRiskLevel) -> Color {
        switch level {
        case .low: BrandColor.landscapeTeal
        case .moderate: BrandColor.goldenAmber
        case .elevated: BrandColor.portraitCoral
        }
    }
}

// MARK: - 沿途地质、泥石流风险与化石分布详情页

struct TripGeologyView: View {
    let trip: Trip

    @State private var stops: [TripWeatherStop] = []
    @State private var selectedStopID: String?
    @State private var report: TripGeologyReport?
    @State private var isLoading = false

    private var selectedStop: TripWeatherStop? {
        stops.first { $0.id == selectedStopID } ?? stops.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if stops.count > 1 {
                    stopSelectorStrip
                }

                if let report {
                    landformHeroCard(report)
                    geohazardAlertCard(report)
                    fossilSectionCard(report)
                    if !report.features.isEmpty {
                        landformFeaturesSection(report)
                    }
                } else if isLoading {
                    loadingCard
                } else {
                    EmptyStateView(
                        title: "还没有带坐标的行程站点",
                        message: "添加带坐标的景点或住宿后，这里会自动展示沿途地貌、泥石流/落石评估与化石分布。",
                        systemImage: "mountain.2"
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
        .navigationTitle("沿途地质与化石")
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
                            Image(systemName: "mountain.2.fill")
                                .font(.caption2)
                            Text(stop.name)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? .white : .primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            isSelected ? BrandColor.goldenAmber : AppTheme.Colors.cardBackground,
                            in: Capsule()
                        )
                        .overlay {
                            Capsule().stroke(
                                isSelected ? BrandColor.goldenAmber : AppTheme.Colors.border,
                                lineWidth: 0.75
                            )
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - 1. 地貌与基岩 Hero 卡

    private func landformHeroCard(_ report: TripGeologyReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(report.landformBadge)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(BrandColor.mistMint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.16), in: Capsule())

                        if report.isLiveGeologyBacked {
                            Text("Macrostrat / PBDB 实时")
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
                    Image(systemName: "mountain.2.fill")
                        .font(.title2)
                        .foregroundStyle(BrandColor.goldenAmber)
                }
            }

            Text(report.bedrockSummary)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)

            if let unit = report.liveRockUnit {
                HStack(spacing: 8) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.caption)
                        .foregroundStyle(BrandColor.tiffanyBlue)
                    Text("实测岩层：\(unit.unitName) · \(unit.rockType)（\(unit.ageLabel)）")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(2)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(16)
        .background(BrandColor.studioBannerGradient, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(BrandColor.goldenAmber.opacity(0.45), lineWidth: 0.9)
        }
    }

    // MARK: - 2. 泥石流 / 落石 / 地质灾害风险卡

    private func geohazardAlertCard(_ report: TripGeologyReport) -> some View {
        let tint = hazardTint(report.hazardLevel)
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: report.hazardLevel.systemImage)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(tint)
                Text("泥石流 · 落石与地质风险评估")
                    .font(.headline.weight(.bold))
                Spacer()
                Text(report.hazardLevel.rawValue)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(tint.opacity(0.14), in: Capsule())
            }

            if let rainWarning = report.rainAmplifiedWarning {
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: "cloud.heavyrain.fill")
                        .font(.caption)
                        .foregroundStyle(BrandColor.portraitCoral)
                        .padding(.top, 1)
                    Text(rainWarning)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(BrandColor.portraitCoral)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(BrandColor.portraitCoral.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            Text(report.landslideAndRockfallNote)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            if !report.roadAndCliffSafetyTips.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(report.roadAndCliffSafetyTips, id: \.self) { tip in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "shield.lefthalf.filled")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(BrandColor.tiffanyBlue)
                                .padding(.top, 3)
                            Text(tip)
                                .font(.caption)
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(tint.opacity(0.35), lineWidth: 0.9)
        }
    }

    // MARK: - 3. 化石分布与观察指南卡

    private func fossilSectionCard(_ report: TripGeologyReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(report.fossilLevel.emoji)
                    .font(.headline)
                Text("化石分布与古生物记录")
                    .font(.headline.weight(.bold))
                Spacer()
                Text(report.fossilLevel.rawValue)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(fossilTint(report.fossilLevel))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(fossilTint(report.fossilLevel).opacity(0.14), in: Capsule())
            }

            Text(report.fossilSummary)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            if !report.fossils.isEmpty {
                VStack(spacing: 10) {
                    ForEach(report.fossils) { fossil in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(fossil.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text(fossil.ageText)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(BrandColor.tiffanyBlue)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(AppTheme.Colors.mintTintSurface, in: Capsule())
                            }

                            HStack(spacing: 6) {
                                Image(systemName: fossil.isLivePBDB ? "globe.asia.australia.fill" : "mappin.and.ellipse")
                                    .font(.system(size: 10))
                                    .foregroundStyle(BrandColor.goldenAmber)
                                Text(fossil.formationOrLocation)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(AppTheme.Colors.secondaryText)
                            }

                            Text(fossil.detail)
                                .font(.caption)
                                .foregroundStyle(.primary.opacity(0.86))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppTheme.Colors.elevatedBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "info.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(BrandColor.tiffanyBlue)
                    .padding(.top, 2)
                Text("保护提示：国家公园与自然保护区内严禁敲击、挖掘或带走任何化石与岩石样本，拍照留念即可。")
                    .font(.caption2)
                    .foregroundStyle(AppTheme.Colors.secondaryText)
            }
        }
        .padding(14)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AppTheme.Colors.border, lineWidth: 0.75)
        }
    }

    // MARK: - 4. 沿途代表地貌看点

    private func landformFeaturesSection(_ report: TripGeologyReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("沿途标志性地貌看点")
                .font(.headline.weight(.bold))

            ForEach(report.features) { feature in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center, spacing: 8) {
                        Text(feature.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                        Spacer(minLength: 4)
                        Text(feature.ageLabel)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(BrandColor.goldenAmber)
                    }

                    Text("岩性：\(feature.rockType)")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(BrandColor.tiffanyBlue)

                    Text(feature.description)
                        .font(.caption)
                        .foregroundStyle(.primary.opacity(0.88))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(AppTheme.Colors.border, lineWidth: 0.75)
                }
            }
        }
    }

    private var loadingCard: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(BrandColor.goldenAmber)
            Text("正在检索沿途地质地貌、落石风险与化石记录…")
                .font(.subheadline)
                .foregroundStyle(AppTheme.Colors.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func hazardTint(_ level: GeohazardRiskLevel) -> Color {
        switch level {
        case .low: BrandColor.landscapeTeal
        case .moderate: BrandColor.goldenAmber
        case .elevated: BrandColor.portraitCoral
        }
    }

    private func fossilTint(_ level: FossilPresenceLevel) -> Color {
        switch level {
        case .abundant: BrandColor.tiffanyBlue
        case .documented: BrandColor.goldenAmber
        case .rareIgneous: AppTheme.Colors.secondaryText
        }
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
        report = await TripGeologyService.shared.fetchGeologyReport(
            for: stop,
            tripStartDate: trip.startDate,
            tripEndDate: trip.endDate,
            forceRefresh: forceRefresh
        )
    }
}
