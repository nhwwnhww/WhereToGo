import CoreLocation
import MapKit
import SwiftUI
import UIKit

enum ExploreDetailTarget: Identifiable {
    case nearby(NearbyPlaceItem)
    case photoCandidate(PhotoSpotCandidate)
    case savedSpot(PhotoSpot)

    var id: String {
        switch self {
        case .nearby(let item):
            "nearby-\(item.id)"
        case .photoCandidate(let spot):
            "photo-\(spot.id)"
        case .savedSpot(let spot):
            "saved-\(spot.id.uuidString)"
        }
    }

    var coordinate: CLLocationCoordinate2D {
        switch self {
        case .nearby(let item):
            item.coordinate
        case .photoCandidate(let spot):
            spot.coordinate
        case .savedSpot(let spot):
            spot.coordinate
        }
    }
}

struct ExploreSpotDetailSheet: View {
    let target: ExploreDetailTarget
    let userLocation: CLLocation?
    let hasActiveTrip: Bool
    let onNavigate: (String, CLLocationCoordinate2D) -> Void
    let onAddNearbyToTrip: (NearbyPlaceItem) -> Void
    let onSavePhotoCandidate: (PhotoSpotCandidate) -> Void
    let onToggleSavedSpotStatus: (PhotoSpot) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var copiedCoordinate = false

    private var solar: SolarSnapshot {
        SolarCalculator.snapshot(for: target.coordinate)
    }

    private var distanceText: String? {
        LocationService.formattedDistance(from: userLocation, to: target.coordinate)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                    heroHeader
                    titleAndBadges
                    solarAndLocationCard
                    detailBodySection
                }
                .padding(.horizontal, AppTheme.Spacing.medium)
                .padding(.top, AppTheme.Spacing.xSmall)
                .padding(.bottom, 104)
            }
            .background(AppTheme.Colors.screenBackground)
            .safeAreaInset(edge: .bottom) {
                stickyActionBar
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("关闭详情")
                }
            }
        }
    }

    @ViewBuilder
    private var heroHeader: some View {
        switch target {
        case .photoCandidate(let spot):
            if let urlStr = spot.thumbnailURL, let url = URL(string: urlStr) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    default:
                        spotMiniMapHeader(name: spot.title, coordinate: spot.coordinate, icon: spot.mode.systemImage, tint: accentColor)
                    }
                }
                .frame(height: 230)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.large, style: .continuous))
            } else {
                spotMiniMapHeader(name: spot.title, coordinate: spot.coordinate, icon: spot.mode.systemImage, tint: accentColor)
            }

        case .savedSpot(let spot):
            if let fileName = spot.imageFileName, let image = ImageStorageService.loadImage(fileName: fileName) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 230)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.large, style: .continuous))
            } else if let urlStr = spot.thumbnailURL, let url = URL(string: urlStr) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    default:
                        spotMiniMapHeader(name: spot.name, coordinate: spot.coordinate, icon: spot.mode.systemImage, tint: accentColor)
                    }
                }
                .frame(height: 230)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.large, style: .continuous))
            } else {
                spotMiniMapHeader(name: spot.name, coordinate: spot.coordinate, icon: spot.mode.systemImage, tint: accentColor)
            }

        case .nearby(let item):
            spotMiniMapHeader(name: item.name, coordinate: item.coordinate, icon: item.category.iconName, tint: BrandColor.primaryBlue)
        }
    }

    private func spotMiniMapHeader(name: String, coordinate: CLLocationCoordinate2D, icon: String, tint: Color) -> some View {
        ZStack(alignment: .bottomLeading) {
            Map(initialPosition: .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 650, longitudinalMeters: 650))) {
                Marker(name, systemImage: icon, coordinate: coordinate)
                    .tint(tint)
            }
            .allowsHitTesting(false)
            .frame(height: 190)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.large, style: .continuous))

            Label(primaryTagText, systemImage: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(tint, in: Capsule())
                .padding(12)
        }
    }

    private var titleAndBadges: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.xSmall) {
            Text(displayName)
                .font(.title2.weight(.bold))
                .foregroundStyle(.primary)

            HStack(spacing: 8) {
                badgePill(text: primaryTagText, icon: primaryTagIcon, tint: accentColor)

                if let distanceText {
                    badgePill(text: "距你 \(distanceText)", icon: "location.fill", tint: .secondary)
                }

                if case .savedSpot(let spot) = target {
                    Button {
                        onToggleSavedSpotStatus(spot)
                    } label: {
                        badgePill(
                            text: spot.status.displayName,
                            icon: spot.status.systemImage,
                            tint: spot.status == .shot ? BrandColor.landscapeTeal : BrandColor.goldenAmber
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var solarAndLocationCard: some View {
        CardContainer(padding: AppTheme.Layout.compactCardPadding) {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                HStack(spacing: 10) {
                    Image(systemName: solar.phase.systemImage)
                        .font(.title3)
                        .foregroundStyle(BrandColor.goldenAmber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(solar.phase.rawValue) · 太阳\(solar.compassDirection) \(Int(solar.azimuthDegrees.rounded()))°")
                            .font(.subheadline.weight(.semibold))
                        Text(solar.nextHighlightLabel ?? solar.phase.shootingTip)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Divider()

                HStack {
                    Label(coordinateString, systemImage: "location.north.circle")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        UIPasteboard.general.string = coordinateString
                        withAnimation { copiedCoordinate = true }
                        Task {
                            try? await Task.sleep(nanoseconds: 1_500_000_000)
                            await MainActor.run {
                                withAnimation { copiedCoordinate = false }
                            }
                        }
                    } label: {
                        Label(copiedCoordinate ? "已复制" : "复制坐标", systemImage: copiedCoordinate ? "checkmark" : "doc.on.doc")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
        }
    }

    @ViewBuilder
    private var detailBodySection: some View {
        switch target {
        case .nearby(let item):
            CardContainer(padding: AppTheme.Layout.compactCardPadding) {
                VStack(alignment: .leading, spacing: 8) {
                    if !item.address.isEmpty {
                        Label(item.address, systemImage: "mappin.and.ellipse")
                            .font(.subheadline)
                    }
                    if let phone = item.phoneNumber, !phone.isEmpty {
                        Label(phone, systemImage: "phone")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Text("点击下方按钮可选择 Apple Maps 或 Google Maps 导航，或一键加入当前行程。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

        case .photoCandidate(let spot):
            CardContainer(padding: AppTheme.Layout.compactCardPadding) {
                VStack(alignment: .leading, spacing: 8) {
                    Label(spot.shootingTip, systemImage: "sparkles")
                        .font(.subheadline)
                        .foregroundStyle(.primary)

                    if let desc = spot.description, !desc.isEmpty {
                        Label(desc, systemImage: "mappin.and.ellipse")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let artist = spot.artist, !artist.isEmpty {
                        Label("作者：\(artist)", systemImage: "person")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let license = spot.license, !license.isEmpty {
                        Label("来源：\(spot.sourceProvider) (\(license))", systemImage: "doc.plaintext")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Label("来源：\(spot.sourceProvider)", systemImage: "map")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let pageURLStr = spot.pageURL, let url = URL(string: pageURLStr) {
                        Link(destination: url) {
                            Label("查看原图页面", systemImage: "safari")
                                .font(.caption.weight(.semibold))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

        case .savedSpot(let spot):
            CardContainer(padding: AppTheme.Layout.compactCardPadding) {
                VStack(alignment: .leading, spacing: 8) {
                    if let meta = spot.cameraMetaSummary {
                        Label("参考参数：\(meta)", systemImage: "camera.metering.center.weighted")
                            .font(.subheadline.monospacedDigit())
                    }
                    if !spot.bestLightHint.isEmpty {
                        Label(spot.bestLightHint, systemImage: "sun.horizon")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if !spot.notes.isEmpty {
                        Text(spot.notes)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                    } else {
                        Text("暂无备注，可在机位库中管理状态与信息。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var stickyActionBar: some View {
        HStack(spacing: AppTheme.Spacing.small) {
            Button {
                onNavigate(displayName, target.coordinate)
            } label: {
                Label("导航前往", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(accentColor)
            .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.medium))

            secondaryActionButton
        }
        .padding(.horizontal, AppTheme.Spacing.medium)
        .padding(.vertical, AppTheme.Spacing.small)
        .background(.ultraThinMaterial)
    }

    @ViewBuilder
    private var secondaryActionButton: some View {
        switch target {
        case .nearby(let item):
            Button {
                onAddNearbyToTrip(item)
                dismiss()
            } label: {
                Label(hasActiveTrip ? "加入行程" : "先建行程", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .padding(.horizontal, 12)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.medium))

        case .photoCandidate(let spot):
            Button {
                onSavePhotoCandidate(spot)
                dismiss()
            } label: {
                Label("收藏机位", systemImage: "bookmark.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .padding(.horizontal, 12)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.medium))

        case .savedSpot(let spot):
            Button {
                onToggleSavedSpotStatus(spot)
            } label: {
                Label(spot.status == .shot ? "标为想去" : "标为已拍", systemImage: spot.status == .shot ? "bookmark" : "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .padding(.horizontal, 12)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.medium))
        }
    }

    private func badgePill(text: String, icon: String, tint: Color) -> some View {
        Label(text, systemImage: icon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(tint.opacity(0.12), in: Capsule())
    }

    private var displayName: String {
        switch target {
        case .nearby(let item):
            item.name
        case .photoCandidate(let spot):
            spot.title
        case .savedSpot(let spot):
            spot.name
        }
    }

    private var primaryTagText: String {
        switch target {
        case .nearby(let item):
            item.category.displayName
        case .photoCandidate(let spot):
            "\(spot.mode.displayName)机位"
        case .savedSpot(let spot):
            "私人机位 · \(spot.mode.displayName)"
        }
    }

    private var primaryTagIcon: String {
        switch target {
        case .nearby(let item):
            item.category.iconName
        case .photoCandidate(let spot):
            spot.mode.systemImage
        case .savedSpot(let spot):
            spot.mode.systemImage
        }
    }

    private var accentColor: Color {
        switch target {
        case .nearby:
            BrandColor.primaryBlue
        case .photoCandidate(let spot):
            spot.mode == .portrait ? BrandColor.portraitCoral : BrandColor.landscapeTeal
        case .savedSpot(let spot):
            spot.mode == .portrait ? BrandColor.portraitCoral : BrandColor.goldenAmber
        }
    }

    private var coordinateString: String {
        String(format: "%.6f, %.6f", target.coordinate.latitude, target.coordinate.longitude)
    }
}
