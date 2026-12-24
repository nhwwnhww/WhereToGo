import SwiftUI
import UIKit

// MARK: - 旅行详情页天气与穿衣概览卡

struct TripWeatherSummaryCard: View {
    let trip: Trip

    @State private var report: TripWeatherReport?
    @State private var isLoading = false
    @State private var hasLoadedOnce = false

    private var primaryStop: TripWeatherStop? {
        TripWeatherService.weatherStops(for: trip).first
    }

    var body: some View {
        NavigationLink {
            TripWeatherDetailView(trip: trip)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(BrandColor.tiffanyBlue.opacity(0.14))
                            .frame(width: 48, height: 48)

                        if let report {
                            Image(systemName: report.current.symbolName)
                                .symbolRenderingMode(.multicolor)
                                .font(.title2.weight(.semibold))
                        } else if isLoading {
                            ProgressView()
                                .tint(BrandColor.tiffanyBlue)
                        } else {
                            Image(systemName: "cloud.sun.fill")
                                .symbolRenderingMode(.multicolor)
                                .font(.title2.weight(.semibold))
                        }
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text("沿途天气与穿衣")
                                .font(.headline)
                                .foregroundStyle(.primary)

                            if let report {
                                Text(report.source.rawValue)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(BrandColor.tiffanyBlue)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(AppTheme.Colors.mintTintSurface, in: Capsule())
                            }
                        }

                        if let report {
                            let today = report.daily.first
                            let rangeText = today.map { "\(Int($0.lowTempC.rounded()))°–\(Int($0.highTempC.rounded()))°" } ?? ""
                            let rainText = (today?.precipitationProbability ?? 0) >= 25
                                ? " · 降雨 \(today!.precipitationProbability)%"
                                : ""
                            Text("\(report.stop.name) · \(report.current.conditionTitle) \(rangeText)\(rainText)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                                .lineLimit(1)
                        } else {
                            Text(isLoading ? "正在获取目的地实时气象与穿衣建议…" : "点击查看各站天气、10日预报与穿搭指南")
                                .font(.caption)
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 4)

                    if let report {
                        Text("\(Int(report.current.temperatureC.rounded()))°")
                            .font(.title2.monospacedDigit().weight(.bold))
                            .foregroundStyle(.primary)
                    }

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(BrandColor.tiffanyBlue)
                }

                if let report {
                    HStack(spacing: 6) {
                        Image(systemName: "tshirt.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(BrandColor.goldenAmber)
                        Text("穿衣提醒：\(report.todayOutfit.compactSummary)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(AppTheme.Colors.elevatedBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            .padding(14)
            .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(BrandColor.tiffanyBlue.opacity(0.28), lineWidth: 0.9)
            }
        }
        .buttonStyle(.plain)
        .task(id: "\(trip.id.uuidString)-\(trip.places.count)") {
            guard !hasLoadedOnce || report == nil else { return }
            await loadPrimaryWeather()
        }
    }

    @MainActor
    private func loadPrimaryWeather() async {
        isLoading = true
        defer {
            isLoading = false
            hasLoadedOnce = true
        }
        let targetStop: TripWeatherStop?
        if let primaryStop {
            targetStop = primaryStop
        } else {
            targetStop = await TripWeatherService.resolveFallbackStop(for: trip.destination)
        }
        guard let targetStop else { return }
        if let fetched = try? await TripWeatherService.shared.fetchReport(
            for: targetStop,
            tripStartDate: trip.startDate,
            tripEndDate: trip.endDate
        ) {
            report = fetched
        }
    }
}

// MARK: - 两列紧凑版天气与穿衣 Bento 小块

struct TripWeatherBentoTile: View {
    let trip: Trip

    @State private var report: TripWeatherReport?
    @State private var isLoading = false
    @State private var hasLoadedOnce = false

    private var primaryStop: TripWeatherStop? {
        TripWeatherService.weatherStops(for: trip).first
    }

    var body: some View {
        NavigationLink {
            TripWeatherDetailView(trip: trip)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(BrandColor.tiffanyBlue.opacity(0.14))
                            .frame(width: 30, height: 30)

                        if let report {
                            Image(systemName: report.current.symbolName)
                                .symbolRenderingMode(.multicolor)
                                .font(.subheadline.weight(.semibold))
                        } else if isLoading {
                            ProgressView()
                                .scaleEffect(0.7)
                                .tint(BrandColor.tiffanyBlue)
                        } else {
                            Image(systemName: "cloud.sun.fill")
                                .symbolRenderingMode(.multicolor)
                                .font(.subheadline.weight(.semibold))
                        }
                    }

                    Spacer(minLength: 4)

                    if let report {
                        Text("\(Int(report.current.temperatureC.rounded()))° \(report.current.conditionTitle)")
                            .font(.caption.monospacedDigit().weight(.bold))
                            .foregroundStyle(BrandColor.tiffanyBlue)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    } else {
                        Text(isLoading ? "加载中" : "实时气象")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(BrandColor.tiffanyBlue)
                    }
                }

                Spacer(minLength: 2)

                Text("天气与穿衣")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)

                Text(report?.todayOutfit.compactSummary ?? "10日预报 · 穿搭与防雨提醒")
                    .font(.caption2)
                    .foregroundStyle(AppTheme.Colors.secondaryText)
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(BrandColor.tiffanyBlue.opacity(0.32), lineWidth: 0.85)
            }
        }
        .buttonStyle(.plain)
        .task(id: "\(trip.id.uuidString)-\(trip.places.count)") {
            guard !hasLoadedOnce || report == nil else { return }
            await loadPrimaryWeather()
        }
    }

    @MainActor
    private func loadPrimaryWeather() async {
        isLoading = true
        defer {
            isLoading = false
            hasLoadedOnce = true
        }
        let targetStop: TripWeatherStop?
        if let primaryStop {
            targetStop = primaryStop
        } else {
            targetStop = await TripWeatherService.resolveFallbackStop(for: trip.destination)
        }
        guard let targetStop else { return }
        if let fetched = try? await TripWeatherService.shared.fetchReport(
            for: targetStop,
            tripStartDate: trip.startDate,
            tripEndDate: trip.endDate
        ) {
            report = fetched
        }
    }
}

// MARK: - 行程天气与穿衣详情页

struct TripWeatherDetailView: View {
    @Environment(\.openURL) private var openURL

    let trip: Trip

    @State private var stops: [TripWeatherStop] = []
    @State private var selectedStopID: String?
    @State private var report: TripWeatherReport?
    @State private var isLoading = false
    @State private var errorMessage: String?

    private var selectedStop: TripWeatherStop? {
        stops.first { $0.id == selectedStopID } ?? stops.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if stops.count > 1 {
                    stopSelectorStrip
                }

                if isLoading && report == nil {
                    loadingCard
                } else if let report {
                    currentWeatherHero(report)
                    outfitRecommendationCard(report)
                    dailyForecastSection(report)
                    appleWeatherFooter(report)
                } else if let errorMessage {
                    EmptyStateView(
                        title: "暂时无法获取天气",
                        message: errorMessage,
                        systemImage: "cloud.slash"
                    )
                    .padding(.top, 32)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
        .refreshable {
            await loadSelectedStop(forceRefresh: true)
        }
        .navigationTitle("天气与穿衣")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppTheme.Colors.screenBackground)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    openAppleWeatherApp()
                } label: {
                    Label("Apple 天气", systemImage: "cloud.sun.fill")
                        .font(.caption.weight(.semibold))
                }
                .accessibilityLabel("打开 Apple 天气")
            }
        }
        .task {
            await initializeStopsAndLoad()
        }
    }

    // MARK: - 站点切换条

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
                            Image(systemName: "mappin.circle.fill")
                                .font(.caption2)
                            Text(stop.name)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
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

    // MARK: - 当前天气 Hero 卡

    private func currentWeatherHero(_ report: TripWeatherReport) -> some View {
        let today = report.daily.first
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(report.stop.name)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)
                        Text(report.isFromOfflineCache ? "离线缓存" : report.source.rawValue)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(report.isFromOfflineCache ? BrandColor.goldenAmber : BrandColor.mistMint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.14), in: Capsule())
                    }

                    Text(
                        report.isFromOfflineCache
                            ? "\(report.current.conditionTitle) · 缓存于 \(report.fetchedAt.formatted(.dateTime.month(.twoDigits).day(.twoDigits).hour().minute()))"
                            : report.current.conditionTitle
                    )
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                }

                Spacer()

                Image(systemName: report.current.symbolName)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 42))
            }

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(Int(report.current.temperatureC.rounded()))°")
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                VStack(alignment: .leading, spacing: 3) {
                    Text("体感 \(Int(report.current.apparentTemperatureC.rounded()))°")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.88))
                    if let today {
                        Text("最高 \(Int(today.highTempC.rounded()))° · 最低 \(Int(today.lowTempC.rounded()))°")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(BrandColor.mistMint)
                    }
                }
                Spacer()
            }

            // 4项实况指标
            HStack(spacing: 0) {
                weatherMetricCell(icon: "humidity.fill", label: "湿度", value: "\(report.current.humidityPercent)%")
                weatherDivider
                weatherMetricCell(icon: "wind", label: "风速", value: "\(Int(report.current.windSpeedKmh.rounded())) km/h")
                weatherDivider
                weatherMetricCell(icon: "sun.max.fill", label: "紫外线", value: "UV \(report.current.uvIndex)")
                weatherDivider
                weatherMetricCell(icon: "drop.fill", label: "降雨概率", value: "\(today?.precipitationProbability ?? 0)%")
            }
            .padding(.vertical, 10)
            .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .padding(16)
        .background(BrandColor.studioBannerGradient, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(BrandColor.tiffanyBlue.opacity(0.45), lineWidth: 0.9)
        }
    }

    private func weatherMetricCell(icon: String, label: String, value: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(BrandColor.mistMint)
            Text(value)
                .font(.caption.monospacedDigit().weight(.bold))
                .foregroundStyle(.white)
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.72))
        }
        .frame(maxWidth: .infinity)
    }

    private var weatherDivider: some View {
        Rectangle()
            .fill(.white.opacity(0.16))
            .frame(width: 0.75, height: 28)
    }

    // MARK: - 穿衣与随身装备建议卡

    private func outfitRecommendationCard(_ report: TripWeatherReport) -> some View {
        let advice = report.todayOutfit
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "tshirt.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(BrandColor.goldenAmber)
                Text("今日穿衣与装备建议")
                    .font(.headline.weight(.bold))
                Spacer()
            }

            Text(advice.headline)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(BrandColor.tiffanyBlue)

            VStack(alignment: .leading, spacing: 8) {
                outfitLayerRow(tag: "内层", text: advice.baseLayer)
                outfitLayerRow(tag: "中层", text: advice.midLayer)
                outfitLayerRow(tag: "外层", text: advice.outerLayer)
                outfitLayerRow(tag: "鞋裤", text: advice.bottomAndShoes)
            }

            // 装备提醒标签
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(advice.gearTags, id: \.self) { tag in
                        Text(tag)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(AppTheme.Colors.elevatedBackground, in: Capsule())
                            .overlay {
                                Capsule().stroke(BrandColor.goldenAmber.opacity(0.4), lineWidth: 0.75)
                            }
                    }
                }
            }

            if let tripWindowSummary = report.tripWindowSummary {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "suitcase.rolling.fill")
                        .font(.caption)
                        .foregroundStyle(BrandColor.tiffanyBlue)
                        .padding(.top, 2)
                    Text("整段打包参考：\(tripWindowSummary)")
                        .font(.caption)
                        .foregroundStyle(AppTheme.Colors.secondaryText)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.Colors.mintTintSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(14)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AppTheme.Colors.border, lineWidth: 0.75)
        }
    }

    private func outfitLayerRow(tag: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(tag)
                .font(.caption2.weight(.bold))
                .foregroundStyle(BrandColor.tiffanyBlue)
                .frame(width: 34)
                .padding(.vertical, 3)
                .background(AppTheme.Colors.mintTintSurface, in: RoundedRectangle(cornerRadius: 6, style: .continuous))

            Text(text)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - 10 日逐日预报 + 每日穿衣标签

    private func dailyForecastSection(_ report: TripWeatherReport) -> some View {
        let minAll = report.daily.map(\.lowTempC).min() ?? 0
        let maxAll = report.daily.map(\.highTempC).max() ?? 30
        let span = max(maxAll - minAll, 1)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("未来 \(report.daily.count) 天预报与每日穿搭")
                    .font(.headline.weight(.bold))
                Spacer()
                Text("高亮为行程日")
                    .font(.caption2)
                    .foregroundStyle(BrandColor.tiffanyBlue)
            }

            VStack(spacing: 0) {
                ForEach(Array(report.daily.enumerated()), id: \.element.id) { idx, day in
                    let tripDayTag = tripDayLabel(for: day.date)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(dayTitle(day.date, index: idx))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                if let tripDayTag {
                                    Text(tripDayTag)
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(BrandColor.tiffanyBlue)
                                }
                            }
                            .frame(width: 64, alignment: .leading)

                            Image(systemName: day.symbolName)
                                .symbolRenderingMode(.multicolor)
                                .font(.body)
                                .frame(width: 24)

                            if day.precipitationProbability >= 20 {
                                Text("\(day.precipitationProbability)%")
                                    .font(.caption2.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(BrandColor.tiffanyBlue)
                                    .frame(width: 32, alignment: .trailing)
                            } else {
                                Text(" ")
                                    .frame(width: 32)
                            }

                            Text("\(Int(day.lowTempC.rounded()))°")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                                .frame(width: 28, alignment: .trailing)

                            GeometryReader { geo in
                                let startFrac = CGFloat((day.lowTempC - minAll) / span)
                                let endFrac = CGFloat((day.highTempC - minAll) / span)
                                let barWidth = max(10, geo.size.width * (endFrac - startFrac))
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(AppTheme.Colors.elevatedBackground)
                                    Capsule()
                                        .fill(
                                            LinearGradient(
                                                colors: [BrandColor.tiffanyBlue, BrandColor.goldenAmber],
                                                startPoint: .leading,
                                                endPoint: .trailing
                                            )
                                        )
                                        .frame(width: barWidth)
                                        .offset(x: geo.size.width * startFrac)
                                }
                            }
                            .frame(height: 5)

                            Text("\(Int(day.highTempC.rounded()))°")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.primary)
                                .frame(width: 28, alignment: .trailing)
                        }

                        HStack(spacing: 6) {
                            Text(day.conditionTitle)
                                .font(.caption2)
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                            Text("·")
                                .font(.caption2)
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                            Text(day.outfitTag)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(tripDayTag != nil ? BrandColor.tiffanyBlue : AppTheme.Colors.secondaryText)
                        }
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)
                    .background(tripDayTag != nil ? BrandColor.tiffanyBlue.opacity(0.06) : Color.clear)

                    if idx < report.daily.count - 1 {
                        Divider().padding(.horizontal, 12)
                    }
                }
            }
            .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(AppTheme.Colors.border, lineWidth: 0.75)
            }
        }
    }

    // MARK: - 底部 Apple 天气直达与来源说明

    private func appleWeatherFooter(_ report: TripWeatherReport) -> some View {
        VStack(spacing: 10) {
            Button {
                openAppleWeatherApp()
            } label: {
                Label("在 Apple 自带「天气」App 中查看", systemImage: "arrow.up.forward.app.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(BrandColor.tiffanyBlue)

            HStack(spacing: 6) {
                Image(systemName: report.source.isAppleWeather ? "applelogo" : "antenna.radiowaves.left.and.right")
                    .font(.caption2)
                Text(
                    report.source.isAppleWeather
                        ? "数据来自 Apple WeatherKit · 与系统天气同源"
                        : "已启用免配置实时气象源（在 Xcode 开启 WeatherKit 权限后自动切换 Apple WeatherKit）"
                )
                .font(.caption2)
            }
            .foregroundStyle(AppTheme.Colors.secondaryText)
            .multilineTextAlignment(.center)
        }
        .padding(.top, 4)
    }

    private var loadingCard: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(BrandColor.tiffanyBlue)
            Text("正在加载沿途实时天气与穿衣建议…")
                .font(.subheadline)
                .foregroundStyle(AppTheme.Colors.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - 辅助方法

    private func dayTitle(_ date: Date, index: Int) -> String {
        if index == 0 { return "今天" }
        if index == 1 { return "明天" }
        return date.formatted(.dateTime.month(.twoDigits).day(.twoDigits))
    }

    private func tripDayLabel(for date: Date) -> String? {
        let cal = Calendar.current
        let target = cal.startOfDay(for: date)
        let start = cal.startOfDay(for: trip.startDate)
        let end = cal.startOfDay(for: trip.endDate)
        guard target >= start && target <= end else { return nil }
        let offset = (cal.dateComponents([.day], from: start, to: target).day ?? 0) + 1
        return "行程 D\(offset)"
    }

    private func openAppleWeatherApp() {
        if let weatherScheme = URL(string: "weather://"), UIApplication.shared.canOpenURL(weatherScheme) {
            openURL(weatherScheme)
        } else if let webURL = URL(string: "https://weather.apple.com") {
            openURL(webURL)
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
        guard let stop = selectedStop else {
            errorMessage = "当前行程还没有带坐标的地点或目的地名称。"
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            report = try await TripWeatherService.shared.fetchReport(
                for: stop,
                tripStartDate: trip.startDate,
                tripEndDate: trip.endDate,
                forceRefresh: forceRefresh
            )
        } catch {
            errorMessage = "请检查网络连接后下拉重试。"
        }
    }
}
