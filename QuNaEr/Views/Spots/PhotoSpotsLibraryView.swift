import MapKit
import SwiftData
import SwiftUI

struct PhotoSpotsLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \PhotoSpot.createdAt, order: .reverse) private var spots: [PhotoSpot]

    @State private var selectedMode: PhotoSpotMode? = nil
    @State private var selectedStatus: PhotoSpotStatus? = nil
    @State private var showingImportSheet = false
    @State private var showingFramingCoach = false

    private var filteredSpots: [PhotoSpot] {
        spots.filter { spot in
            let modeMatch = selectedMode == nil || spot.mode == selectedMode || spot.mode == .both
            let statusMatch = selectedStatus == nil || spot.status == selectedStatus
            return modeMatch && statusMatch
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if spots.isEmpty {
                    EmptyStateView(
                        title: "还没有收藏机位",
                        message: "从「探索」页收藏开源摄影机位，或直接从相册导入样片自动提取 GPS 与焦段参数。",
                        systemImage: "camera.aperture",
                        actionTitle: "导入私人机位",
                        actionAccessibilityLabel: "从相册导入私人机位"
                    ) {
                        showingImportSheet = true
                    }
                    .padding(.horizontal, AppTheme.Spacing.medium)
                } else {
                    List {
                        Section {
                            filterBar
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Color.clear)
                        }

                        ForEach(filteredSpots) { spot in
                            PhotoSpotRow(
                                spot: spot,
                                onToggleStatus: {
                                    spot.status = (spot.status == .wantToGo) ? .shot : .wantToGo
                                    spot.updatedAt = .now
                                    try? modelContext.save()
                                },
                                onNavigate: {
                                    openInAppleMaps(spot)
                                }
                            )
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        }
                        .onDelete(perform: deleteSpots)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(AppTheme.Colors.screenBackground)
                }
            }
            .navigationTitle("机位库")
            .background(AppTheme.Colors.screenBackground)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showingFramingCoach = true
                    } label: {
                        Label("取景助手", systemImage: "viewfinder")
                    }
                    .accessibilityLabel("打开取景小助手")

                    Button {
                        showingImportSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("导入私人机位")
                }
            }
            .sheet(isPresented: $showingImportSheet) {
                PhotoSpotImportView(defaultCoordinate: nil)
            }
            .sheet(isPresented: $showingFramingCoach) {
                FramingCoachView(initialMode: selectedMode ?? .landscape)
            }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(title: "全部", isSelected: selectedMode == nil && selectedStatus == nil) {
                    selectedMode = nil
                    selectedStatus = nil
                }
                FilterChip(title: "风光", isSelected: selectedMode == .landscape) {
                    selectedMode = (selectedMode == .landscape) ? nil : .landscape
                }
                FilterChip(title: "人像", isSelected: selectedMode == .portrait) {
                    selectedMode = (selectedMode == .portrait) ? nil : .portrait
                }
                FilterChip(title: "想去", isSelected: selectedStatus == .wantToGo) {
                    selectedStatus = (selectedStatus == .wantToGo) ? nil : .wantToGo
                }
                FilterChip(title: "已拍", isSelected: selectedStatus == .shot) {
                    selectedStatus = (selectedStatus == .shot) ? nil : .shot
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private func deleteSpots(at offsets: IndexSet) {
        let targets = offsets.map { filteredSpots[$0] }
        for spot in targets {
            if let fileName = spot.imageFileName {
                try? ImageStorageService.deleteImage(fileName: fileName)
            }
            modelContext.delete(spot)
        }
        try? modelContext.save()
    }

    private func openInAppleMaps(_ spot: PhotoSpot) {
        MapNavigationService.navigate(name: spot.name, coordinate: spot.coordinate, mode: .walking)
    }
}

private struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .foregroundStyle(isSelected ? .white : .primary)
                .background(
                    isSelected ? BrandColor.primaryBlue : AppTheme.Colors.cardBackground,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }
}

private struct PhotoSpotRow: View {
    let spot: PhotoSpot
    let onToggleStatus: () -> Void
    let onNavigate: () -> Void

    var body: some View {
        CardContainer(padding: AppTheme.Layout.compactCardPadding) {
            HStack(spacing: 12) {
                thumbnail
                    .frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(spot.name)
                            .font(.headline)
                            .lineLimit(1)
                        Spacer()
                        Button(action: onToggleStatus) {
                            Label(spot.status.displayName, systemImage: spot.status.systemImage)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(spot.status == .shot ? BrandColor.landscapeTeal : BrandColor.goldenAmber)
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 8) {
                        Label(spot.mode.displayName, systemImage: spot.mode.systemImage)
                            .font(.caption)
                            .foregroundStyle(spot.mode == .portrait ? BrandColor.portraitCoral : BrandColor.landscapeTeal)

                        if let meta = spot.cameraMetaSummary {
                            Text(meta)
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }

                    if !spot.bestLightHint.isEmpty {
                        Text(spot.bestLightHint)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    HStack(spacing: 8) {
                        Text(spot.coordinateText)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.tertiary)
                        Spacer()
                        Button(action: onNavigate) {
                            Label("导航", systemImage: "arrow.triangle.turn.up.right.diamond")
                                .font(.caption2.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let fileName = spot.imageFileName, let image = ImageStorageService.loadImage(fileName: fileName) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else if let urlStr = spot.thumbnailURL, let url = URL(string: urlStr) {
            AsyncImage(url: url) { phase in
                if case .success(let image) = phase {
                    image.resizable().scaledToFill()
                } else {
                    placeholder
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        Color.secondary.opacity(0.15)
            .overlay(Image(systemName: spot.mode.systemImage).foregroundStyle(.secondary))
    }
}
