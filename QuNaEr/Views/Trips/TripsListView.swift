import SwiftData
import SwiftUI

struct TripsListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Trip.startDate, order: .forward) private var trips: [Trip]
    @Query private var allMembers: [TripMember]
    @Query private var allSplits: [ExpenseSplit]
    @State private var path: [TripsRoute] = []
    @State private var budgetEditingTrip: Trip?
    @State private var editingTrip: Trip?
    @State private var showingAIImport = false
    @State private var cloudConfig: CloudInboxConfig = CloudTripInboxService.loadConfig()
    @State private var isManualSyncing = false
    @State private var cloudSyncNote: String?
    @State private var cloudSyncIsError = false
    @State private var lastSyncedAtDisplay: Date? = CloudTripInboxService.lastSyncedAt
    @State private var operationErrorMessage: String?

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if trips.isEmpty {
                    emptyState
                } else {
                    tripsList
                }
            }
            .navigationTitle("旅行")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showingAIImport = true
                        } label: {
                            Label("从 AI 行程包导入", systemImage: "sparkles.rectangle.stack")
                        }

                        Button {
                            path.append(.createTrip)
                        } label: {
                            Label("手动创建旅行", systemImage: "plus.circle")
                        }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(BrandColor.tiffanyBlue)
                    }
                    .accessibilityLabel("添加或从 AI 导入旅行")
                }
            }
            .navigationDestination(for: TripsRoute.self) { route in
                switch route {
                case .createTrip:
                    TripFormView(mode: .create) { trip in
                        path = [.dashboard(trip.id)]
                    }
                case .dashboard(let tripID):
                    TripDashboardRouteView(tripID: tripID)
                }
            }
            .sheet(item: $editingTrip) { trip in
                NavigationStack {
                    TripFormView(mode: .edit(trip))
                }
            }
            .sheet(item: $budgetEditingTrip) { trip in
                TripBudgetEditorSheet(
                    trip: trip,
                    personalSpentMinorUnits: personalSpentMinorUnits(for: trip)
                )
            }
            .sheet(isPresented: $showingAIImport, onDismiss: {
                refreshCloudState()
            }) {
                AITripImportView { importedTrip in
                    refreshCloudState()
                    path = [.dashboard(importedTrip.id)]
                }
            }
            .alert("操作失败", isPresented: isShowingOperationError) {
                Button("确定") {
                    operationErrorMessage = nil
                }
            } message: {
                Text(operationErrorMessage ?? "请稍后重试。")
            }
            .background(AppTheme.Colors.screenBackground)
            .onAppear {
                refreshCloudState()
            }
            .task {
                refreshCloudState()
                guard cloudConfig.isConfigured, cloudConfig.autoCheckOnLaunch else { return }
                if let outcome = await CloudTripInboxService.syncIfNeeded(in: modelContext) {
                    lastSyncedAtDisplay = CloudTripInboxService.lastSyncedAt
                    cloudSyncIsError = false
                    cloudSyncNote = outcome.bannerText
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: AppTheme.Spacing.medium) {
            cloudSyncStatusCard
                .padding(.top, 8)

            EmptyStateView(
                title: "还没有旅行计划",
                message: "创建第一段旅程，或直接把云端 AI 整理好的行程一键导入手机工作台。",
                systemImage: "map",
                actionTitle: "从 AI 行程包导入",
                actionAccessibilityLabel: "从 AI 导入第一段旅行"
            ) {
                showingAIImport = true
            }

            SecondaryActionButton(
                "手动新建旅行",
                systemImage: "plus.circle",
                accessibilityLabel: "手动创建第一段旅行"
            ) {
                path.append(.createTrip)
            }
            .frame(maxWidth: 260)

            #if DEBUG
            SecondaryActionButton(
                "插入示例旅行",
                systemImage: "wand.and.sparkles",
                accessibilityLabel: "插入示例旅行数据"
            ) {
                insertSampleDataIfNeeded()
            }
            .frame(maxWidth: 260)
            #endif
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, AppTheme.Spacing.medium)
    }

    private var tripsList: some View {
        List {
            Section {
                cloudSyncStatusCard
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 4, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }

            Section {
                studioOverviewStrip
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 10, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }

            Section {
                ForEach(trips) { trip in
                    EditorialTripCard(
                        trip: trip,
                        personalSpentMinorUnits: personalSpentMinorUnits(for: trip),
                        onOpen: { path.append(.dashboard(trip.id)) },
                        onEdit: { editingTrip = trip },
                        onEditBudget: { budgetEditingTrip = trip }
                    )
                    .listRowInsets(EdgeInsets(top: 7, leading: 16, bottom: 7, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
                .onDelete(perform: deleteTrips)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(AppTheme.Colors.screenBackground)
        .refreshable {
            await triggerManualCloudSync()
        }
    }

    private var cloudSyncStatusCard: some View {
        HStack(spacing: 12) {
            Button {
                showingAIImport = true
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(cloudConfig.isConfigured ? AppTheme.Colors.mintTintSurface : AppTheme.Colors.elevatedBackground)
                            .frame(width: 34, height: 34)
                        Image(systemName: cloudConfig.isConfigured ? "icloud.fill" : "icloud.slash")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(cloudConfig.isConfigured ? BrandColor.tiffanyBlue : AppTheme.Colors.secondaryText)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            if cloudConfig.isConfigured {
                                Circle()
                                    .fill(cloudSyncIsError ? BrandColor.portraitCoral : BrandColor.tiffanyBlue)
                                    .frame(width: 6, height: 6)
                            }
                            Text(cloudConfig.isConfigured ? "已接入云端" : "未接入云端")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                            if cloudConfig.isConfigured && cloudConfig.autoCheckOnLaunch {
                                Text("自动同步")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(BrandColor.tiffanyBlue)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(AppTheme.Colors.mintTintSurface, in: Capsule())
                            }
                        }

                        Text(cloudSubtitleText)
                            .font(.caption2)
                            .foregroundStyle(cloudSyncIsError ? BrandColor.portraitCoral : AppTheme.Colors.secondaryText)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if cloudConfig.isConfigured {
                Button {
                    Task { await triggerManualCloudSync() }
                } label: {
                    HStack(spacing: 5) {
                        if isManualSyncing {
                            ProgressView()
                                .scaleEffect(0.75)
                                .tint(.white)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.caption.weight(.bold))
                        }
                        Text(isManualSyncing ? "同步中" : "手动同步")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(BrandColor.tiffanyBlue, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isManualSyncing)
            } else {
                Button {
                    showingAIImport = true
                } label: {
                    Text("去接入")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(BrandColor.tiffanyBlue)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(AppTheme.Colors.mintTintSurface, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(cloudConfig.isConfigured ? BrandColor.tiffanyBlue.opacity(0.35) : AppTheme.Colors.border, lineWidth: 0.85)
        }
    }

    private var cloudSubtitleText: String {
        if isManualSyncing {
            return "正在拉取云端最新行程…"
        }
        if let cloudSyncNote {
            return cloudSyncNote
        }
        if !cloudConfig.isConfigured {
            return "绑定 Google Drive 文件夹，上线自动同步"
        }
        if let last = lastSyncedAtDisplay {
            return "上次同步：\(last.formatted(.dateTime.month().day().hour().minute())) · 后台自动检测"
        }
        return "后台自动检测更新 · 也可随时点右侧同步"
    }

    private func refreshCloudState() {
        cloudConfig = CloudTripInboxService.loadConfig()
        lastSyncedAtDisplay = CloudTripInboxService.lastSyncedAt
    }

    @MainActor
    private func triggerManualCloudSync() async {
        refreshCloudState()
        guard cloudConfig.isConfigured else {
            showingAIImport = true
            return
        }
        guard !isManualSyncing else { return }
        isManualSyncing = true
        cloudSyncIsError = false
        defer { isManualSyncing = false }

        do {
            let result = try await CloudTripInboxService.manualSyncNow(in: modelContext)
            lastSyncedAtDisplay = CloudTripInboxService.lastSyncedAt
            cloudSyncIsError = false
            cloudSyncNote = result.wasUpdated
                ? "已同步最新云端行程（共 \(result.syncedCount) 段）"
                : "已是最新（已校验 \(result.syncedCount) 段行程）"
        } catch {
            cloudSyncIsError = true
            cloudSyncNote = "同步失败，请检查网络后重试"
        }
    }

    private var studioOverviewStrip: some View {
        let totalPlaces = trips.reduce(0) { $0 + $1.places.count }
        let totalExpenses = trips.reduce(0) { $0 + $1.expenses.count }
        let totalPhotos = trips.reduce(0) { $0 + $1.photos.count }

        return HStack(spacing: 0) {
            overviewStatCell(value: "\(trips.count)", label: "段旅程")
            dividerTick
            overviewStatCell(value: "\(totalPlaces)", label: "个地点")
            dividerTick
            overviewStatCell(value: "\(totalExpenses)", label: "笔账单")
            dividerTick
            overviewStatCell(value: "\(totalPhotos)", label: "张影像")
        }
        .padding(.vertical, 12)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(AppTheme.Colors.border, lineWidth: 0.75)
        }
    }

    private func overviewStatCell(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.headline.monospacedDigit().weight(.bold))
                .foregroundStyle(BrandColor.tiffanyBlue)
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(AppTheme.Colors.secondaryText)
        }
        .frame(maxWidth: .infinity)
    }

    private var dividerTick: some View {
        Rectangle()
            .fill(AppTheme.Colors.border)
            .frame(width: 0.75, height: 22)
    }

    private func deleteTrips(at offsets: IndexSet) {
        let tripsToDelete = offsets.map { trips[$0] }
        let fileNamesToDelete = imageFileNames(in: tripsToDelete)

        do {
            for trip in tripsToDelete {
                modelContext.delete(trip)
            }
            try modelContext.save()
        } catch {
            operationErrorMessage = "删除旅行失败，请稍后重试。"
            return
        }

        do {
            try ImageStorageService.deleteImages(fileNames: fileNamesToDelete)
        } catch {
            operationErrorMessage = "旅行已删除，但部分本地图片文件未能清理。"
        }
    }

    #if DEBUG
    private func insertSampleDataIfNeeded() {
        do {
            _ = try SampleDataFactory.insertSampleTripIfNeeded(in: modelContext)
        } catch {
            operationErrorMessage = "无法插入示例数据，请稍后重试。"
        }
    }
    #endif

    private var isShowingOperationError: Binding<Bool> {
        Binding(
            get: { operationErrorMessage != nil },
            set: { newValue in
                if !newValue {
                    operationErrorMessage = nil
                }
            }
        )
    }

    private func personalSpentMinorUnits(for trip: Trip) -> Int {
        let members = allMembers.filter { $0.tripID == trip.id }
        let splits = allSplits.filter { $0.tripID == trip.id }
        return SplitSettlementService.totalMinorUnits(
            for: trip.expenses,
            scope: .personal,
            members: members,
            splits: splits
        )
    }

    private func imageFileNames(in trips: [Trip]) -> [String] {
        trips.flatMap { trip in
            trip.photos.map(\.imageFileName)
                + trip.expenses.compactMap { $0.receiptImageFileName }
        }
    }
}

private enum TripsRoute: Hashable {
    case createTrip
    case dashboard(UUID)
}

// MARK: - VEYO 微影质感旅行封面卡片

private struct EditorialTripCard: View {
    let trip: Trip
    let personalSpentMinorUnits: Int
    let onOpen: () -> Void
    let onEdit: () -> Void
    let onEditBudget: () -> Void

    private var statusPresentation: TripStatusPresentation {
        TripStatusFormatter.presentation(for: trip)
    }

    private var coverPhoto: UIImage? {
        guard let first = trip.photos.first else { return nil }
        return ImageStorageService.loadImage(fileName: first.imageFileName)
    }

    private var tripDays: Int {
        let days = Calendar.current.dateComponents([.day], from: trip.startDate, to: trip.endDate).day ?? 0
        return max(1, days + 1)
    }

    private var budgetProgress: Double {
        guard trip.budgetMinorUnits > 0 else { return 0 }
        return min(1.0, Double(personalSpentMinorUnits) / Double(trip.budgetMinorUnits))
    }

    private var isOverBudget: Bool {
        trip.budgetMinorUnits > 0 && personalSpentMinorUnits > trip.budgetMinorUnits
    }

    private var personalBudgetDisplayText: String {
        let spentText = AppTheme.Currency.formatted(
            minorUnits: personalSpentMinorUnits,
            currencyCode: trip.currencyCode
        )
        guard trip.budgetMinorUnits > 0 else {
            return "我的 \(spentText)"
        }
        let budgetText = AppTheme.Currency.formatted(
            minorUnits: trip.budgetMinorUnits,
            currencyCode: trip.currencyCode
        )
        return "我的 \(spentText) / \(budgetText)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 顶部视觉封面带（真实旅行首图 或 微影深空石墨-蒂芙尼渐变 + 精密刻度纹理）
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let coverPhoto {
                        Image(uiImage: coverPhoto)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            BrandColor.studioBannerGradient
                            // 精密相机刻度线装饰
                            HStack(spacing: 10) {
                                ForEach(0..<18, id: \.self) { i in
                                    Capsule()
                                        .fill(.white.opacity(i % 5 == 0 ? 0.22 : 0.09))
                                        .frame(width: 1.5, height: i % 5 == 0 ? 18 : 10)
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(.top, 14)
                            .padding(.trailing, 16)
                        }
                    }
                }
                .frame(height: 112)
                .clipped()

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.62)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // 顶部状态胶囊与编辑按钮
                VStack {
                    HStack {
                        Label(statusPresentation.fullText, systemImage: statusPresentation.systemImage)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay {
                                Capsule().stroke(BrandColor.tiffanyBlue.opacity(0.65), lineWidth: 0.8)
                            }

                        Spacer()

                        Button(action: onEdit) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(.black.opacity(0.32), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("编辑 \(trip.name)")
                    }
                    Spacer()
                }
                .padding(12)

                // 封面左下标题与目的地
                VStack(alignment: .leading, spacing: 3) {
                    Text(trip.name)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        if !trip.destination.isEmpty {
                            Label(trip.destination, systemImage: "mappin.and.ellipse")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.white.opacity(0.88))
                                .lineLimit(1)
                        }
                        Text("·")
                            .foregroundStyle(.white.opacity(0.6))
                        Text("\(tripDays) 天")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(BrandColor.mistMint)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)

            // 下半部分信息与个人预算进度区
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(dateRangeText, systemImage: "calendar")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.Colors.secondaryText)
                    Spacer()
                    Button(action: onEditBudget) {
                        HStack(spacing: 4) {
                            Text(personalBudgetDisplayText)
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundStyle(isOverBudget ? BrandColor.portraitCoral : .primary)
                            Image(systemName: "pencil")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(BrandColor.tiffanyBlue)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("编辑 \(trip.name) 个人预算")
                }

                // 预算进度条
                if trip.budgetMinorUnits > 0 {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(AppTheme.Colors.elevatedBackground)
                            Capsule()
                                .fill(isOverBudget ? BrandColor.portraitCoral : BrandColor.tiffanyBlue)
                                .frame(width: max(8, geo.size.width * budgetProgress))
                        }
                    }
                    .frame(height: 5)
                }

                // 底部模块指标胶囊
                HStack(spacing: 8) {
                    metricBadge(icon: "mappin.and.ellipse", text: "\(trip.places.count) 地点")
                    metricBadge(icon: "creditcard", text: "\(trip.expenses.count) 账单")
                    metricBadge(icon: "photo", text: "\(trip.photos.count) 照片")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(BrandColor.tiffanyBlue)
                }
            }
            .padding(14)
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
        }
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(AppTheme.Colors.border, lineWidth: 0.75)
        }
    }

    private func metricBadge(icon: String, text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption2.monospacedDigit().weight(.medium))
            .foregroundStyle(AppTheme.Colors.secondaryText)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(AppTheme.Colors.elevatedBackground, in: Capsule())
    }

    private var dateRangeText: String {
        let start = trip.startDate.formatted(.dateTime.month().day())
        let end = trip.endDate.formatted(.dateTime.month().day())
        return "\(start) — \(end)"
    }
}

private extension Trip {
    var budgetDisplayText: String {
        let spentText = AppTheme.Currency.formatted(
            minorUnits: totalSpentMinorUnits,
            currencyCode: currencyCode
        )
        guard budgetMinorUnits > 0 else {
            return "已花 \(spentText)"
        }
        let budgetText = AppTheme.Currency.formatted(
            minorUnits: budgetMinorUnits,
            currencyCode: currencyCode
        )
        return "\(spentText) / \(budgetText)"
    }
}

#Preview("Empty") {
    TripsListView()
        .modelContainer(try! AppModelContainerFactory.makeInMemoryContainer())
}

#Preview("Trips") {
    TripsListView()
        .modelContainer(try! SampleDataFactory.makeInMemoryContainer())
}
