import CoreLocation
import SwiftUI

struct ContextRadarSheet: View {
    let recommendation: ContextRadarRecommendation
    let onApplyMode: (ExploreMode) -> Void
    let onNavigateStop: (RadarRouteStop) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .font(.title3)
                                .foregroundStyle(BrandColor.goldenAmber)
                            Text(recommendation.headline)
                                .font(.headline)
                        }

                        Text(recommendation.summary)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        Button {
                            onApplyMode(recommendation.recommendedMode)
                            dismiss()
                        } label: {
                            Label("切换到「\(recommendation.recommendedMode.displayName)」视图", systemImage: recommendation.recommendedMode.systemImage)
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(recommendation.recommendedMode.tintColor)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("当下行动建议")
                }

                if !recommendation.routeStops.isEmpty {
                    Section("推荐顺路站点") {
                        ForEach(recommendation.routeStops) { stop in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(stop.name)
                                        .font(.subheadline.weight(.semibold))
                                    HStack(spacing: 6) {
                                        Text(stop.roleLabel)
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(BrandColor.primaryBlue)
                                        if let dist = stop.distanceText {
                                            Text("· \(dist)")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                Spacer()
                                Button {
                                    onNavigateStop(stop)
                                } label: {
                                    Label("导航", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        }
                    }
                }

                if let weather = recommendation.weather {
                    Section("实时天气与摄影条件") {
                        HStack {
                            Label("\(weather.conditionTitle) · \(Int(weather.temperatureC.rounded()))°C", systemImage: weather.systemImage)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("云量 \(weather.cloudCoverPercent)% · 降雨 \(weather.precipitationProbability)%")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(weather.photographyWeatherHint)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("今日黄金与蓝调时刻") {
                    LabeledContent("当前太阳方位", value: "\(recommendation.solar.compassDirection) (\(Int(recommendation.solar.azimuthDegrees.rounded()))°)")
                    if let morningBlue = recommendation.solar.morningBlueStart {
                        LabeledContent("清晨蓝调", value: timeString(morningBlue))
                    }
                    if let sunrise = recommendation.solar.sunrise {
                        LabeledContent("日出", value: timeString(sunrise))
                    }
                    if let eveningGolden = recommendation.solar.eveningGoldenStart {
                        LabeledContent("傍晚黄金开始", value: timeString(eveningGolden))
                    }
                    if let sunset = recommendation.solar.sunset {
                        LabeledContent("日落", value: timeString(sunset))
                    }
                    if let eveningBlue = recommendation.solar.eveningBlueEnd {
                        LabeledContent("傍晚蓝调结束", value: timeString(eveningBlue))
                    }
                }
            }
            .navigationTitle("场景雷达")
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
