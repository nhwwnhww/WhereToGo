import SwiftData
import SwiftUI
import UIKit

struct PhotosListView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var pickerSource: ImagePickerSource?
    @State private var saveError: String?
    @State private var isShowingSourceDialog = false

    let trip: Trip

    var body: some View {
        Group {
            if sortedPhotos.isEmpty {
                emptyContent
            } else {
                photosGrid
            }
        }
        .navigationTitle("相册")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isShowingSourceDialog = true
                } label: {
                    Image(systemName: "plus")
                        .accessibilityTapTarget()
                }
                .accessibilityLabel("添加照片")
            }
        }
        .confirmationDialog("添加照片", isPresented: $isShowingSourceDialog, titleVisibility: .visible) {
            Button("拍照") {
                pickerSource = .camera
            }

            Button("从相册选择") {
                pickerSource = .photoLibrary
            }

            Button("取消", role: .cancel) {}
        }
        .sheet(item: $pickerSource) { source in
            ImagePickerView(source: source) { image in
                pickerSource = nil
                savePickedImage(image)
            } onCancel: {
                pickerSource = nil
            }
        }
        .alert("保存照片失败", isPresented: hasSaveError) {
            Button("确定") {
                saveError = nil
            }
        } message: {
            Text(saveError ?? "请稍后重试。")
        }
        .background(AppTheme.Colors.screenBackground)
    }

    private var emptyContent: some View {
        EmptyStateView(
            title: "还没有照片",
            message: "拍下景点、餐厅、收据或路上的瞬间。",
            systemImage: "photo.on.rectangle",
            actionTitle: "添加照片",
            actionAccessibilityLabel: "添加照片"
        ) {
            isShowingSourceDialog = true
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, AppTheme.Spacing.medium)
    }

    private var photosGrid: some View {
        ScrollView {
            LazyVGrid(columns: gridColumns, spacing: AppTheme.Spacing.medium) {
                ForEach(sortedPhotos) { photo in
                    NavigationLink {
                        PhotoDetailView(photo: photo, trip: trip)
                    } label: {
                        PhotoGridCard(photo: photo)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(AppTheme.Spacing.medium)
        }
    }

    private var gridColumns: [GridItem] {
        [
            GridItem(.flexible(), spacing: AppTheme.Spacing.medium),
            GridItem(.flexible(), spacing: AppTheme.Spacing.medium)
        ]
    }

    private var sortedPhotos: [PhotoEntry] {
        trip.photos.sorted { lhs, rhs in
            lhs.capturedAt > rhs.capturedAt
        }
    }

    private var hasSaveError: Binding<Bool> {
        Binding(
            get: { saveError != nil },
            set: { newValue in
                if !newValue {
                    saveError = nil
                }
            }
        )
    }

    private func savePickedImage(_ image: UIImage) {
        do {
            try PhotoEntryService.addPhoto(image, to: trip, in: modelContext)
        } catch let error as PhotoEntrySaveError {
            saveError = error.userMessage
        } catch {
            saveError = "照片没有保存成功，请稍后重试。"
        }
    }
}

private struct PhotoGridCard: View {
    let photo: PhotoEntry

    var body: some View {
        CardContainer(padding: AppTheme.Layout.compactCardPadding) {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                thumbnail
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.small, style: .continuous))

                VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                    Text(titleText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Label(capturedAtText, systemImage: "calendar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("照片，\(titleText)，拍摄时间 \(capturedAtText)")
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let image = ImageStorageService.loadImage(fileName: photo.imageFileName) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .accessibilityLabel("照片缩略图，\(titleText)，拍摄时间 \(capturedAtText)")
        } else {
            ZStack {
                AppTheme.Colors.elevatedBackground

                VStack(spacing: AppTheme.Spacing.xSmall) {
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.system(size: AppTheme.IconSize.medium, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)

                    Text("图片无法显示")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(AppTheme.Spacing.small)
            }
            .accessibilityLabel("照片缩略图无法显示，\(titleText)，拍摄时间 \(capturedAtText)")
        }
    }

    private var titleText: String {
        photo.title.isEmpty ? "旅行照片" : photo.title
    }

    private var capturedAtText: String {
        AppTheme.DateFormats.string(photo.capturedAt, format: AppTheme.DateFormats.shortDate)
    }
}

#Preview {
    NavigationStack {
        PhotosListView(trip: TripModulePreviewData.trip)
    }
    .modelContainer(TripModulePreviewData.container)
}
