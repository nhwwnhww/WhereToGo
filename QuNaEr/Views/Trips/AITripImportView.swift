import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private enum ImportSourceTab: String, CaseIterable, Identifiable {
    case cloudInbox = "云端收件箱"
    case localPaste = "粘贴 / 文件"

    var id: String { rawValue }
}

struct AITripImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Trip.startDate, order: .forward) private var existingTrips: [Trip]

    let initialTab: Int
    let onImported: (Trip) -> Void

    @State private var activeTab: ImportSourceTab
    @State private var rawText: String = ""
    @State private var parsedPackages: [WhereToGoTripPackage] = []
    @State private var pendingCloudHash: String?
    @State private var parseError: String?
    @State private var statusMessage: String?

    @State private var isFetchingCloud = false
    @State private var isImporting = false
    @State private var showingFileImporter = false
    @State private var autoGeocodeMissingCoords = true
    @State private var selectedMergeTripID: UUID? = nil
    @State private var copiedPromptFeedback = false

    // Phase 5B Cloud Inbox 配置状态
    @State private var cloudConfig: CloudInboxConfig = CloudTripInboxService.loadConfig()

    init(initialTab: Int = 0, onImported: @escaping (Trip) -> Void) {
        self.initialTab = initialTab
        self.onImported = onImported
        let hasCloud = CloudTripInboxService.loadConfig().isConfigured
        let defaultTab: ImportSourceTab = (initialTab == 0 && hasCloud) ? .cloudInbox : (initialTab == 1 ? .cloudInbox : .localPaste)
        _activeTab = State(initialValue: defaultTab)
    }

    private var primaryPackage: WhereToGoTripPackage? {
        parsedPackages.first
    }

    private var selectedMergeTrip: Trip? {
        guard let id = selectedMergeTripID else { return nil }
        return existingTrips.first(where: { $0.id == id })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    tabSwitcher

                    if activeTab == .cloudInbox {
                        cloudInboxCard
                    } else {
                        localImportSection
                    }

                    if let statusMessage {
                        Label(statusMessage, systemImage: "checkmark.circle.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(BrandColor.tiffanyBlue)
                            .padding(.horizontal, 4)
                    }

                    if let parseError {
                        Label(parseError, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(BrandColor.portraitCoral)
                            .padding(.horizontal, 4)
                    }

                    if let pkg = primaryPackage {
                        previewCard(pkg, totalCount: parsedPackages.count)
                        importOptionsCard(pkg)
                        confirmImportButton(pkg, totalCount: parsedPackages.count)
                    }
                }
                .padding(16)
            }
            .background(AppTheme.Colors.screenBackground)
            .navigationTitle("AI 行程同步与导入")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showingFileImporter,
                allowedContentTypes: [.json, .plainText],
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
            .onAppear {
                if activeTab == .localPaste {
                    autoDetectClipboardIfValid()
                }
            }
        }
    }

    private var tabSwitcher: some View {
        HStack(spacing: 6) {
            ForEach(ImportSourceTab.allCases) { tab in
                let isSelected = activeTab == tab
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        activeTab = tab
                        parseError = nil
                    }
                } label: {
                    Label(tab.rawValue, systemImage: tab == .cloudInbox ? "icloud.and.arrow.down" : "doc.on.clipboard")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .foregroundStyle(isSelected ? .white : .primary)
                        .background(isSelected ? BrandColor.tiffanyBlue : .clear, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(AppTheme.Colors.cardBackground, in: Capsule())
        .overlay {
            Capsule().stroke(AppTheme.Colors.border, lineWidth: 0.75)
        }
    }

    // MARK: - Phase 5B 云端收件箱配置与一键拉取

    private var cloudInboxCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "icloud.and.arrow.down.fill")
                    .font(.title3)
                    .foregroundStyle(BrandColor.tiffanyBlue)
                    .frame(width: 38, height: 38)
                    .background(AppTheme.Colors.mintTintSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("云端行程收件箱（支持文件夹）")
                        .font(.subheadline.weight(.bold))
                    Text("贴入 Google Drive 公开文件夹或单文件链接（也兼容 GitHub Raw / 树莓派接口），自动扫描全部 JSON 并增量同步。")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.Colors.secondaryText)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("云端文件夹或 JSON 链接")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.Colors.secondaryText)
                TextField("粘贴 Google Drive 文件夹链接（/drive/folders/...）", text: $cloudConfig.inboxURLString)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .font(.caption.monospaced())
                    .padding(10)
                    .background(AppTheme.Colors.elevatedBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("鉴权 Bearer Token（可选，私有树莓派接口使用）")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.Colors.secondaryText)
                SecureField("公开链接留空即可", text: $cloudConfig.bearerToken)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.caption.monospaced())
                    .padding(10)
                    .background(AppTheme.Colors.elevatedBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            Toggle("上线自动检查并同步云端更新（启动/回前台）", isOn: $cloudConfig.autoCheckOnLaunch)
                .font(.caption)
                .tint(BrandColor.tiffanyBlue)

            HStack(spacing: 10) {
                Button {
                    CloudTripInboxService.saveConfig(cloudConfig)
                    Task { await fetchFromCloudInbox() }
                } label: {
                    HStack(spacing: 6) {
                        if isFetchingCloud {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        Text(isFetchingCloud ? "正在拉取云端行程…" : "保存并立即拉取")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(BrandColor.tiffanyBlue, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isFetchingCloud || !cloudConfig.isConfigured)

                Button {
                    UIPasteboard.general.string = AITripImportService.aiPromptTemplate
                    copiedPromptFeedback = true
                    Task {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        await MainActor.run { copiedPromptFeedback = false }
                    }
                } label: {
                    Label(copiedPromptFeedback ? "已复制" : "AI 指令", systemImage: copiedPromptFeedback ? "checkmark" : "wand.and.stars")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                }
                .buttonStyle(.bordered)
                .tint(BrandColor.tiffanyBlue)
            }

            if let lastSync = CloudTripInboxService.lastSyncedAt {
                Text("上次同步：\(lastSync.formatted(.dateTime.month().day().hour().minute()))")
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

    // MARK: - Phase 5A 本地剪贴板与文件导入

    private var localImportSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Button {
                    if let clip = UIPasteboard.general.string, !clip.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        rawText = clip
                        runParse()
                    } else {
                        parseError = "剪贴板里暂时没有文本内容。"
                    }
                } label: {
                    Label("粘贴剪贴板", systemImage: "doc.on.clipboard")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(BrandColor.tiffanyBlue)

                Button {
                    showingFileImporter = true
                } label: {
                    Label("选 .json 文件", systemImage: "folder")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                .tint(BrandColor.tiffanyBlue)

                Button {
                    UIPasteboard.general.string = AITripImportService.aiPromptTemplate
                    copiedPromptFeedback = true
                    Task {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        await MainActor.run { copiedPromptFeedback = false }
                    }
                } label: {
                    Label(copiedPromptFeedback ? "已复制" : "AI 指令", systemImage: copiedPromptFeedback ? "checkmark" : "wand.and.stars")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("行程内容（JSON 或 Markdown）")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.Colors.secondaryText)
                    Spacer()
                    if !rawText.isEmpty {
                        Button("清空") {
                            rawText = ""
                            parsedPackages = []
                            parseError = nil
                        }
                        .font(.caption)
                        .foregroundStyle(AppTheme.Colors.secondaryText)
                    }
                }

                TextEditor(text: $rawText)
                    .font(.caption.monospaced())
                    .frame(minHeight: 120, maxHeight: 190)
                    .padding(8)
                    .scrollContentBackground(.hidden)
                    .background(AppTheme.Colors.elevatedBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button {
                    runParse()
                } label: {
                    Label("解析并预览行程内容", systemImage: "magnifyingglass.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                }
                .buttonStyle(.bordered)
                .tint(BrandColor.tiffanyBlue)
                .disabled(rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(14)
            .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(AppTheme.Colors.border, lineWidth: 0.75)
            }
        }
    }

    // MARK: - 预览与落库确认

    private func previewCard(_ pkg: WhereToGoTripPackage, totalCount: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(totalCount > 1 ? "已拉取 \(totalCount) 段云端行程" : "解析成功 · 导入预览", systemImage: "checkmark.seal.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(BrandColor.tiffanyBlue)
                Spacer()
                if let currency = pkg.trip.currencyCode {
                    Text(currency)
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppTheme.Colors.mintTintSurface, in: Capsule())
                        .foregroundStyle(BrandColor.tiffanyBlue)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(pkg.trip.name)
                    .font(.title3.weight(.bold))
                HStack(spacing: 8) {
                    if !pkg.trip.destination.isEmpty {
                        Label(pkg.trip.destination, systemImage: "mappin.and.ellipse")
                    }
                    Label("\(pkg.trip.startDate) — \(pkg.trip.endDate)", systemImage: "calendar")
                }
                .font(.caption)
                .foregroundStyle(AppTheme.Colors.secondaryText)
            }

            if totalCount > 1 {
                VStack(alignment: .leading, spacing: 4) {
                    Text("本次将同步的全部行程（\(totalCount) 份）")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.Colors.secondaryText)
                    ForEach(Array(parsedPackages.enumerated()), id: \.offset) { _, item in
                        HStack(spacing: 6) {
                            Image(systemName: "doc.text.fill")
                                .font(.caption2)
                                .foregroundStyle(BrandColor.tiffanyBlue)
                            Text(item.trip.name)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            Spacer()
                            Text("\(item.trip.startDate)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(AppTheme.Colors.secondaryText)
                        }
                    }
                }
                .padding(10)
                .background(AppTheme.Colors.elevatedBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            HStack(spacing: 8) {
                countChip(value: pkg.places?.count ?? 0, label: "地点")
                countChip(value: pkg.photoSpots?.count ?? 0, label: "机位")
                countChip(value: pkg.notes?.count ?? 0, label: "笔记")
                countChip(value: pkg.members?.count ?? 0, label: "成员")
                countChip(value: pkg.expenses?.count ?? 0, label: "账单")
            }

            if let places = pkg.places, !places.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("部分行程地点")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.Colors.secondaryText)
                    ForEach(places.prefix(5)) { place in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(BrandColor.tiffanyBlue)
                                .frame(width: 5, height: 5)
                            Text(place.name)
                                .font(.caption)
                                .lineLimit(1)
                            Spacer()
                            if let date = place.visitDate {
                                Text(date)
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(AppTheme.Colors.secondaryText)
                            }
                        }
                    }
                    if places.count > 5 {
                        Text("等共 \(places.count) 个地点…")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.Colors.secondaryText)
                    }
                }
                .padding(10)
                .background(AppTheme.Colors.elevatedBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(14)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(BrandColor.tiffanyBlue.opacity(0.42), lineWidth: 1)
        }
    }

    private func countChip(value: Int, label: String) -> some View {
        VStack(spacing: 2) {
            Text("\(value)")
                .font(.subheadline.monospacedDigit().weight(.bold))
                .foregroundStyle(value > 0 ? BrandColor.tiffanyBlue : AppTheme.Colors.secondaryText)
            Text(label)
                .font(.caption2)
                .foregroundStyle(AppTheme.Colors.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(AppTheme.Colors.elevatedBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func importOptionsCard(_ pkg: WhereToGoTripPackage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $autoGeocodeMissingCoords) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("自动补全缺失地图坐标")
                        .font(.subheadline.weight(.medium))
                    Text("用 Apple MapKit 自动定位无经纬度的酒店与景点")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.Colors.secondaryText)
                }
            }
            .tint(BrandColor.tiffanyBlue)

            if !existingTrips.isEmpty && parsedPackages.count == 1 {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text("导入方式")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.Colors.secondaryText)

                    Picker("导入目标", selection: $selectedMergeTripID) {
                        Text("创建为新旅程「\(pkg.trip.name)」").tag(UUID?.none)
                        ForEach(existingTrips) { trip in
                            Text("增量合并到「\(trip.name)」").tag(Optional(trip.id))
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(BrandColor.tiffanyBlue)
                }
            }
        }
        .padding(14)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AppTheme.Colors.border, lineWidth: 0.75)
        }
    }

    private func confirmImportButton(_ pkg: WhereToGoTripPackage, totalCount: Int) -> some View {
        Button {
            Task { await executeImport() }
        } label: {
            HStack(spacing: 8) {
                if isImporting {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "arrow.down.doc.fill")
                }
                Text(
                    isImporting
                        ? "正在导入并补全坐标…"
                        : (totalCount > 1
                           ? "确认同步全部 \(totalCount) 段行程"
                           : (selectedMergeTrip == nil ? "确认创建旅程" : "确认增量合并"))
                )
                .font(.headline)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(BrandColor.tiffanyBlue, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isImporting)
    }

    // MARK: - Actions

    private func fetchFromCloudInbox() async {
        parseError = nil
        statusMessage = nil
        isFetchingCloud = true
        defer { isFetchingCloud = false }

        do {
            let result = try await CloudTripInboxService.fetchInbox(config: cloudConfig)
            parsedPackages = result.packages
            pendingCloudHash = result.contentHash
            if let first = result.packages.first {
                preselectMatchingTrip(for: first)
            }
            let sourcePrefix = result.isFolderSource
                ? "已扫描云端文件夹（命中 \(result.scannedFileCount) 个 JSON，共 \(result.packages.count) 段行程）"
                : "已从云端拉取到行程"
            statusMessage = result.isNewSinceLastSync
                ? "\(sourcePrefix)，请确认后一键入库。"
                : "\(sourcePrefix)（内容与上次同步一致，仍可再次增量合并）。"
        } catch {
            parsedPackages = []
            parseError = error.localizedDescription
        }
    }

    private func autoDetectClipboardIfValid() {
        guard rawText.isEmpty,
              let clip = UIPasteboard.general.string,
              clip.contains("\"trip\""),
              let pkg = try? AITripImportService.parsePackage(from: clip) else {
            return
        }
        rawText = clip
        parsedPackages = [pkg]
        preselectMatchingTrip(for: pkg)
    }

    private func runParse() {
        parseError = nil
        statusMessage = nil
        pendingCloudHash = nil
        do {
            let pkg = try AITripImportService.parsePackage(from: rawText)
            parsedPackages = [pkg]
            preselectMatchingTrip(for: pkg)
        } catch {
            parsedPackages = []
            parseError = error.localizedDescription
        }
    }

    private func preselectMatchingTrip(for pkg: WhereToGoTripPackage) {
        let lower = pkg.trip.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let matched = existingTrips.first(where: { $0.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == lower }) {
            selectedMergeTripID = matched.id
        } else {
            selectedMergeTripID = nil
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let didStart = url.startAccessingSecurityScopedResource()
            defer { if didStart { url.stopAccessingSecurityScopedResource() } }
            do {
                let text = try String(contentsOf: url, encoding: .utf8)
                rawText = text
                runParse()
            } catch {
                parseError = "读取文件失败：\(error.localizedDescription)"
            }
        case .failure(let error):
            parseError = "打开文件失败：\(error.localizedDescription)"
        }
    }

    private func executeImport() async {
        guard !parsedPackages.isEmpty else { return }
        isImporting = true
        defer { isImporting = false }

        do {
            var lastTrip: Trip?
            for pkg in parsedPackages {
                let mergeTarget: Trip?
                if parsedPackages.count == 1 {
                    mergeTarget = selectedMergeTrip
                } else {
                    let key = pkg.trip.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                    mergeTarget = existingTrips.first(where: { $0.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == key })
                }
                let summary = try await AITripImportService.importPackage(
                    pkg,
                    mergeInto: mergeTarget,
                    autoGeocode: autoGeocodeMissingCoords,
                    in: modelContext
                )
                lastTrip = summary.trip
            }
            if let hash = pendingCloudHash {
                CloudTripInboxService.markSynced(hash: hash)
            }
            if let trip = lastTrip {
                onImported(trip)
            }
            dismiss()
        } catch {
            parseError = "导入失败：\(error.localizedDescription)"
        }
    }
}
