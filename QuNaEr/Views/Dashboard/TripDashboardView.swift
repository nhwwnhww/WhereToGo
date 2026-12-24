import SwiftData
import SwiftUI
import UIKit

struct TripDashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var activeQuickActionSheet: DashboardQuickActionSheet?
    @State private var quickPhotoErrorMessage: String?
    @State private var cloudConfig: CloudInboxConfig = CloudTripInboxService.loadConfig()
    @State private var showingCloudInbox = false
    @State private var isSyncingCloud = false
    @State private var cloudSyncBannerText: String?
    @State private var cloudSyncBannerIsError = false

    let trip: Trip

    private var coverPhoto: UIImage? {
        guard let first = trip.photos.first else { return nil }
        return ImageStorageService.loadImage(fileName: first.imageFileName)
    }

    private var budgetRatio: Double {
        guard trip.budgetMinorUnits > 0 else { return 0 }
        return min(1.0, Double(totalSpentMinorUnits) / Double(trip.budgetMinorUnits))
    }

    private var isOverBudget: Bool {
        trip.budgetMinorUnits > 0 && totalSpentMinorUnits > trip.budgetMinorUnits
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
                bentoModulesGrid
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .refreshable {
            await triggerManualCloudSync()
        }
        .navigationTitle(trip.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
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
        .sheet(isPresented: $showingCloudInbox, onDismiss: {
            cloudConfig = CloudTripInboxService.loadConfig()
        }) {
            AITripImportView(initialTab: 1) { _ in
                cloudConfig = CloudTripInboxService.loadConfig()
            }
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
                    if let coverPhoto {
                        Image(uiImage: coverPhoto)
                            .resizable()
                            .scaledToFill()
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

            // 预算三列指标 + 精密进度条（替代原来 3 张平铺统计卡）
            VStack(spacing: 12) {
                HStack(spacing: 0) {
                    budgetColumn(
                        title: "已花费",
                        value: formattedMoney(totalSpentMinorUnits),
                        accent: isOverBudget ? BrandColor.portraitCoral : BrandColor.tiffanyBlue
                    )
                    verticalHairline
                    budgetColumn(
                        title: "总预算",
                        value: trip.budgetMinorUnits > 0 ? formattedMoney(trip.budgetMinorUnits) : "未设定",
                        accent: .primary
                    )
                    verticalHairline
                    budgetColumn(
                        title: isOverBudget ? "已超支" : "剩余可用",
                        value: trip.budgetMinorUnits > 0 ? formattedMoney(abs(remainingBudgetMinorUnits)) : "—",
                        accent: isOverBudget ? BrandColor.portraitCoral : AppTheme.Colors.secondaryText
                    )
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
                            }
                        }
                        .frame(height: 6)

                        HStack {
                            Text("预算进度")
                                .font(.caption2)
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                            Spacer()
                            Text("\(Int((Double(totalSpentMinorUnits) / Double(max(trip.budgetMinorUnits, 1)) * 100).rounded()))%")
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

    // MARK: - 3. Bento 非对称旅行工作台模块

    private var bentoModulesGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("旅程工作台")
                    .font(.headline.weight(.bold))
                Spacer()
                Text("\(timelineItemCount) 条记录")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AppTheme.Colors.secondaryText)
            }

            // 第一行：重点功能卡（记账分账 — 占据视觉主位）
            NavigationLink {
                ExpensesListView(trip: trip)
            } label: {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(AppTheme.Colors.mintTintSurface)
                            .frame(width: 48, height: 48)
                        Image(systemName: "creditcard.fill")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(BrandColor.tiffanyBlue)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text("消费与多人分账")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("AA · 拼车 · 小票OCR")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(BrandColor.tiffanyBlue)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(AppTheme.Colors.mintTintSurface, in: Capsule())
                        }
                        Text("\(trip.expenses.count) 笔账单 · 累计 \(formattedMoney(totalSpentMinorUnits))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(AppTheme.Colors.secondaryText)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(BrandColor.tiffanyBlue)
                }
                .padding(14)
                .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(BrandColor.tiffanyBlue.opacity(0.32), lineWidth: 1)
                }
            }
            .buttonStyle(.plain)

            // 第二行：行程地点 + 旅行地图
            HStack(spacing: 12) {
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
                    footnote: "在地图上查看全部点位",
                    icon: "map.fill",
                    tint: BrandColor.landscapeTeal
                ) {
                    TripMapView(trip: trip)
                }
            }

            // 第三行：旅行相册（带真实缩略图预览）+ 旅行时间线
            HStack(spacing: 12) {
                NavigationLink {
                    PhotosListView(trip: trip)
                } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(BrandColor.portraitCoral)
                            Spacer()
                            Text("\(trip.photos.count) 张")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                        }

                        if trip.photos.isEmpty {
                            Text("旅行相册")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("收纳旅途样片与回忆")
                                .font(.caption)
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                                .lineLimit(1)
                        } else {
                            HStack(spacing: 4) {
                                ForEach(trip.photos.prefix(3)) { photo in
                                    if let img = ImageStorageService.loadImage(fileName: photo.imageFileName) {
                                        Image(uiImage: img)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(height: 44)
                                            .frame(maxWidth: .infinity)
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    }
                                }
                            }
                            Text("旅行相册")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                        }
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

                BentoCompactCard(
                    title: "旅行时间线",
                    metric: "\(timelineItemCount) 条",
                    footnote: "按时间回看整段旅程",
                    icon: "clock.arrow.circlepath",
                    tint: BrandColor.goldenAmber
                ) {
                    TripTimelineView(trip: trip)
                }
            }

            // 第四行：旅行笔记（宽卡带最新笔记摘要）
            NavigationLink {
                NotesListView(trip: trip)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "note.text")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(BrandColor.twilightIndigo)
                        .frame(width: 40, height: 40)
                        .background(BrandColor.twilightIndigo.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text("旅行笔记")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                        Text(trip.notes.first?.title.trimmedNonEmpty ?? "记录攻略心得、餐厅暗号与踩点备忘（\(trip.notes.count) 条）")
                            .font(.caption)
                            .foregroundStyle(AppTheme.Colors.secondaryText)
                            .lineLimit(1)
                    }

                    Spacer()

                    Text("\(trip.notes.count)")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(AppTheme.Colors.secondaryText)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.Colors.secondaryText)
                }
                .padding(14)
                .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(AppTheme.Colors.border, lineWidth: 0.75)
                }
            }
            .buttonStyle(.plain)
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

    private var totalSpentMinorUnits: Int {
        trip.expenses.reduce(0) { total, expense in
            total + expense.amountMinorUnits
        }
    }

    private var remainingBudgetMinorUnits: Int {
        trip.budgetMinorUnits - totalSpentMinorUnits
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
