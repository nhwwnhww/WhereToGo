import SwiftUI

struct AppLaunchView: View {
    @State private var isShowingSplash = true

    var body: some View {
        ZStack {
            if isShowingSplash {
                SplashView()
                    .transition(.opacity)
            } else {
                AppRootView()
                    .transition(.opacity)
            }
        }
        .background(BrandColor.launchBackground.ignoresSafeArea())
        .task {
            do {
                try await Task.sleep(nanoseconds: 900_000_000)
            } catch {
                return
            }

            withAnimation(.easeInOut(duration: 0.28)) {
                isShowingSplash = false
            }
        }
    }
}

struct SplashView: View {
    var body: some View {
        GeometryReader { proxy in
            let logoWidth = min(max(proxy.size.width * 0.38, 124), 230)
            let titleSize = min(max(proxy.size.width * 0.11, 38), 46)
            let taglineSize = min(max(proxy.size.width * 0.043, 15), 18)

            ZStack {
                SplashBackground()

                VStack(spacing: 0) {
                    Image("SplashLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: logoWidth)
                        .shadow(color: BrandColor.primaryBlue.opacity(0.08), radius: 14, x: 0, y: 8)

                    Text("玩啥儿")
                        .font(.system(size: titleSize, weight: .bold, design: .rounded))
                        .foregroundStyle(BrandColor.primaryBlue)
                        .padding(.top, 28)

                    Text("玩啥儿 找阿wei")
                        .font(.system(size: taglineSize, weight: .medium, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(BrandColor.primaryBlue.opacity(0.76))
                        .padding(.top, 18)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .offset(y: -proxy.size.height * 0.055)
            }
        }
    }
}

private struct SplashBackground: View {
    var body: some View {
        ZStack {
            BrandColor.launchBackground

            LinearGradient(
                colors: [
                    BrandColor.launchTint.opacity(0.62),
                    BrandColor.launchBackground
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [
                    BrandColor.launchTint.opacity(0.72),
                    BrandColor.launchTint.opacity(0)
                ],
                center: .center,
                startRadius: 20,
                endRadius: 320
            )
        }
        .ignoresSafeArea()
    }
}

#Preview {
    SplashView()
}
