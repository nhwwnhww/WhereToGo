import CoreLocation
import PhotosUI
import SwiftData
import SwiftUI
import UIKit

struct PhotoSpotImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let defaultCoordinate: CLLocationCoordinate2D?

    @State private var selectedItem: PhotosPickerItem?
    @State private var previewImage: UIImage?
    @State private var rawImageData: Data?
    @State private var exif = PhotoEXIFMetadata()

    @State private var name: String = ""
    @State private var mode: PhotoSpotMode = .landscape
    @State private var status: PhotoSpotStatus = .shot
    @State private var latitudeText: String = ""
    @State private var longitudeText: String = ""
    @State private var notes: String = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("样片（自动读取 EXIF GPS / 焦段 / 光圈）") {
                    PhotosPicker(selection: $selectedItem, matching: .images, photoLibrary: .shared()) {
                        if let previewImage {
                            Image(uiImage: previewImage)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 180)
                                .frame(maxWidth: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        } else {
                            HStack {
                                Image(systemName: "photo.on.rectangle.angled")
                                    .font(.title2)
                                Text("从相册选择样片")
                                Spacer()
                            }
                            .padding(.vertical, 20)
                        }
                    }

                    if exif.hasCameraSettings {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("已读取相机参数")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(cameraSummary)
                                .font(.subheadline.monospacedDigit())
                        }
                    }
                }

                Section("机位信息") {
                    TextField("机位名称（例如：港湾大桥日落观景台）", text: $name)
                    Picker("类型", selection: $mode) {
                        ForEach(PhotoSpotMode.allCases) { item in
                            Label(item.displayName, systemImage: item.systemImage).tag(item)
                        }
                    }
                    Picker("状态", selection: $status) {
                        ForEach(PhotoSpotStatus.allCases) { item in
                            Label(item.displayName, systemImage: item.systemImage).tag(item)
                        }
                    }
                }

                Section("精确 GPS 坐标") {
                    TextField("纬度 Latitude", text: $latitudeText)
                        .keyboardType(.decimalPad)
                    TextField("经度 Longitude", text: $longitudeText)
                        .keyboardType(.decimalPad)
                }

                Section("机位备注") {
                    TextField("站位、焦段建议、最佳时间或人像构图提醒…", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle("导入私人机位")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { saveSpot() }
                        .disabled(!canSave)
                }
            }
            .onAppear {
                if let defaultCoordinate, latitudeText.isEmpty && longitudeText.isEmpty {
                    latitudeText = String(format: "%.6f", defaultCoordinate.latitude)
                    longitudeText = String(format: "%.6f", defaultCoordinate.longitude)
                }
            }
            .onChange(of: selectedItem) { _, newItem in
                Task { await loadSelectedImage(newItem) }
            }
            .alert("无法保存机位", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("确定") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && Double(latitudeText) != nil
            && Double(longitudeText) != nil
    }

    private var cameraSummary: String {
        var parts: [String] = []
        if let fl = exif.focalLengthMM { parts.append("\(Int(fl.rounded()))mm") }
        if let ap = exif.aperture { parts.append(String(format: "f/%.1f", ap)) }
        if let exp = exif.exposureTime { parts.append(exp) }
        if let iso = exif.iso { parts.append("ISO \(iso)") }
        return parts.joined(separator: " · ")
    }

    private func loadSelectedImage(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        rawImageData = data
        previewImage = UIImage(data: data)

        let parsed = PhotoEXIFService.extractMetadata(from: data)
        exif = parsed

        if let lat = parsed.latitude, let lon = parsed.longitude {
            latitudeText = String(format: "%.6f", lat)
            longitudeText = String(format: "%.6f", lon)
        }
    }

    private func saveSpot() {
        guard
            let lat = Double(latitudeText),
            let lon = Double(longitudeText),
            (-90...90).contains(lat),
            (-180...180).contains(lon)
        else {
            errorMessage = "请输入有效的经纬度坐标。"
            return
        }

        var savedFileName: String?
        if let image = previewImage {
            savedFileName = try? ImageStorageService.saveImage(image)
        }

        let solar = SolarCalculator.snapshot(for: CLLocationCoordinate2D(latitude: lat, longitude: lon), date: exif.capturedAt ?? .now)
        let spot = PhotoSpot(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            mode: mode,
            status: status,
            latitude: lat,
            longitude: lon,
            focalLengthMM: exif.focalLengthMM,
            aperture: exif.aperture,
            exposureTime: exif.exposureTime,
            iso: exif.iso,
            bestLightHint: "\(solar.phase.rawValue) · 太阳\(solar.compassDirection)",
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            imageFileName: savedFileName,
            sourceProvider: "EXIF import",
            capturedAt: exif.capturedAt
        )

        modelContext.insert(spot)
        do {
            try modelContext.save()
            dismiss()
        } catch {
            errorMessage = "保存失败，请重试。"
        }
    }
}
