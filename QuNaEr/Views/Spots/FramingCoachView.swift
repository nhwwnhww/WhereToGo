import CoreLocation
import PhotosUI
import SwiftData
import SwiftUI
import UIKit

struct FramingCoachView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let initialMode: PhotoSpotMode
    let currentLocation: CLLocation?
    let solarSnapshot: SolarSnapshot?
    let liveWeather: LiveWeatherSnapshot?

    @State private var mode: PhotoSpotMode
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showingCameraPicker = false

    @State private var loadedImage: UIImage?
    @State private var extractedEXIF: PhotoEXIFMetadata?
    @State private var analysisResult: FramingAnalysisResult?
    @State private var isAnalyzing = false
    @State private var showOverlayHUD = true

    @State private var spotName: String = ""
    @State private var savedSuccessBanner: String?

    init(
        initialMode: PhotoSpotMode = .landscape,
        currentLocation: CLLocation? = nil,
        solarSnapshot: SolarSnapshot? = nil,
        liveWeather: LiveWeatherSnapshot? = nil
    ) {
        self.initialMode = (initialMode == .both) ? .landscape : initialMode
        self.currentLocation = currentLocation
        self.solarSnapshot = solarSnapshot
        self.liveWeather = liveWeather
        _mode = State(initialValue: (initialMode == .both) ? .landscape : initialMode)
    }

    private var accentColor: Color {
        mode == .portrait ? BrandColor.portraitCoral : BrandColor.landscapeTeal
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: AppTheme.Spacing.medium) {
                    modeToggleHeader
                    photoStageCard

                    if isAnalyzing {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("正在通过本机 Vision 分析水平线、主体构图与影调…")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                    } else if let result = analysisResult {
                        scoreAndParamsCard(result)
                        tipsListCard(result)
                        saveToLibraryCard(result)
                    } else {
                        quickGuideCard
                    }
                }
                .padding(.horizontal, AppTheme.Spacing.medium)
                .padding(.vertical, AppTheme.Spacing.small)
            }
            .background(AppTheme.Colors.screenBackground)
            .navigationTitle("取景小助手")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                if loadedImage != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showOverlayHUD.toggle()
                            }
                        } label: {
                            Image(systemName: showOverlayHUD ? "grid" : "grid.circle")
                        }
                        .accessibilityLabel(showOverlayHUD ? "隐藏构图辅助线" : "显示构图辅助线")
                    }
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task { await handlePickedPhoto(newItem) }
            }
            .onChange(of: mode) { _, _ in
                if let img = loadedImage {
                    Task { await runAnalysis(on: img) }
                }
            }
            .fullScreenCover(isPresented: $showingCameraPicker) {
                FramingCameraPicker { image in
                    showingCameraPicker = false
                    guard let image else { return }
                    loadedImage = image
                    extractedEXIF = nil
                    savedSuccessBanner = nil
                    Task { await runAnalysis(on: image) }
                }
                .ignoresSafeArea()
            }
        }
    }

    // MARK: - 顶部模式切换

    private var modeToggleHeader: some View {
        HStack(spacing: 8) {
            modePill(.landscape, title: "风光取景", icon: "mountain.2.fill")
            modePill(.portrait, title: "人像取景", icon: "person.crop.rectangle.fill")
        }
        .padding(4)
        .background(AppTheme.Colors.cardBackground, in: Capsule())
    }

    private func modePill(_ target: PhotoSpotMode, title: String, icon: String) -> some View {
        let isSelected = mode == target
        let tint = target == .portrait ? BrandColor.portraitCoral : BrandColor.landscapeTeal
        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                mode = target
            }
        } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .foregroundStyle(isSelected ? .white : .primary)
                .background(isSelected ? tint : .clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 照片舞台与构图 HUD 叠加层

    private var photoStageCard: some View {
        VStack(spacing: 12) {
            if let image = loadedImage {
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .frame(maxHeight: 320)
                        .overlay {
                            if showOverlayHUD, let overlay = analysisResult?.overlay {
                                FramingHUDOverlay(
                                    overlay: overlay,
                                    accentColor: accentColor
                                )
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    if let result = analysisResult {
                        HStack(spacing: 4) {
                            Text("\(result.overallScore)")
                                .font(.headline.monospacedDigit().weight(.heavy))
                            Text("分 · \(result.scoreLabel)")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(scoreBadgeColor(result.overallScore), in: Capsule())
                        .padding(10)
                    }
                }

                if let exif = extractedEXIF, exif.hasCameraSettings {
                    HStack(spacing: 8) {
                        Image(systemName: "camera.aperture")
                            .foregroundStyle(accentColor)
                        Text(exifSummaryText(exif))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Spacer()
                        if exif.coordinate != nil {
                            Label("含 GPS", systemImage: "location.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(BrandColor.landscapeTeal)
                        }
                    }
                    .padding(.horizontal, 4)
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "viewfinder.circle.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(accentColor)
                    Text("拍一张现场试拍图，或从相册选图")
                        .font(.headline)
                    Text("离线分析地平线、九宫格主体、人像留白与高光动态范围，结合实时太阳方位和天气给出焦段与站位建议。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .padding(.horizontal, 12)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(accentColor.opacity(0.08))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(accentColor.opacity(0.28), style: StrokeStyle(lineWidth: 1.2, dash: [6, 5]))
                        }
                )
            }

            HStack(spacing: 10) {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button {
                        showingCameraPicker = true
                    } label: {
                        Label("拍照取景", systemImage: "camera.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accentColor)
                }

                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Label(loadedImage == nil ? "从相册选图" : "换一张分析", systemImage: "photo.on.rectangle")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                .tint(accentColor)
            }
        }
        .padding(14)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: - 推荐参数与诊断列表

    private func scoreAndParamsCard(_ result: FramingAnalysisResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(result.headline)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            HStack(spacing: 8) {
                paramChip(title: "推荐焦段", value: result.recommendedFocalLength, icon: "camera.metering.center.weighted")
                paramChip(title: "曝光思路", value: result.recommendedExposure, icon: "dial.medium")
            }

            HStack(spacing: 8) {
                Image(systemName: solarSnapshot?.phase.systemImage ?? "sun.horizon.fill")
                    .foregroundStyle(BrandColor.goldenAmber)
                Text("光线窗口：\(result.recommendedLightHint)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(BrandColor.goldenAmber.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .padding(14)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func paramChip(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.bold))
                .foregroundStyle(.primary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(AppTheme.Colors.elevatedBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func tipsListCard(_ result: FramingAnalysisResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("站位、构图与用光诊断")
                .font(.headline)

            ForEach(result.tips) { tip in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: tip.systemImage)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(severityColor(tip.severity))
                        .frame(width: 28, height: 28)
                        .background(severityColor(tip.severity).opacity(0.14), in: Circle())

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(tip.category)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(severityColor(tip.severity))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(severityColor(tip.severity).opacity(0.12), in: Capsule())

                            Text(tip.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                        }

                        Text(tip.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - 一键存入私人机位库

    private func saveToLibraryCard(_ result: FramingAnalysisResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("收录到私人机位库")
                .font(.headline)

            TextField("给这个机位起个名字（例如：南岸公园日落机位）", text: $spotName)
                .textFieldStyle(.roundedBorder)

            if let banner = savedSuccessBanner {
                Label(banner, systemImage: "checkmark.seal.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BrandColor.landscapeTeal)
            }

            Button {
                saveAnalyzedSpot(result)
            } label: {
                Label("带参数与构图笔记存入机位库", systemImage: "bookmark.fill")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(accentColor)
        }
        .padding(14)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var quickGuideCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("当前现场光线速览", systemImage: solarSnapshot?.phase.systemImage ?? "sun.max.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(BrandColor.goldenAmber)
            if let solar = solarSnapshot {
                Text("\(solar.phase.rawValue) · 太阳位于\(solar.compassDirection)（高度 \(Int(solar.elevationDegrees.rounded()))°）")
                    .font(.caption.weight(.medium))
                Text(solar.phase.shootingTip)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("选一张照片或现场试拍，我会结合 Apple Vision 视觉分析和实时光线帮你检查构图。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let weather = liveWeather {
                Text("天气联动：\(Int(weather.temperatureC.rounded()))°C \(weather.conditionTitle) · \(weather.photographyWeatherHint)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(AppTheme.Colors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - 逻辑处理

    private func handlePickedPhoto(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else {
            return
        }
        let exif = PhotoEXIFService.extractMetadata(from: data)
        await MainActor.run {
            self.loadedImage = image
            self.extractedEXIF = exif
            self.savedSuccessBanner = nil
        }
        await runAnalysis(on: image)
    }

    private func runAnalysis(on image: UIImage) async {
        await MainActor.run { isAnalyzing = true }
        let result = await FramingCoachService.analyze(
            image: image,
            mode: mode,
            solar: solarSnapshot,
            weather: liveWeather,
            exif: extractedEXIF
        )
        await MainActor.run {
            self.analysisResult = result
            self.isAnalyzing = false
        }
    }

    private func saveAnalyzedSpot(_ result: FramingAnalysisResult) {
        let coord = extractedEXIF?.coordinate ?? currentLocation?.coordinate ?? CLLocationCoordinate2D(latitude: -27.4698, longitude: 153.0251)
        let trimmedName = spotName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty
            ? "\(mode.displayName)取景机位 · \(Date().formatted(.dateTime.month().day().hour().minute()))"
            : trimmedName

        var savedFileName: String?
        if let image = loadedImage {
            savedFileName = try? ImageStorageService.saveImage(image, compressionQuality: 0.85)
        }

        let tipsSummary = result.tips
            .prefix(3)
            .map { "[\($0.category)] \($0.title)：\($0.detail)" }
            .joined(separator: "\n")

        let spot = PhotoSpot(
            name: finalName,
            mode: mode,
            status: .shot,
            latitude: coord.latitude,
            longitude: coord.longitude,
            address: extractedEXIF?.coordinate != nil ? "来自照片 EXIF 精准坐标" : "来自现场 GPS 坐标",
            focalLengthMM: extractedEXIF?.focalLengthMM,
            aperture: extractedEXIF?.aperture,
            exposureTime: extractedEXIF?.exposureTime,
            iso: extractedEXIF?.iso,
            bestLightHint: "\(result.recommendedLightHint) · \(result.recommendedFocalLength)",
            notes: "取景评分 \(result.overallScore) 分\n\(tipsSummary)",
            imageFileName: savedFileName,
            sourceProvider: "Framing Coach",
            capturedAt: extractedEXIF?.capturedAt ?? .now
        )

        modelContext.insert(spot)
        do {
            try modelContext.save()
            savedSuccessBanner = "已保存到「机位」库（含构图建议与参数）"
        } catch {
            savedSuccessBanner = "保存失败，请重试"
        }
    }

    private func scoreBadgeColor(_ score: Int) -> Color {
        if score >= 86 { return BrandColor.landscapeTeal }
        if score >= 74 { return BrandColor.goldenAmber }
        return BrandColor.portraitCoral
    }

    private func severityColor(_ severity: FramingTipSeverity) -> Color {
        switch severity {
        case .good: BrandColor.landscapeTeal
        case .adjust: BrandColor.goldenAmber
        case .warning: BrandColor.portraitCoral
        }
    }

    private func exifSummaryText(_ exif: PhotoEXIFMetadata) -> String {
        var parts: [String] = []
        if let f = exif.focalLengthMM { parts.append("\(Int(f.rounded()))mm") }
        if let a = exif.aperture { parts.append(String(format: "f/%.1f", a)) }
        if let e = exif.exposureTime { parts.append(e) }
        if let iso = exif.iso { parts.append("ISO \(iso)") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - 视觉构图 HUD 叠加层（三分线 + 显著主体框 + 人脸框 + 地平线倾角）

private struct FramingHUDOverlay: View {
    let overlay: FramingOverlayData
    let accentColor: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                // 九宫格三分线
                Path { path in
                    for i in 1...2 {
                        let x = w * CGFloat(i) / 3.0
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: h))

                        let y = h * CGFloat(i) / 3.0
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: w, y: y))
                    }
                }
                .stroke(.white.opacity(0.45), lineWidth: 0.8)

                // 主体显著性区域框
                if let rect = overlay.salientRect {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        .frame(width: rect.width * w, height: rect.height * h)
                        .position(x: rect.midX * w, y: rect.midY * h)
                }

                // 人脸检测框
                ForEach(Array(overlay.faceRects.enumerated()), id: \.offset) { _, face in
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(BrandColor.goldenAmber, lineWidth: 2)
                        .frame(width: face.width * w, height: face.height * h)
                        .position(x: face.midX * w, y: face.midY * h)
                }

                // 地平线倾斜参考线（倾斜 > 1.2° 时高亮提示）
                if let deg = overlay.horizonTiltDegrees, abs(deg) >= 1.2 {
                    Rectangle()
                        .fill(abs(deg) >= 2.2 ? BrandColor.portraitCoral : BrandColor.goldenAmber)
                        .frame(width: w * 0.72, height: 2)
                        .rotationEffect(.degrees(deg))
                        .position(x: w / 2, y: h / 2)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 相机取景桥接器

private struct FramingCameraPicker: UIViewControllerRepresentable {
    let onPicked: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPicked: onPicked)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onPicked: (UIImage?) -> Void

        init(onPicked: @escaping (UIImage?) -> Void) {
            self.onPicked = onPicked
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let image = info[.originalImage] as? UIImage
            onPicked(image)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onPicked(nil)
        }
    }
}
