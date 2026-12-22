import SwiftUI

/// 开屏动画（guo一下自有功能，1.0.1）：蓝底、图标居中轻晃一下，
/// 下方「guo一下 / 刷短剧也有很多种方式」居中对齐，约 1.2 秒淡出，
/// 点按任意处跳过。只是视觉层，启动任务在下面照常跑。
/// 设置里可关（hg.splash.enabled，默认开）。回退点：关开关或删本文件
/// 并去掉 HGRootView 的 overlay。
struct HGSplashView: View {
    static let enabledKey = "hg.splash.enabled"
    var onDone: () -> Void
    @State private var shake = false
    @State private var gone = false

    var body: some View {
        ZStack {
            Color(red: 0x1A / 255, green: 0x6E / 255, blue: 0xE0 / 255)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                Image("AppLogo")
                    .resizable().scaledToFit()
                    .frame(width: 104, height: 104)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .rotationEffect(.degrees(shake ? 0 : -4))
                    .scaleEffect(shake ? 1 : 0.92)
                VStack(spacing: 6) {
                    Text("guo一下")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(.white)
                    Text("刷短剧也有很多种方式")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .opacity(gone ? 0 : 1)
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .accessibilityIdentifier("hg.splash")
        .task {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.45)) { shake = true }
            try? await Task.sleep(for: .milliseconds(1200))
            finish()
        }
    }

    private func finish() {
        guard !gone else { return }
        withAnimation(.easeOut(duration: 0.3)) { gone = true }
        Task {
            try? await Task.sleep(for: .milliseconds(320))
            onDone()
        }
    }
}

/// Netflix 顶部每日壁纸横幅（guo一下自有功能，1.0.1）：全宽 16:9，
/// 每日 40 张、6 秒一张循环、无文字无点击；只预载当前 + 下一张，
/// 降采样解码，失败渐变垫底，页面不可见暂停轮播。
/// 回退点：HGHomeView.hero 换回 heroLegacy 即恢复竖版海报。
struct HGWallpaperBanner: View {
    let width: CGFloat
    @State private var items: [HGWallpaper] = []
    @State private var index = 0
    @State private var current: UIImage?
    @State private var visible = false
    @Environment(\.scenePhase) private var scenePhase

    private var height: CGFloat { width * 9 / 16 }
    private var maxPixel: Int { max(720, Int(width * 2)) }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0x1A / 255, green: 0x6E / 255, blue: 0xE0 / 255).opacity(0.55),
                                    HGTheme.background],
                           startPoint: .top, endPoint: .bottom)
            if let current {
                Image(uiImage: current)
                    .resizable().scaledToFill()
                    .frame(width: width, height: height)
                    .clipped()
                    .transition(.opacity)
                    .id(index)
            }
        }
        .frame(width: width, height: height)
        .clipped()
        .accessibilityIdentifier("hg.home.wallpaper")
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .task {
            if items.isEmpty { items = await HGWallpaperPoster.dailyWallpapers() }
            await show(index)
        }
        .task(id: visible && scenePhase == .active) {
            guard visible, scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(6))
                guard !Task.isCancelled, visible, items.count > 1 else { continue }
                index = (index + 1) % items.count
                await show(index)
            }
        }
    }

    private func show(_ i: Int) async {
        guard items.indices.contains(i), let url = URL(string: items[i].imageURL) else { return }
        // 只预载当前 + 下一张
        let next = items.indices.contains(i + 1) ? i + 1 : 0
        if let nextURL = URL(string: items[next].imageURL) {
            HGWallpaperImageLoader.shared.preload([nextURL], maxPixel: maxPixel)
        }
        if let img = await HGWallpaperImageLoader.shared.image(url, maxPixel: maxPixel) {
            withAnimation(.easeInOut(duration: 0.5)) { current = img }
        }
    }
}
