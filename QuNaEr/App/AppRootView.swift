import SwiftUI

struct AppRootView: View {
    var body: some View {
        TabView {
            TripsListView()
            .tabItem {
                Label("Trips", systemImage: "map")
            }

            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label("Settings", systemImage: "gearshape")
            }
        }
    }
}

#Preview {
    AppRootView()
        .modelContainer(PreviewModelContainer.shared)
}
