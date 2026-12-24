import SwiftUI

struct AppLaunchView: View {
    @State private var isDismissingSplash = false
    @State private var isSplashRemoved = false
    @State private var ambientGlowOpacity: Double = 0
    @State private var logoScale: CGFloat = 1.0

    var body: some View {
        ZStack {
            // 始终在底层预热 AppRootView（MapKit、SwiftData、CoreLocation），彻底消除切换瞬间的冷启动掉帧
            AppRootView()
                .scaleEffect(isDismissingSplash ? 1.0 : 0.985)
                .opacity(isDismissingSplash ? 1.0 : 0.92)
                .allowsHitTesting(isSplashRemoved)

            if !isSplashRemoved {
                SplashView(
                    ambientGlowOpacity: ambientGlowOpacity,
                    logoScale: logoScale
                )
                .scaleEffect(isDismissingSplash ? 1.06 : 1.0)
                .opacity(isDismissingSplash ? 0.0 : 1.0)
                .allowsHitTesting(false)
                .zIndex(1)
            }
        }
        .task {
            withAnimation(.easeOut(duration: 0.36)) {
                ambientGlowOpacity = 1.0
                logoScale = 1.035
            }

            do {
                try await Task.sleep(nanoseconds: 520_000_000)
            } catch {
                return
            }

            withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.38)) {
                isDismissingSplash = true
            }

            do {
                try await Task.sleep(nanoseconds: 400_000_000)
            } catch {
                return
            }

            isSplashRemoved = true
        }
    }
}

struct SplashView: View {
    @Environment(\.colorScheme) private var colorScheme
    var ambientGlowOpacity: Double = 1.0
    var logoScale: CGFloat = 1.0

    var body: some View {
        GeometryReader { proxy in
            let logoWidth = proxy.size.width * 0.36
            let isDark = colorScheme == .dark

            ZStack {
                SplashBackground(
                    isDark: isDark,
                    ambientGlowOpacity: ambientGlowOpacity
                )

                VStack(spacing: 18) {
                    Image("SplashLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: logoWidth, height: logoWidth)
                        .scaleEffect(logoScale)
                        .shadow(
                            color: BrandColor.tiffanyBlue.opacity(isDark ? 0.36 : 0.16),
                            radius: 22,
                            x: 0,
                            y: 8
                        )

                    Text("玩啥儿")
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(isDark ? BrandColor.cloudWhite : BrandColor.deepGraphite)

                    Text("玩啥儿 找阿wei")
                        .font(.system(size: 17, weight: .medium))
                        .tracking(2.0)
                        .foregroundStyle(isDark ? BrandColor.mistMint.opacity(0.85) : BrandColor.slateGray)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .offset(y: -42)

                // 底部相机镜头精密刻度线（与微影视觉预览保持一致）
                VStack {
                    Spacer()
                    HStack(alignment: .bottom, spacing: 7) {
                        ForEach(0..<29, id: \.self) { i in
                            let isCenter = i == 14
                            let isMajor = i % 4 == 2
                            Capsule()
                                .fill(
                                    (isDark ? BrandColor.deepSlate : BrandColor.matteAluminum)
                                        .opacity(isCenter ? 0.95 : (isMajor ? 0.65 : 0.35))
                                )
                                .frame(width: isCenter ? 2 : 1.2, height: isCenter ? 20 : (isMajor ? 13 : 8))
                        }
                    }
                    .opacity(ambientGlowOpacity)
                    .padding(.bottom, max(proxy.safeAreaInsets.bottom, 24) + 22)
                }
            }
        }
        .ignoresSafeArea()
    }
}

private struct SplashBackground: View {
    let isDark: Bool
    let ambientGlowOpacity: Double

    var body: some View {
        ZStack {
            BrandColor.launchBackground

            RadialGradient(
                colors: isDark
                    ? [
                        BrandColor.tiffanyBlue.opacity(0.24),
                        BrandColor.tiffanyBlue.opacity(0.06),
                        BrandColor.deepGraphite.opacity(0)
                    ]
                    : [
                        BrandColor.mistMint.opacity(0.92),
                        BrandColor.cloudWhite.opacity(0)
                    ],
                center: UnitPoint(x: 0.5, y: 0.44),
                startRadius: 16,
                endRadius: 280
            )
            .opacity(ambientGlowOpacity)
        }
        .ignoresSafeArea()
    }
}

#Preview {
    SplashView()
}
