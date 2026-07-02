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
    case trips
    case settings

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .trips:
            "旅行"
        case .settings:
            "设置"
        }
    }
}

struct SettingsView: View {
    @AppStorage(AppPreferences.defaultCurrencyCodeKey) private var defaultCurrencyCode = AppPreferences.defaultCurrencyCode
    @AppStorage(AppPreferences.showCompletedTripsKey) private var showCompletedTrips = true
    @AppStorage(AppPreferences.defaultLaunchTabKey) private var defaultLaunchTab = AppLaunchTab.trips.rawValue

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
            }

            Section("外观") {
                LabeledContent("App 外观") {
                    Text("跟随系统")
                        .foregroundStyle(.secondary)
                }

                Text("暂时不实现强制切换。App 会使用系统的浅色或深色外观设置。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("App 信息") {
                LabeledContent("App 名称", value: appName)
                LabeledContent("MVP 版本号", value: mvpVersionText)

                SettingsInfoRow(
                    title: "本地存储说明",
                    message: "行程、地点、消费、照片和笔记保存在本机 App 数据中。"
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
                defaultLaunchTab = AppLaunchTab.trips.rawValue
            }
        }
    }

    private var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "玩啥儿"
    }

    private var mvpVersionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        return "MVP \(version)"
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
