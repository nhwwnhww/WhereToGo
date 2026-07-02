import SwiftData
import SwiftUI
import UIKit

struct PhotoDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var isShowingEditForm = false
    @State private var isShowingDeleteConfirmation = false
    @State private var operationError: String?

    let photo: PhotoEntry
    let trip: Trip?

    init(photo: PhotoEntry, trip: Trip? = nil) {
        self.photo = photo
        self.trip = trip
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                imageCard
                metadataCard
                notesCard
            }
            .padding(AppTheme.Spacing.medium)
        }
        .navigationTitle(photo.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("编辑") {
                    isShowingEditForm = true
                }
                .accessibilityLabel("编辑照片信息")

                Button(role: .destructive) {
                    isShowingDeleteConfirmation = true
                } label: {
                    Image(systemName: "trash")
                        .accessibilityTapTarget()
                }
                .accessibilityLabel("删除照片")
            }
        }
        .sheet(isPresented: $isShowingEditForm) {
            NavigationStack {
                PhotoEditFormView(photo: photo)
            }
        }
        .confirmationDialog("删除照片？", isPresented: $isShowingDeleteConfirmation, titleVisibility: .visible) {
            Button("删除照片", role: .destructive) {
                deletePhoto()
            }

            Button("取消", role: .cancel) {}
        } message: {
            Text("这会删除照片记录，并尝试删除本地图片文件。")
        }
        .alert("操作失败", isPresented: isShowingOperationError) {
            Button("确定") {
                operationError = nil
            }
        } message: {
            Text(operationError ?? "请稍后重试。")
        }
        .background(AppTheme.Colors.screenBackground)
    }

    private var imageCard: some View {
        CardContainer {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous))
                    .accessibilityLabel("照片大图，\(titleText)，拍摄时间 \(capturedAtText)")
            } else {
                PhotoMissingImageView()
            }
        }
    }

    private var metadataCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                SectionHeaderView(title: "照片信息")

                PhotoDetailRow(
                    title: "标题",
                    value: titleText,
                    systemImage: "textformat"
                )

                PhotoDetailRow(
                    title: "拍摄时间",
                    value: capturedAtText,
                    systemImage: "calendar"
                )

                if let coordinateText {
                    PhotoDetailRow(
                        title: "坐标",
                        value: coordinateText,
                        systemImage: "scope"
                    )
                }
            }
        }
    }

    private var notesCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                SectionHeaderView(title: "备注")

                Text(notesText)
                    .font(.body)
                    .foregroundStyle(photo.notes.isEmpty ? AppTheme.Colors.secondaryText : .primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var image: UIImage? {
        ImageStorageService.loadImage(fileName: photo.imageFileName)
    }

    private var titleText: String {
        photo.title.isEmpty ? "未命名照片" : photo.title
    }

    private var capturedAtText: String {
        AppTheme.DateFormats.string(photo.capturedAt, format: AppTheme.DateFormats.dateTime)
    }

    private var notesText: String {
        photo.notes.isEmpty ? "未填写备注" : photo.notes
    }

    private var coordinateText: String? {
        guard let latitude = photo.latitude, let longitude = photo.longitude else {
            return nil
        }

        return String(format: "%.6f, %.6f", latitude, longitude)
    }

    private var isShowingOperationError: Binding<Bool> {
        Binding(
            get: { operationError != nil },
            set: { newValue in
                if !newValue {
                    operationError = nil
                }
            }
        )
    }

    private func deletePhoto() {
        let fileName = photo.imageFileName

        do {
            try ImageStorageService.deleteImage(fileName: fileName)
            trip?.photos.removeAll { $0.id == photo.id }
            modelContext.delete(photo)
            try modelContext.save()
            dismiss()
        } catch {
            operationError = "删除照片失败，请稍后重试。"
        }
    }
}

private struct PhotoDetailRow: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text(value)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: AppTheme.IconSize.medium, height: AppTheme.IconSize.medium)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct PhotoMissingImageView: View {
    var body: some View {
        VStack(spacing: AppTheme.Spacing.small) {
            Image(systemName: "photo.badge.exclamationmark")
                .font(.system(size: AppTheme.IconSize.large, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            VStack(spacing: AppTheme.Spacing.xxSmall) {
                Text("图片文件缺失")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text("原图片可能已被移动或删除，当前无法显示。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(AppTheme.Spacing.large)
        .background(
            AppTheme.Colors.elevatedBackground,
            in: RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }
}

private struct PhotoEditFormView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let photo: PhotoEntry

    @State private var title: String
    @State private var notes: String
    @State private var capturedAt: Date
    @State private var saveError: String?
    @FocusState private var focusedField: PhotoEditField?

    init(photo: PhotoEntry) {
        self.photo = photo
        _title = State(initialValue: photo.title)
        _notes = State(initialValue: photo.notes)
        _capturedAt = State(initialValue: photo.capturedAt)
    }

    var body: some View {
        Form {
            Section("照片") {
                TextField("标题", text: $title)
                    .textInputAutocapitalization(.sentences)
                    .focused($focusedField, equals: .title)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .notes }

                DatePicker("拍摄时间", selection: $capturedAt)
            }

            Section("备注") {
                TextField("备注", text: $notes, axis: .vertical)
                    .lineLimit(3...8)
                    .focused($focusedField, equals: .notes)
            }

            if let saveError {
                Section {
                    Label(saveError, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("编辑照片")
        .navigationBarTitleDisplayMode(.inline)
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(AppTheme.Colors.screenBackground)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") {
                    dismiss()
                }
                .accessibilityLabel("取消编辑照片")
            }

            ToolbarItem(placement: .confirmationAction) {
                Button("保存") {
                    save()
                }
                .accessibilityLabel("保存照片信息")
            }

            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    focusedField = nil
                }
                .accessibilityLabel("收起键盘")
            }
        }
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedNotes: String {
        notes.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func save() {
        photo.title = trimmedTitle.isEmpty ? "旅行照片" : trimmedTitle
        photo.notes = trimmedNotes
        photo.capturedAt = capturedAt
        photo.updatedAt = .now

        do {
            try modelContext.save()
            dismiss()
        } catch {
            saveError = "保存失败，请稍后重试。"
        }
    }
}

private enum PhotoEditField: Hashable {
    case title
    case notes
}

#Preview {
    NavigationStack {
        PhotoDetailView(photo: TripModulePreviewData.trip.photos[0])
    }
    .modelContainer(TripModulePreviewData.container)
}
