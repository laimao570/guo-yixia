import SwiftUI

/// 开屏动画开关（设置「外观 → 开屏动画」，默认开）
enum HGSplash {
    static let key = "hg.splash.on"
}

/// 开屏动画：猫系列统一一套（与猫抖 DDLaunchSplash 同风格/时长/节奏）——
/// 蓝底 #1A6EE0 + App 图标原图入场汇聚后只抖一下，
/// 「猫果 / 刷短剧也有很多种方式」随后浮现，整体上移淡出露出已在加载的首页。
/// 纯 overlay 盖在已启动的首页上，不挡数据加载；点按任意处立即跳过。
/// 单独回退：删本文件 + HGRootView 里 overlay 一段即可，其余功能不受影响。
struct HGSplashView: View {
    let dismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var shakeX: CGFloat = 0
    @State private var exiting = false
    @State private var finished = false

    /// 猫系列品牌蓝，与 AppIcon 底色同色，图标方形图边缘无缝融入。
    private let brandBlue = Color(red: 26 / 255, green: 110 / 255, blue: 224 / 255) // #1A6EE0
    /// AppIcon 图形浅蓝错位影同色，用作分隔线两端。
    private let lightBlue = Color(red: 169 / 255, green: 214 / 255, blue: 255 / 255) // #A9D6FF

    var body: some View {
        ZStack {
            brandBlue.ignoresSafeArea()

            // 图标与两行文字共用同一条竖直中轴：整组按全屏（含安全区外）
            // 精确居中，不被刘海/底部横条的安全区差把中心顶偏。
            VStack(alignment: .center, spacing: 30) {
                logo
                VStack(alignment: .center, spacing: 12) {
                    Text("猫果")
                        .font(.system(size: 42, weight: .heavy))
                        .tracking(2)
                        // tracking 会在末字后也留一份间距，补回一半，
                        // 否则字面中心比中轴偏左 1pt。
                        .offset(x: 1)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                    Capsule()
                        .fill(LinearGradient(colors: [lightBlue, .white, lightBlue],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: appeared ? 72 : 8, height: 3)
                    Text("刷短剧也有很多种方式")
                        .font(.system(size: 17, weight: .medium))
                        .tracking(3)
                        .offset(x: 1.5)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.82))
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .ignoresSafeArea()
            .offset(x: shakeX, y: exiting ? -24 : 0)
            .scaleEffect(exiting ? 1.04 : 1)
            .opacity(exiting ? 0 : 1)
        }
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .statusBarHidden(true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("猫果，刷短剧也有很多种方式")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("点按跳过开屏")
        .accessibilityIdentifier("hg.splash")
        .task { await play() }
    }

    /// App 图标原图（AppLogo 底色即 #1A6EE0）：白图形 + 浅蓝/深蓝错位影，
    /// 与开屏底同色无缝；入场由小放大浮现。
    private var logo: some View {
        Image("AppLogo")
            .resizable()
            .scaledToFit()
            .frame(width: 168, height: 168)
            .scaleEffect(appeared ? 1 : 0.82)
            .opacity(appeared ? 1 : 0)
            .accessibilityHidden(true)
    }

    private func play() async {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.78)) {
            appeared = true
        }
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 650 : 540))
        guard !finished else { return }
        if !reduceMotion {
            // 真的就抖一下：一组衰减横移后停稳，不循环。
            for x: CGFloat in [-7, 6, -4, 2, 0] {
                withAnimation(.linear(duration: 0.045)) { shakeX = x }
                try? await Task.sleep(for: .milliseconds(45))
                guard !finished else { return }
            }
        }
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 250 : 620))
        finish()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        withAnimation(.easeIn(duration: 0.32)) { exiting = true }
        Task {
            try? await Task.sleep(for: .milliseconds(340))
            dismiss()
        }
    }
}
