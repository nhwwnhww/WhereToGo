import CoreLocation
import SwiftData
import SwiftUI
import UIKit

enum AppPreferences {
    static let defaultCurrencyCodeKey = "defaultCurrencyCode"
    static let showCompletedTripsKey = "showCompletedTrips"
    static let defaultLaunchTabKey = "defaultLaunchTab"

    static let defaultCurrencyCode = "AUD"
    static let supportedCurrencyCodes = ["AUD", "CNY", "USD", "JPY", "EUR", "GBP"]

    static func normalizedCurrencyCode(_ code: String) -> String {
        let uppercasedCode = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return supportedCurrencyCodes.contains(uppercasedCode) ? uppercasedCode : defaultCurrencyCode
    }
}

enum AppLaunchTab: String, CaseIterable, Identifiable {
    case explore
    case trips
    case spots
    case settings

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .explore:
            "探索"
        case .trips:
            "旅行"
        case .spots:
            "机位"
        case .settings:
            "设置"
        }
    }
}

struct SettingsView: View {
    @Environment(\.openURL) private var openURL
    @Query(sort: \Trip.startDate, order: .reverse) private var trips: [Trip]
    @ObservedObject private var networkMonitor = NetworkMonitor.shared
    @StateObject private var locationService = LocationService()

    @AppStorage(AppPreferences.defaultCurrencyCodeKey) private var defaultCurrencyCode = AppPreferences.defaultCurrencyCode
    @AppStorage(AppPreferences.showCompletedTripsKey) private var showCompletedTrips = true
    @AppStorage(AppPreferences.defaultLaunchTabKey) private var defaultLaunchTab = AppLaunchTab.explore.rawValue
    @AppStorage(MapNavigationService.preferenceKey) private var preferredNavigationMap = NavigationMapPreference.askEveryTime.rawValue
    @AppStorage(AIConfigStore.geminiAPIKeyStorageKey) private var geminiAPIKey = ""
    @AppStorage(AIConfigStore.geminiModelStorageKey) private var geminiModel = AIConfigStore.defaultModel
    @AppStorage(OfflineCacheManager.autoCacheEnabledKey) private var autoOfflineCacheEnabled = true

    @State private var cacheStats: OfflineCacheStats = .empty
    @State private var isPrecaching: Bool = false
    @State private var precacheProgress: Double = 0
    @State private var precacheStatusText: String = ""
    @State private var precacheResultMessage: String?
    @State private var showClearCacheAlert: Bool = false
    @State private var showCacheClearedToast: Bool = false

    var body: some View {
        Form {
            preferencesSection
            offlineCacheSection
            aiConfigSection
            appearanceSection
            appInfoSection
        }
        .navigationTitle("设置")
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(AppTheme.Colors.screenBackground)
        .task {
            await refreshCacheStatsAsync()
        }
        .onChange(of: defaultCurrencyCode) { _, newValue in
            defaultCurrencyCode = AppPreferences.normalizedCurrencyCode(newValue)
        }
        .onChange(of: defaultLaunchTab) { _, newValue in
            if AppLaunchTab(rawValue: newValue) == nil {
                defaultLaunchTab = AppLaunchTab.explore.rawValue
            }
        }
        .alert("确认清除 App 缓存？", isPresented: $showClearCacheAlert) {
            Button("取消", role: .cancel) {}
            Button("确认清除", role: .destructive) {
                Task { await clearOfflineCache() }
            }
        } message: {
            Text("将释放 \(cacheStats.formattedTotal) 离线缓存（天气预报、路线折线、地图快照与网络缓存）。你的行程、账单、照片、笔记和向导进度不会被删除。")
        }
    }

    @ViewBuilder
    private var preferencesSection: some View {
        Section("偏好设置") {
            Picker("默认币种", selection: $defaultCurrencyCode) {
                ForEach(AppPreferences.supportedCurrencyCodes, id: \.self) { code in
                    Text(code).tag(code)
                }
            }
            .accessibilityLabel("默认币种")

            Toggle("显示已结束旅行", isOn: $showCompletedTrips)
                .accessibilityLabel("显示已结束旅行")

            Picker("默认启动页", selection: $defaultLaunchTab) {
                ForEach(AppLaunchTab.allCases) { tab in
                    Text(tab.displayName).tag(tab.rawValue)
                }
            }
            .accessibilityLabel("默认启动页")

            Picker("导航地图", selection: $preferredNavigationMap) {
                ForEach(NavigationMapPreference.allCases) { option in
                    Text(option.displayName).tag(option.rawValue)
                }
            }
            .accessibilityLabel("导航地图")
        }
    }

    @ViewBuilder
    private var offlineCacheSection: some View {
        Section {
            networkStatusRow
            gpsStatusRow

            Toggle("在线时自动保存离线缓存", isOn: $autoOfflineCacheEnabled)

            precacheActionRow

            if isPrecaching {
                ProgressView(value: precacheProgress)
                    .tint(BrandColor.tiffanyBlue)
            }

            if let precacheResultMessage {
                Label(precacheResultMessage, systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(BrandColor.tiffanyBlue)
            }

            offlineMapGuideLink
            cacheUsageRow
            clearCacheButton
        } header: {
            Text("离线模式与缓存管理")
        } footer: {
            Text("GPS 仅依赖卫星信号，无网时定位、距离测算与方位角均保持正常。清除缓存只会删除天气、路线与地图快照等临时缓存，不会删除行程、账单、照片、笔记和向导打卡记录。")
        }
    }

    private var networkStatusRow: some View {
        let dotColor: Color = networkMonitor.isOnline ? BrandColor.tiffanyBlue : BrandColor.goldenAmber
        let textColor: Color = networkMonitor.isOnline ? Color.secondary : BrandColor.goldenAmber
        let statusText = networkMonitor.isOnline ? "在线（\(networkMonitor.interfaceSummary)）" : "离线模式"

        return LabeledContent("当前网络") {
            HStack(spacing: 6) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 8, height: 8)
                Text(statusText)
                    .foregroundStyle(textColor)
            }
        }
    }

    private var gpsStatusRow: some View {
        let iconColor: Color = locationService.isAuthorized ? BrandColor.tiffanyBlue : Color.orange
        let textColor: Color = locationService.isAuthorized ? Color.secondary : Color.orange
        let iconName = locationService.isAuthorized ? "location.fill" : "location.slash"

        return LabeledContent("卫星 GPS 定位") {
            HStack(spacing: 6) {
                Image(systemName: iconName)
                    .font(.caption)
                    .foregroundStyle(iconColor)
                Text(gpsStatusText)
                    .foregroundStyle(textColor)
            }
        }
    }

    private var precacheActionRow: some View {
        Button {
            Task { await runPrecacheAllTrips() }
        } label: {
            HStack(spacing: 10) {
                if isPrecaching {
                    ProgressView()
                        .controlSize(.small)
                        .tint(BrandColor.tiffanyBlue)
                } else {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(BrandColor.tiffanyBlue)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(isPrecaching ? "正在缓存行程离线包…" : "提前缓存行程数据（离线可用）")
                        .foregroundStyle(.primary)
                    Text(isPrecaching ? precacheStatusText : "保存天气预报、驾车路线折线与轻量地图快照")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .disabled(isPrecaching || !networkMonitor.isOnline || trips.isEmpty)
    }

    private var offlineMapGuideLink: some View {
        NavigationLink {
            OfflineMapGuideView()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "map.fill")
                    .foregroundStyle(BrandColor.tiffanyBlue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("离线地图提前下载说明")
                        .foregroundStyle(.primary)
                    Text("在 Apple 地图预下载目的地，断网可完整缩放导航")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var cacheUsageRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("已占用 App 缓存")
                    .font(.subheadline)
                Spacer()
                Text(cacheStats.formattedTotal)
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(BrandColor.tiffanyBlue)
            }

            Text(cacheBreakdownText)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let lastUpdatedAt = cacheStats.lastUpdatedAt {
                Text("上次预缓存：\(lastUpdatedAt.formatted(.dateTime.month(.twoDigits).day(.twoDigits).hour().minute()))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private var clearCacheButton: some View {
        Button(role: .destructive) {
            showClearCacheAlert = true
        } label: {
            HStack {
                Image(systemName: "trash")
                Text(showCacheClearedToast ? "缓存已清除" : "清除 App 缓存")
            }
        }
        .disabled(isPrecaching || cacheStats.totalBytes == 0)
    }

    @ViewBuilder
    private var aiConfigSection: some View {
        Section {
            SecureField("Gemini API Key（可选）", text: $geminiAPIKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            TextField("模型名称", text: $geminiModel)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        } header: {
            Text("AI 增强配置（可选）")
        } footer: {
            Text("不填 Key 也可离线使用本地小票 OCR、语音速记与场景雷达；填入后将在 Phase 4 取景小助手中启用多模态构图建议。Key 仅保存在本机。")
        }
    }

    @ViewBuilder
    private var appearanceSection: some View {
        Section("外观") {
            LabeledContent("App 外观") {
                Text("跟随系统")
                    .foregroundStyle(.secondary)
            }

            Text("App 会跟随系统的浅色或深色外观设置。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var appInfoSection: some View {
        Section("App 信息") {
            LabeledContent("App 名称", value: appName)
            LabeledContent("版本号", value: mvpVersionText)

            SettingsInfoRow(
                title: "本地存储说明",
                message: "行程、地点、机位、分账、消费、照片和笔记保存在本机 App 数据中，断网可正常打开。"
            )

            SettingsInfoRow(
                title: "隐私说明",
                message: "数据默认保存在设备本地，不上传云端。"
            )
        }
    }

    private var gpsStatusText: String {
        switch locationService.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            return "就绪（离线可用）"
        case .notDetermined:
            return "未授权"
        case .denied, .restricted:
            return "已关闭（请在系统设置开启）"
        @unknown default:
            return "就绪"
        }
    }

    private var cacheBreakdownText: String {
        let weatherStr = OfflineCacheStats.formatBytes(cacheStats.weatherBytes)
        let routeStr = OfflineCacheStats.formatBytes(cacheStats.routeBytes + cacheStats.mapSnapshotBytes)
        let urlStr = OfflineCacheStats.formatBytes(cacheStats.urlCacheBytes)
        return "天气 \(cacheStats.weatherCount) 站 (\(weatherStr)) · 路线/快照 \(cacheStats.routeCount + cacheStats.mapSnapshotCount) 项 (\(routeStr)) · 其他 \(urlStr)"
    }

    @MainActor
    private func refreshCacheStatsAsync() async {
        cacheStats = await OfflineCacheManager.shared.computeStatsAsync()
    }

    @MainActor
    private func runPrecacheAllTrips() async {
        guard !isPrecaching else { return }
        isPrecaching = true
        precacheProgress = 0.05
        precacheResultMessage = nil
        showCacheClearedToast = false
        defer { isPrecaching = false }

        let summary = await OfflineCacheManager.shared.precacheTrips(trips) { progress, status in
            self.precacheProgress = progress
            self.precacheStatusText = status
        }
        await refreshCacheStatsAsync()
        precacheResultMessage = "已缓存 \(summary.cachedWeatherCount) 站天气、\(summary.cachedRouteLegCount) 段路线与 \(summary.cachedSnapshotCount) 张地图快照（共 \(cacheStats.formattedTotal)）"
    }

    @MainActor
    private func clearOfflineCache() async {
        await OfflineCacheManager.shared.clearAllCache()
        precacheResultMessage = nil
        await refreshCacheStatsAsync()
        showCacheClearedToast = true
        try? await Task.sleep(nanoseconds: 2_500_000_000)
        showCacheClearedToast = false
    }

    private var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "玩啥儿"
    }

    private var mvpVersionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.0"
        return "v\(version)"
    }
}

// MARK: - 离线地图提前下载说明页

private struct OfflineMapGuideView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Label("为什么建议提前下载离线地图？", systemImage: "antenna.radiowaves.left.and.right.slash")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(BrandColor.tiffanyBlue)

                    Text("塔斯马尼亚山区、国家公园与海岛（如摇篮山、玛丽亚岛、塔斯曼半岛）常出现无蜂窝信号区。提前在系统下载 Apple 离线地图后，WhereToGo 内置的交互地图与导航在断网时依然可以清晰缩放、查看路网并正常导引。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(alignment: .leading, spacing: 12) {
                    Text("Apple 地图离线下载步骤")
                        .font(.headline.weight(.bold))

                    guideStepRow(number: "1", title: "打开 iPhone 自带「地图」App", detail: "点击下方按钮可直接跳转至 Apple 地图。")
                    guideStepRow(number: "2", title: "进入「离线地图」", detail: "点击搜索栏右侧的个人头像 → 选择「离线地图」。")
                    guideStepRow(number: "3", title: "框选并下载目的地", detail: "点「下载新地图」，搜索「Tasmania / 塔斯马尼亚」并拉大选框覆盖全岛（约 250–400 MB），在 Wi-Fi 下下载。")
                    guideStepRow(number: "4", title: "开启「自动更新」与「仅使用离线地图」（可选）", detail: "出行期间即使遇到弱信号，也不会因为加载在线瓦片而卡顿。")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(alignment: .leading, spacing: 8) {
                    Label("卫星 GPS 离线始终可用", systemImage: "location.north.circle.fill")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(BrandColor.goldenAmber)

                    Text("iPhone 内置 GPS 芯片直接接收卫星信号，无需蜂窝流量或 Wi-Fi。即使全程开启飞行模式（或进入无信号山区），地图上的蓝色当前位置点、到各景点的实时距离以及摄影机位方位角都会保持正常工作。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Button {
                    if let url = URL(string: "maps://") {
                        openURL(url)
                    }
                } label: {
                    Label("打开 Apple「地图」去下载离线地图", systemImage: "map.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                }
                .buttonStyle(.borderedProminent)
                .tint(BrandColor.tiffanyBlue)
            }
            .padding(16)
            .padding(.bottom, 32)
        }
        .navigationTitle("离线地图说明")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppTheme.Colors.screenBackground)
    }

    private func guideStepRow(number: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(BrandColor.tiffanyBlue, in: Circle())
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct SettingsInfoRow: View {
    let title: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
    .modelContainer(PreviewModelContainer.shared)
}
