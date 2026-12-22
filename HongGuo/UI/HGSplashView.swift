import SwiftUI

/// 开屏动画开关（设置「外观 → 开屏动画」，默认开）
enum HGSplash {
    static let key = "hg.splash.on"
}

/// 开屏动画：蓝底、图标居中轻晃一次、「guo一下 / 刷短剧也有很多种方式」居中，约 1 秒淡出。
/// 纯 overlay 盖在已启动的首页上，不挡数据加载；点按任意处立即跳过。
/// 单独回退：删本文件 + HGRootView 里 overlay 一段即可，其余功能不受影响。
struct HGSplashView: View {
    let dismiss: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle: Double = 0
    @State private var scale: CGFloat = 0.92
    @State private var opacity: Double = 1
    @State private var gone = false

    var body: some View {
        ZStack {
            Color(red: 0x1A / 255, green: 0x6E / 255, blue: 0xE0 / 255)
            VStack(spacing: 18) {
                Image("AppLogo")
                    .resizable().scaledToFit()
                    .frame(width: 96, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .rotationEffect(.degrees(angle))
                    .scaleEffect(scale)
                VStack(spacing: 6) {
                    Text("guo一下")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(.white)
                    Text("刷短剧也有很多种方式")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
        }
        .ignoresSafeArea()
        .opacity(opacity)
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .accessibilityIdentifier("hg.splash")
        .task {
            if !reduceMotion {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.45)) {
                    angle = 6
                    scale = 1
                }
                try? await Task.sleep(for: .milliseconds(280))
                withAnimation(.spring(response: 0.4, dampingFraction: 0.5)) { angle = 0 }
                try? await Task.sleep(for: .milliseconds(520))
            } else {
                scale = 1
                try? await Task.sleep(for: .milliseconds(700))
            }
            finish()
        }
    }

    private func finish() {
        guard !gone else { return }
        gone = true
        withAnimation(.easeOut(duration: 0.25)) { opacity = 0 }
        Task {
            try? await Task.sleep(for: .milliseconds(260))
            dismiss()
        }
    }
}
