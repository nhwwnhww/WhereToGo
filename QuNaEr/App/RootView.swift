import SwiftUI

struct RootView: View {
    var body: some View {
        AppRootView()
    }
}

#Preview {
    RootView()
        .modelContainer(PreviewModelContainer.shared)
}
