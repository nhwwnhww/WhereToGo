import SwiftUI
import UIKit

// MARK: - 旅行主页「向导模式」入口卡片

struct TripGuideSummaryCard: View {
    let trip: Trip

    @State private var checkedIDs: Set<String> = []

    private var sections: [TripGuideStopSection] {
        TripGuideService.buildGuideSections(for: trip)
    }

    private var totalItems: Int {
        sections.reduce(0) { $0 + $1.items.count }
    }

    private var completedItems: Int {
        sections.reduce(0) { acc, sec in
            acc + sec.items.filter { checkedIDs.contains($0.id) }.count
        }
    }

    var body: some View {
        NavigationLink {
            TripGuideModeView(trip: trip)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(BrandColor.tiffanyBlue.opacity(0.16))
                            .frame(width: 48, height: 48)
                        Image(systemName: "safari.fill")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(BrandColor.tiffanyBlue)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text("行程向导模式")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("行前预记清单")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(BrandColor.tiffanyBlue)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(AppTheme.Colors.mintTintSurface, in: Capsule())
                        }

                        Text(
                            totalItems > 0
                                ? "已为你整理 \(sections.count) 个大区 · 鸟兽 / 地貌化石 / 特色美食（已打卡 \(completedItems)/\(totalItems)）"
                                : "添加带坐标的行程地点后，自动生成专属向导清单"
                        )
                        .font(.caption)
                        .foregroundStyle(AppTheme.Colors.secondaryText)
                        .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(BrandColor.tiffanyBlue)
                }

                if totalItems > 0 {
                    HStack(spacing: 6) {
                        guideMiniChip("🐦 奇异动植物")
                        guideMiniChip("🪨 地貌与化石")
                        guideMiniChip("🍽️ 特色美食")
                        guideMiniChip("✨ 当地特色")
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(14)
            .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(BrandColor.tiffanyBlue.opacity(0.32), lineWidth: 0.95)
            }
        }
        .buttonStyle(.plain)
        .onAppear {
            checkedIDs = TripGuideService.loadCheckedIDs(for: trip.id)
        }
    }

    private func guideMiniChip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.primary.opacity(0.85))
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(AppTheme.Colors.elevatedBackground, in: Capsule())
    }
}

// MARK: - 行程向导模式完整页面

struct TripGuideModeView: View {
    let trip: Trip

    @State private var selectedCategory: GuideItemCategory = .all
    @State private var selectedStopID: String? = nil // nil 表示查看全程所有站
    @State private var checkedIDs: Set<String> = []

    private var allSections: [TripGuideStopSection] {
        TripGuideService.buildGuideSections(for: trip)
    }

    private var visibleSections: [TripGuideStopSection] {
        let byStop = selectedStopID == nil
            ? allSections
            : allSections.filter { $0.id == selectedStopID }

        if selectedCategory == .all {
            return byStop
        }
        return byStop.compactMap { section in
            let filtered = section.items.filter { $0.category == selectedCategory }
            guard !filtered.isEmpty else { return nil }
            return TripGuideStopSection(
                id: section.id,
                stop: section.stop,
                dayBadge: section.dayBadge,
                briefIntro: section.briefIntro,
                items: filtered
            )
        }
    }

    private var totalCount: Int {
        allSections.reduce(0) { $0 + $1.items.count }
    }

    private var checkedCount: Int {
        allSections.reduce(0) { acc, sec in
            acc + sec.items.filter { checkedIDs.contains($0.id) }.count
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if allSections.isEmpty {
                    EmptyStateView(
                        title: "还没有可生成向导清单的站点",
                        message: "给行程添加带坐标的景点或住宿后，这里会自动按站为你准备动植物、地貌化石、美食和当地特色清单。",
                        systemImage: "safari"
                    )
                    .padding(.top, 40)
                } else {
                    guideHeaderCard
                    stopFilterBar
                    categoryFilterBar

                    ForEach(visibleSections) { section in
                        stopGuideSectionView(section)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
        .navigationTitle("行程向导模式")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppTheme.Colors.screenBackground)
        .onAppear {
            checkedIDs = TripGuideService.loadCheckedIDs(for: trip.id)
        }
    }

    // MARK: - 顶部进度与快捷入口卡

    private var guideHeaderCard: some View {
        let progress = totalCount > 0 ? Double(checkedCount) / Double(totalCount) : 0
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(trip.name) · 专属向导")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                    Text("出发前先扫一眼，路上看到奇异动植物、地貌化石和地道美食都不会错过。")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.86))
                }
                Spacer()
                Text("\(checkedCount)/\(totalCount)")
                    .font(.headline.monospacedDigit().weight(.bold))
                    .foregroundStyle(BrandColor.mistMint)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18))
                    Capsule()
                        .fill(BrandColor.tiffanyBlue)
                        .frame(width: max(8, geo.size.width * progress))
                        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: progress)
                }
            }
            .frame(height: 6)

            // 三个深度专题直达入口
            HStack(spacing: 8) {
                NavigationLink {
                    TripWeatherDetailView(trip: trip)
                } label: {
                    quickModulePill(icon: "cloud.sun.fill", title: "天气穿衣")
                }
                .buttonStyle(.plain)

                NavigationLink {
                    TripEcosystemView(trip: trip)
                } label: {
                    quickModulePill(icon: "leaf.fill", title: "生态物种")
                }
                .buttonStyle(.plain)

                NavigationLink {
                    TripGeologyView(trip: trip)
                } label: {
                    quickModulePill(icon: "mountain.2.fill", title: "地质化石")
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(BrandColor.studioBannerGradient, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(BrandColor.tiffanyBlue.opacity(0.45), lineWidth: 0.9)
        }
    }

    private func quickModulePill(icon: String, title: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption2.weight(.semibold))
            Text(title)
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - 站点筛选条

    private var stopFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedStopID = nil
                    }
                } label: {
                    Text("全程 (\(allSections.count) 站)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(selectedStopID == nil ? .white : .primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            selectedStopID == nil ? BrandColor.tiffanyBlue : AppTheme.Colors.cardBackground,
                            in: Capsule()
                        )
                        .overlay {
                            Capsule().stroke(
                                selectedStopID == nil ? BrandColor.tiffanyBlue : AppTheme.Colors.border,
                                lineWidth: 0.75
                            )
                        }
                }
                .buttonStyle(.plain)

                ForEach(allSections) { section in
                    let isSelected = selectedStopID == section.id
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedStopID = section.id
                        }
                    } label: {
                        Text(section.stop.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isSelected ? .white : .primary)
                            .lineLimit(1)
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

    // MARK: - 类别筛选条

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(GuideItemCategory.allCases) { category in
                    let isSelected = selectedCategory == category
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedCategory = category
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(category.emoji)
                                .font(.caption)
                            Text(category.rawValue)
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(isSelected ? .white : .primary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            isSelected ? BrandColor.deepSlate : AppTheme.Colors.cardBackground,
                            in: Capsule()
                        )
                        .overlay {
                            Capsule().stroke(
                                isSelected ? BrandColor.tiffanyBlue : AppTheme.Colors.border,
                                lineWidth: isSelected ? 1.1 : 0.75
                            )
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - 单站向导清单区块

    private func stopGuideSectionView(_ section: TripGuideStopSection) -> some View {
        let doneInSection = section.items.filter { checkedIDs.contains($0.id) }.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                if let badge = section.dayBadge {
                    Text(badge)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(BrandColor.tiffanyBlue)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppTheme.Colors.mintTintSurface, in: Capsule())
                }

                Text(section.stop.name)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer()

                Text("\(doneInSection)/\(section.items.count)")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(AppTheme.Colors.secondaryText)
            }

            Text(section.briefIntro)
                .font(.caption)
                .foregroundStyle(AppTheme.Colors.secondaryText)

            VStack(spacing: 8) {
                ForEach(section.items) { item in
                    let isChecked = checkedIDs.contains(item.id)
                    Button {
                        toggleCheck(item.id)
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(isChecked ? BrandColor.tiffanyBlue : AppTheme.Colors.secondaryText.opacity(0.65))
                                .padding(.top, 1)

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(item.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(isChecked ? AppTheme.Colors.secondaryText : .primary)
                                        .strikethrough(isChecked, color: AppTheme.Colors.secondaryText)
                                        .multilineTextAlignment(.leading)

                                    Spacer(minLength: 4)

                                    if let tag = item.highlightTag {
                                        Text(tag)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(tagTint(item.category))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(tagTint(item.category).opacity(0.14), in: Capsule())
                                    }
                                }

                                Text(item.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.Colors.secondaryText)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            isChecked ? AppTheme.Colors.cardBackground.opacity(0.6) : AppTheme.Colors.cardBackground,
                            in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .stroke(
                                    isChecked ? BrandColor.tiffanyBlue.opacity(0.3) : AppTheme.Colors.border,
                                    lineWidth: 0.75
                                )
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func tagTint(_ category: GuideItemCategory) -> Color {
        switch category {
        case .all: BrandColor.tiffanyBlue
        case .wildlife: BrandColor.landscapeTeal
        case .geology: BrandColor.goldenAmber
        case .food: BrandColor.portraitCoral
        case .localCulture: BrandColor.tiffanyBlue
        case .safety: BrandColor.portraitCoral
        }
    }

    private func toggleCheck(_ itemID: String) {
        if checkedIDs.contains(itemID) {
            checkedIDs.remove(itemID)
        } else {
            checkedIDs.insert(itemID)
        }
        TripGuideService.saveCheckedIDs(checkedIDs, for: trip.id)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
