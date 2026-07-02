import AVFoundation
import Photos
import SwiftUI
import UIKit

enum ImagePickerSource: String, CaseIterable, Identifiable {
    case camera
    case photoLibrary

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .camera:
            "相机"
        case .photoLibrary:
            "相册"
        }
    }

    var uiSourceType: UIImagePickerController.SourceType {
        switch self {
        case .camera:
            .camera
        case .photoLibrary:
            .photoLibrary
        }
    }

    var isAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(uiSourceType)
    }
}

struct ImagePickerView: View {
    let source: ImagePickerSource
    let onImagePicked: (UIImage) -> Void
    let onCancel: () -> Void

    @State private var activeSource: ImagePickerSource
    @State private var permissionState: ImagePickerPermissionState = .checking

    init(
        source: ImagePickerSource,
        onImagePicked: @escaping (UIImage) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.source = source
        self.onImagePicked = onImagePicked
        self.onCancel = onCancel
        _activeSource = State(initialValue: source)
    }

    var body: some View {
        Group {
            if !activeSource.isAvailable {
                unavailableContent
            } else if permissionState.isAllowed {
                ImagePickerController(
                    source: activeSource,
                    onImagePicked: onImagePicked,
                    onCancel: onCancel
                )
                .ignoresSafeArea()
            } else if permissionState == .checking {
                checkingContent
            } else {
                permissionDeniedContent
            }
        }
        .onChange(of: source) { _, newSource in
            activeSource = newSource
        }
        .task(id: activeSource) {
            await updatePermissionState(for: activeSource)
        }
    }

    private var checkingContent: some View {
        ZStack {
            AppTheme.Colors.screenBackground.ignoresSafeArea()

            ProgressView("正在检查权限...")
                .padding(AppTheme.Spacing.large)
                .accessibilityLabel("正在检查图片访问权限")
        }
    }

    private var unavailableContent: some View {
        ZStack {
            AppTheme.Colors.screenBackground.ignoresSafeArea()

            VStack(spacing: AppTheme.Spacing.medium) {
                EmptyStateView(
                    title: unavailableTitle,
                    message: unavailableMessage,
                    systemImage: activeSource == .camera ? "camera.fill" : "photo.on.rectangle",
                    actionTitle: fallbackSource == nil ? "关闭" : "从相册选择",
                    actionAccessibilityLabel: fallbackSource == nil ? "关闭图片选择器" : "从相册选择图片"
                ) {
                    if let fallbackSource {
                        activeSource = fallbackSource
                    } else {
                        onCancel()
                    }
                }

                if fallbackSource != nil {
                    SecondaryActionButton(
                        "取消",
                        systemImage: "xmark",
                        accessibilityLabel: "取消图片选择"
                    ) {
                        onCancel()
                    }
                    .frame(maxWidth: 260)
                }
            }
            .padding(AppTheme.Spacing.medium)
        }
    }

    private var permissionDeniedContent: some View {
        ZStack {
            AppTheme.Colors.screenBackground.ignoresSafeArea()

            VStack(spacing: AppTheme.Spacing.medium) {
                EmptyStateView(
                    title: permissionDeniedTitle,
                    message: permissionDeniedMessage,
                    systemImage: activeSource == .camera ? "camera.fill" : "photo.on.rectangle",
                    actionTitle: "打开设置",
                    actionAccessibilityLabel: "打开系统设置"
                ) {
                    openAppSettings()
                }

                SecondaryActionButton(
                    "取消",
                    systemImage: "xmark",
                    accessibilityLabel: "取消图片选择"
                ) {
                    onCancel()
                }
                .frame(maxWidth: 260)
            }
            .padding(AppTheme.Spacing.medium)
        }
    }

    private var fallbackSource: ImagePickerSource? {
        guard activeSource == .camera, ImagePickerSource.photoLibrary.isAvailable else {
            return nil
        }

        return .photoLibrary
    }

    private var unavailableTitle: String {
        switch activeSource {
        case .camera:
            "无法使用相机"
        case .photoLibrary:
            "无法打开相册"
        }
    }

    private var unavailableMessage: String {
        if activeSource == .camera, fallbackSource != nil {
            return "当前设备不支持相机，可以从相册选择图片。"
        }

        return "当前设备不支持\(activeSource.displayName)，请稍后重试。"
    }

    private var permissionDeniedTitle: String {
        switch activeSource {
        case .camera:
            "没有相机权限"
        case .photoLibrary:
            "没有相册权限"
        }
    }

    private var permissionDeniedMessage: String {
        switch activeSource {
        case .camera:
            "请在系统设置中允许访问相机，然后再添加照片或收据。"
        case .photoLibrary:
            "请在系统设置中允许访问照片，然后再从相册选择图片。"
        }
    }

    @MainActor
    private func updatePermissionState(for source: ImagePickerSource) async {
        permissionState = .checking

        switch source {
        case .camera:
            permissionState = await cameraPermissionState()
        case .photoLibrary:
            permissionState = await photoLibraryPermissionState()
        }
    }

    private func cameraPermissionState() async -> ImagePickerPermissionState {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return .allowed
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            return granted ? .allowed : .denied
        case .denied, .restricted:
            return .denied
        @unknown default:
            return .denied
        }
    }

    private func photoLibraryPermissionState() async -> ImagePickerPermissionState {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized, .limited:
            return .allowed
        case .notDetermined:
            let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            return (status == .authorized || status == .limited) ? .allowed : .denied
        case .denied, .restricted:
            return .denied
        @unknown default:
            return .denied
        }
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else {
            return
        }

        UIApplication.shared.open(url)
    }
}

private enum ImagePickerPermissionState: Equatable {
    case checking
    case allowed
    case denied

    var isAllowed: Bool {
        self == .allowed
    }
}

private struct ImagePickerController: UIViewControllerRepresentable {
    let source: ImagePickerSource
    let onImagePicked: (UIImage) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = source.uiSourceType
        picker.delegate = context.coordinator
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {
        guard uiViewController.sourceType != source.uiSourceType else {
            return
        }

        uiViewController.sourceType = source.uiSourceType
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onImagePicked: onImagePicked,
            onCancel: onCancel
        )
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let onImagePicked: (UIImage) -> Void
        let onCancel: () -> Void

        init(
            onImagePicked: @escaping (UIImage) -> Void,
            onCancel: @escaping () -> Void
        ) {
            self.onImagePicked = onImagePicked
            self.onCancel = onCancel
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                onImagePicked(image)
            } else {
                onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCancel()
        }
    }
}

#Preview("Camera Fallback") {
    ImagePickerView(source: .camera) { _ in
    } onCancel: {
    }
}
