import SwiftData
import SwiftUI

struct AppRootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    @State private var syncToastMessage: String?

    var body: some View {
        ZStack(alignment: .top) {
            TabView {
                ExploreView()
                    .tabItem {
                        Label("探索", systemImage: "sparkles.rectangle.stack")
                    }

                TripsListView()
                    .tabItem {
                        Label("旅行", systemImage: "map")
                    }

                PhotoSpotsLibraryView()
                    .tabItem {
                        Label("机位", systemImage: "camera.aperture")
                    }

                NavigationStack {
                    SettingsView()
                }
                .tabItem {
                    Label("设置", systemImage: "gearshape")
                }
            }
            .tint(BrandColor.tiffanyBlue)

            if let syncToastMessage {
                HStack(spacing: 8) {
                    Image(systemName: "icloud.and.arrow.down.fill")
                        .font(.caption.weight(.bold))
                    Text(syncToastMessage)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(BrandColor.tiffanyBlue, in: Capsule())
                .shadow(color: BrandColor.tiffanyBlue.opacity(0.32), radius: 10, y: 4)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.2)) {
                        self.syncToastMessage = nil
                    }
                }
            }
        }
        .task {
            await runAutoCloudSync()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            Task { await runAutoCloudSync() }
        }
    }

    @MainActor
    private func runAutoCloudSync() async {
        guard let outcome = await CloudTripInboxService.syncIfNeeded(in: modelContext) else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            syncToastMessage = outcome.bannerText
        }
        try? await Task.sleep(nanoseconds: 3_500_000_000)
        withAnimation(.easeOut(duration: 0.25)) {
            if syncToastMessage == outcome.bannerText {
                syncToastMessage = nil
            }
        }
    }
}

#Preview {
    AppRootView()
        .modelContainer(PreviewModelContainer.shared)
}
