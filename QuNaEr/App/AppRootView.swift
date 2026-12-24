import SwiftData
import SwiftUI

struct AppRootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var networkMonitor = NetworkMonitor.shared

    @State private var syncToastMessage: String?
    @State private var offlineToastMessage: String?
    @State private var wasOnline: Bool = true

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
            } else if let offlineToastMessage {
                HStack(spacing: 8) {
                    Image(systemName: "wifi.slash")
                        .font(.caption.weight(.bold))
                    Text(offlineToastMessage)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(BrandColor.deepGraphite)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(BrandColor.goldenAmber, in: Capsule())
                .shadow(color: .black.opacity(0.24), radius: 10, y: 4)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.2)) {
                        self.offlineToastMessage = nil
                    }
                }
            }
        }
        .task {
            wasOnline = networkMonitor.isOnline
            if !networkMonitor.isOnline {
                await showOfflineBanner("当前离线 · 已切换本地缓存与 GPS 定位")
            } else {
                await runAutoCloudSync()
            }
        }
        .onChange(of: networkMonitor.isOnline) { _, isNowOnline in
            if !isNowOnline && wasOnline {
                Task { await showOfflineBanner("已进入离线模式 · 本地行程与 GPS 保持可用") }
            } else if isNowOnline && !wasOnline {
                Task { await runAutoCloudSync() }
            }
            wasOnline = isNowOnline
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active, networkMonitor.isOnline else { return }
            Task { await runAutoCloudSync() }
        }
    }

    @MainActor
    private func showOfflineBanner(_ message: String) async {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            offlineToastMessage = message
        }
        try? await Task.sleep(nanoseconds: 3_500_000_000)
        withAnimation(.easeOut(duration: 0.25)) {
            if offlineToastMessage == message {
                offlineToastMessage = nil
            }
        }
    }

    @MainActor
    private func runAutoCloudSync() async {
        guard networkMonitor.isOnline else { return }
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
