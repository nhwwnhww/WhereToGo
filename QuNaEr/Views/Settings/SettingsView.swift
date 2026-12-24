import SwiftUI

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
    @AppStorage(AppPreferences.defaultCurrencyCodeKey) private var defaultCurrencyCode = AppPreferences.defaultCurrencyCode
    @AppStorage(AppPreferences.showCompletedTripsKey) private var showCompletedTrips = true
    @AppStorage(AppPreferences.defaultLaunchTabKey) private var defaultLaunchTab = AppLaunchTab.explore.rawValue
    @AppStorage(MapNavigationService.preferenceKey) private var preferredNavigationMap = NavigationMapPreference.askEveryTime.rawValue
    @AppStorage(AIConfigStore.geminiAPIKeyStorageKey) private var geminiAPIKey = ""
    @AppStorage(AIConfigStore.geminiModelStorageKey) private var geminiModel = AIConfigStore.defaultModel

    var body: some View {
        Form {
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

            Section("外观") {
                LabeledContent("App 外观") {
                    Text("跟随系统")
                        .foregroundStyle(.secondary)
                }

                Text("App 会跟随系统的浅色或深色外观设置。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("App 信息") {
                LabeledContent("App 名称", value: appName)
                LabeledContent("版本号", value: mvpVersionText)

                SettingsInfoRow(
                    title: "本地存储说明",
                    message: "行程、地点、机位、分账、消费、照片和笔记保存在本机 App 数据中。"
                )

                SettingsInfoRow(
                    title: "隐私说明",
                    message: "数据默认保存在设备本地，不上传云端。"
                )
            }
        }
        .navigationTitle("设置")
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(AppTheme.Colors.screenBackground)
        .onChange(of: defaultCurrencyCode) { _, newValue in
            defaultCurrencyCode = AppPreferences.normalizedCurrencyCode(newValue)
        }
        .onChange(of: defaultLaunchTab) { _, newValue in
            if AppLaunchTab(rawValue: newValue) == nil {
                defaultLaunchTab = AppLaunchTab.explore.rawValue
            }
        }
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
}
