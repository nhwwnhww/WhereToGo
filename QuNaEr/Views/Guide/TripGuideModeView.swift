import SafariServices
import SwiftUI
import UIKit

// MARK: - 旅行主页「向导模式」入口卡片

struct TripGuideSummaryCard: View {
    let trip: Trip

    @State private var checkedIDs: Set<String> = []

    private var dayPlans: [TripGuideDayPlan] {
        TripGuideService.buildDayPlans(for: trip)
    }

    private var totalItems: Int {
        dayPlans.reduce(0) { $0 + $1.allItems.count }
    }

    private var completedItems: Int {
        dayPlans.reduce(0) { acc, day in
            acc + day.allItems.filter { checkedIDs.contains($0.id) }.count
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
                            Text("按日预记清单")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(BrandColor.tiffanyBlue)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(AppTheme.Colors.mintTintSurface, in: Capsule())
                        }

                        Text(
                            totalItems > 0
                                ? "已按 \(dayPlans.count) 天行程整理 · 鸟兽 / 地貌化石 / 特色美食（已划掉 \(completedItems)/\(totalItems)）"
                                : "添加带坐标的行程地点后，自动生成按日专属向导清单"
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

// MARK: - 行程向导模式完整页面（按 Day 1 / Day 2 / Day 3 分页 + 自动定位今天）

struct TripGuideModeView: View {
    let trip: Trip

    @State private var selectedCategory: GuideItemCategory = .all
    @State private var selectedDayID: String?
    @State private var hasAutoSelectedDay = false
    @State private var checkedIDs: Set<String> = []
    @State private var hideCompleted = false
    @State private var selectedDetailItem: TripGuideChecklistItem?

    private var dayPlans: [TripGuideDayPlan] {
        TripGuideService.buildDayPlans(for: trip)
    }

    private var todayPlan: TripGuideDayPlan? {
        dayPlans.first(where: \.isToday)
    }

    private var activeDayPlan: TripGuideDayPlan? {
        if let selectedDayID, let found = dayPlans.first(where: { $0.id == selectedDayID }) {
            return found
        }
        if let defaultID = TripGuideService.defaultDayID(for: dayPlans) {
            return dayPlans.first(where: { $0.id == defaultID })
        }
        return dayPlans.first
    }

    private var activeDayIndex: Int? {
        guard let active = activeDayPlan else { return nil }
        return dayPlans.firstIndex(where: { $0.id == active.id })
    }

    private var visibleSections: [TripGuideStopSection] {
        guard let activeDay = activeDayPlan else { return [] }
        return activeDay.sections.compactMap { section in
            let filtered = section.items.filter { item in
                let categoryOK = selectedCategory == .all || item.category == selectedCategory
                let completedOK = !hideCompleted || !checkedIDs.contains(item.id)
                return categoryOK && completedOK
            }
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

    private var activeDayTotalCount: Int {
        activeDayPlan?.allItems.count ?? 0
    }

    private var activeDayCheckedCount: Int {
        activeDayPlan?.allItems.filter { checkedIDs.contains($0.id) }.count ?? 0
    }

    private var tripTotalCount: Int {
        dayPlans.reduce(0) { $0 + $1.allItems.count }
    }

    private var tripCheckedCount: Int {
        dayPlans.reduce(0) { acc, day in
            acc + day.allItems.filter { checkedIDs.contains($0.id) }.count
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if dayPlans.isEmpty {
                    EmptyStateView(
                        title: "还没有可生成向导清单的站点",
                        message: "给行程添加带坐标的景点或住宿后，这里会自动按 Day 1、Day 2 为你准备动植物、地貌化石、美食和当地特色清单。",
                        systemImage: "safari"
                    )
                    .padding(.top, 40)
                } else {
                    guideHeaderCard
                    daySelectorBar
                    categoryFilterBar

                    if visibleSections.isEmpty && hideCompleted {
                        EmptyStateView(
                            title: "当天该分类已全部划掉",
                            message: "这一天这部分的看点你都已经打完卡啦，可以切换下一天或点击右上角重新显示已划掉项目。",
                            systemImage: "checkmark.seal.fill"
                        )
                        .padding(.top, 20)
                    } else if visibleSections.isEmpty {
                        EmptyStateView(
                            title: "当天暂无该分类条目",
                            message: "切换「全部」或其他分类，或者翻看下一天的行程看点。",
                            systemImage: "sparkles"
                        )
                        .padding(.top, 20)
                    } else {
                        ForEach(visibleSections) { section in
                            stopGuideSectionView(section)
                        }
                    }

                    if dayPlans.count > 1 {
                        dayPagerFooter
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 84)
        }
        .navigationTitle("行程向导模式")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppTheme.Colors.screenBackground)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 12) {
                    if let today = todayPlan, activeDayPlan?.id != today.id {
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                selectedDayID = today.id
                            }
                        } label: {
                            Text("回到今天")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(BrandColor.tiffanyBlue)
                        }
                    }

                    if tripCheckedCount > 0 {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                hideCompleted.toggle()
                            }
                        } label: {
                            Text(hideCompleted ? "显示已划掉" : "隐藏已划掉")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(BrandColor.tiffanyBlue)
                        }
                    }
                }
            }
        }
        .onAppear {
            checkedIDs = TripGuideService.loadCheckedIDs(for: trip.id)
            if !hasAutoSelectedDay {
                selectedDayID = TripGuideService.defaultDayID(for: dayPlans)
                hasAutoSelectedDay = true
            }
        }
        .sheet(item: $selectedDetailItem) { item in
            GuideItemDetailSheet(
                item: item,
                isChecked: checkedIDs.contains(item.id),
                onToggleCheck: {
                    toggleCheck(item.id)
                }
            )
        }
    }

    // MARK: - 顶部当日进度与快捷入口卡

    private var guideHeaderCard: some View {
        let dayProgress = activeDayTotalCount > 0 ? Double(activeDayCheckedCount) / Double(activeDayTotalCount) : 0
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(activeDayPlan.map { "\($0.shortLabel) · \($0.dateLabel)" } ?? trip.name)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)

                        if activeDayPlan?.isToday == true {
                            Text("今天")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(BrandColor.tiffanyBlue, in: Capsule())
                        }
                    }

                    Text(
                        activeDayPlan.map { "今日动线：\($0.primaryStopNames)" }
                            ?? "点左侧圆圈划掉已看项，点卡片进入维基百科与官方指南。"
                    )
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.86))
                    .lineLimit(1)
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(activeDayCheckedCount)/\(activeDayTotalCount)")
                        .font(.headline.monospacedDigit().weight(.bold))
                        .foregroundStyle(BrandColor.mistMint)
                    Text("全程 \(tripCheckedCount)/\(tripTotalCount)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.72))
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18))
                    Capsule()
                        .fill(BrandColor.tiffanyBlue)
                        .frame(width: max(8, geo.size.width * dayProgress))
                        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: dayProgress)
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

    // MARK: - Day 1 / Day 2 / Day 3 横向切换条（自动滚动定位到今天）

    private var daySelectorBar: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(dayPlans) { plan in
                        let isSelected = plan.id == activeDayPlan?.id
                        let doneCount = plan.allItems.filter { checkedIDs.contains($0.id) }.count
                        let isAllDone = !plan.allItems.isEmpty && doneCount == plan.allItems.count

                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                selectedDayID = plan.id
                            }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } label: {
                            VStack(spacing: 2) {
                                HStack(spacing: 4) {
                                    Text(plan.shortLabel)
                                        .font(.caption.weight(.bold))
                                    if plan.isToday {
                                        Circle()
                                            .fill(isSelected ? Color.white : BrandColor.tiffanyBlue)
                                            .frame(width: 5, height: 5)
                                    } else if isAllDone {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 8, weight: .bold))
                                    }
                                }
                                Text(plan.isToday ? "今天 \(plan.dateLabel)" : plan.dateLabel)
                                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                                    .opacity(isSelected ? 0.92 : 0.72)
                            }
                            .foregroundStyle(isSelected ? .white : .primary)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(
                                isSelected ? BrandColor.tiffanyBlue : AppTheme.Colors.cardBackground,
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(
                                        isSelected
                                            ? BrandColor.tiffanyBlue
                                            : (plan.isToday ? BrandColor.tiffanyBlue.opacity(0.6) : AppTheme.Colors.border),
                                        lineWidth: plan.isToday && !isSelected ? 1.1 : 0.75
                                    )
                            }
                        }
                        .buttonStyle(.plain)
                        .id(plan.id)
                    }
                }
                .padding(.vertical, 2)
            }
            .onAppear {
                if let targetID = activeDayPlan?.id {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo(targetID, anchor: .center)
                        }
                    }
                }
            }
            .onChange(of: selectedDayID) { _, newValue in
                guard let newValue else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(newValue, anchor: .center)
                }
            }
        }
    }

    // MARK: - 底部上一天 / 下一天快速翻页条

    private var dayPagerFooter: some View {
        let idx = activeDayIndex ?? 0
        let prevPlan = idx > 0 ? dayPlans[idx - 1] : nil
        let nextPlan = idx < dayPlans.count - 1 ? dayPlans[idx + 1] : nil

        return HStack(spacing: 10) {
            if let prevPlan {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        selectedDayID = prevPlan.id
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                            .font(.caption.weight(.bold))
                        Text("上一天 · \(prevPlan.shortLabel)")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(AppTheme.Colors.border, lineWidth: 0.75)
                    }
                }
                .buttonStyle(.plain)
            }

            if let nextPlan {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        selectedDayID = nextPlan.id
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    HStack(spacing: 6) {
                        Text("下一天 · \(nextPlan.shortLabel)")
                            .font(.caption.weight(.semibold))
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(BrandColor.tiffanyBlue, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 4)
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
                    guideChecklistRow(item)
                }
            }
        }
    }

    private func guideChecklistRow(_ item: TripGuideChecklistItem) -> some View {
        let isChecked = checkedIDs.contains(item.id)
        return HStack(alignment: .top, spacing: 8) {
            // 左侧独立划掉按钮（扩大触控热区）
            Button {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    toggleCheck(item.id)
                }
            } label: {
                Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isChecked ? BrandColor.tiffanyBlue : AppTheme.Colors.secondaryText.opacity(0.65))
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isChecked ? "取消划掉" : "划掉此项")

            // 右侧主体：点击打开知识详情与百科/官方外链页
            Button {
                selectedDetailItem = item
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .top, spacing: 6) {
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
                        .strikethrough(isChecked, color: AppTheme.Colors.secondaryText.opacity(0.65))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    if !item.referenceLinks.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "book.pages.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(BrandColor.tiffanyBlue)
                            Text(linkPreviewLabel(for: item))
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(BrandColor.tiffanyBlue)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(BrandColor.tiffanyBlue.opacity(0.8))
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isChecked ? AppTheme.Colors.cardBackground.opacity(0.55) : AppTheme.Colors.cardBackground,
            in: RoundedRectangle(cornerRadius: 15, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(
                    isChecked ? BrandColor.tiffanyBlue.opacity(0.32) : AppTheme.Colors.border,
                    lineWidth: 0.75
                )
        }
    }

    private func linkPreviewLabel(for item: TripGuideChecklistItem) -> String {
        let kinds = Array(Set(item.referenceLinks.map(\.kind.rawValue))).prefix(2).joined(separator: " · ")
        return "查阅百科与资料（\(kinds)）"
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

// MARK: - 向导条目知识详情与权威链接跳转弹窗

private struct GuideItemDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let item: TripGuideChecklistItem
    let isChecked: Bool
    let onToggleCheck: () -> Void

    @State private var localChecked: Bool
    @State private var activeSafariLink: GuideReferenceLink?

    init(item: TripGuideChecklistItem, isChecked: Bool, onToggleCheck: @escaping () -> Void) {
        self.item = item
        self.isChecked = isChecked
        self.onToggleCheck = onToggleCheck
        _localChecked = State(initialValue: isChecked)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 顶部知识概览卡
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            if let badge = item.dayBadge {
                                Text(badge)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(BrandColor.tiffanyBlue)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(AppTheme.Colors.mintTintSurface, in: Capsule())
                            }

                            Text(item.category.rawValue)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppTheme.Colors.secondaryText)

                            Spacer()

                            if let tag = item.highlightTag {
                                Text(tag)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(BrandColor.tiffanyBlue)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(BrandColor.tiffanyBlue.opacity(0.14), in: Capsule())
                            }
                        }

                        Text(item.title)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.primary)
                            .strikethrough(localChecked, color: AppTheme.Colors.secondaryText)

                        if let sci = item.scientificOrEnglishName, !sci.isEmpty {
                            Text(sci)
                                .font(.caption.italic())
                                .foregroundStyle(BrandColor.tiffanyBlue)
                        }

                        Text(item.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.primary.opacity(0.88))
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 6) {
                            Image(systemName: "mappin.and.ellipse")
                                .font(.caption2)
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                            Text("对应站点：\(item.stopName)")
                                .font(.caption)
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                        }
                        .padding(.top, 2)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(AppTheme.Colors.border, lineWidth: 0.75)
                    }

                    // 一键划掉 / 恢复按钮
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            localChecked.toggle()
                            onToggleCheck()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: localChecked ? "checkmark.circle.fill" : "circle")
                                .font(.headline)
                            Text(localChecked ? "已划掉（点此恢复）" : "标记为已看过 / 划掉此项")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(localChecked ? BrandColor.tiffanyBlue : .white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            localChecked ? AppTheme.Colors.mintTintSurface : BrandColor.tiffanyBlue,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(BrandColor.tiffanyBlue.opacity(0.45), lineWidth: 0.85)
                        }
                    }
                    .buttonStyle(.plain)

                    // 权威百科与官方延伸阅读链接
                    if !item.referenceLinks.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("查阅百科与官方资料")
                                    .font(.headline.weight(.bold))
                                Spacer()
                                Text("应用内直开")
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.Colors.secondaryText)
                            }

                            VStack(spacing: 8) {
                                ForEach(item.referenceLinks) { link in
                                    Button {
                                        if link.url.scheme == "http" || link.url.scheme == "https" {
                                            activeSafariLink = link
                                        } else {
                                            openURL(link.url)
                                        }
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: link.kind.systemImage)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(BrandColor.tiffanyBlue)
                                                .frame(width: 34, height: 34)
                                                .background(BrandColor.tiffanyBlue.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(link.title)
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundStyle(.primary)
                                                    .multilineTextAlignment(.leading)
                                                Text(link.subtitle)
                                                    .font(.caption)
                                                    .foregroundStyle(AppTheme.Colors.secondaryText)
                                                    .multilineTextAlignment(.leading)
                                            }

                                            Spacer(minLength: 4)

                                            Image(systemName: "arrow.up.right.square")
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(BrandColor.tiffanyBlue)
                                        }
                                        .padding(12)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                                .stroke(AppTheme.Colors.border, lineWidth: 0.75)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("向导详情与百科")
            .navigationBarTitleDisplayMode(.inline)
            .background(AppTheme.Colors.screenBackground)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .sheet(item: $activeSafariLink) { link in
                InAppSafariView(url: link.url)
                    .ignoresSafeArea()
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - 应用内原生 Safari 浏览器（零第三方依赖）

private struct InAppSafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.preferredControlTintColor = UIColor(BrandColor.tiffanyBlue)
        controller.dismissButtonStyle = .done
        return controller
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}
