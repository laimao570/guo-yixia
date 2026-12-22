import SwiftUI

final class HGAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: session.role)
        c.delegateClass = HGSceneDelegate.self
        return c
    }
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        // 触控板锁定中：方向冻结，握持姿态怎么变都不转
        if let frozen = HGOrientation.frozenMask { return frozen }
        // 播放页「更多 → 横屏」手动锁定（Duo 平时跟重力感应转，不锁的话手一动又转回去）
        if let manual = HGOrientation.manualMask { return manual }
        // 普通 iPhone：播放页在屏上时跟重力感应横竖转，其他页面竖屏；iPad 不限制。
        if UIDevice.current.userInterfaceIdiom == .pad { return .all }
        // Duo 展开 / 半折时是大屏，横竖都跟系统转（DouDuo 一样）；普通 iPhone 竖屏为主
        if DYDuoMetrics.isDuoHardware || HGOrientation.allowLandscape || HGOrientation.followsSensor { return [.portrait, .landscapeLeft, .landscapeRight] }
        return .portrait
    }
}

@main
struct HongGuoApp: App {
    @UIApplicationDelegateAdaptor(HGAppDelegate.self) private var appDelegate
    @AppStorage(HGAppearance.key) private var appearance = HGAppearance.system.rawValue
    init() {
        #if DEBUG
        if let a = ProcessInfo.processInfo.environment["HG_APPEARANCE"] { UserDefaults.standard.set(a, forKey: HGAppearance.key) }
        #endif
        _ = HGCore.shared // 提前加载 JS 核心，首屏请求不再等启动
        HGCore.startHotUpdate() // 取源核心热更新：自己仓库 core/ 有验签通过的新 hgcore.js 就换上，不用发新版
        // DouDuo 同款：启动后台清掉系统留下的半截下载（滑走时被取消的 CFNetworkDownload_*.tmp）
        DYStorageFiles.cleanLeftoversAtLaunch()
        // 离线下载功能已下线：清掉老版本留下的离线视频和下载记录
        DYStorageFiles.removeRetiredOfflineDownloads()
        // 封面 / 头像的图片缓存上限：内存 32MB、磁盘 200MB（系统默认磁盘只有 ~20MB，翻多了会反复重下）
        URLCache.shared = URLCache(memoryCapacity: 32 << 20, diskCapacity: 200 << 20)
        // 封面 / 头像自己的磁盘缓存（HGImageCache）：超上限按最久没用的先删
        HGImageCache.shared.trimIfNeeded()
        // 播放缓存按设置的上限收一次
        Task { await HGMediaCache.shared.enforceLimit() }
    }

    var body: some Scene {
        WindowGroup {
            HGRootView()
                .tint(HGTheme.accent)
                .onAppear { HGAppearance.applyToWindows(appearance) }
                .onChange(of: appearance) { _, v in HGAppearance.applyToWindows(v) }
        }
    }
}

/// 横屏右侧标签竖栏：液态玻璃胶囊，宽度、中线跟右上角信号栏（时间 + Wi-Fi 圈）对齐；
/// 图标下面带文字，选中项用主题色。
struct HGSideTabRail: View {
    @Binding var selection: HGRootTab
    /// 右上「粘贴链接」是系统导航栏玻璃圆键，代码里没写尺寸（系统默认）；
    /// Duo 真机截图实测直径 144px ÷ 3 = 48pt，中线离屏幕右缘 48.2pt → 胶囊同宽同中线
    static let centerFromEdge: CGFloat = 48.2
    static let width: CGFloat = 48
    /// 内容右侧要让出的宽度（栏 + 8pt 间隙），扣掉系统已有的右侧安全区
    static func reserve(trailingSafeArea: CGFloat) -> CGFloat {
        max(0, centerFromEdge + width / 2 + 8 - trailingSafeArea)
    }

    var body: some View {
        VStack(spacing: 4) {
            ForEach(HGRootTab.allCases, id: \.self) { t in
                let on = t == selection
                let locked = false
                Button { if !locked { selection = t } } label: {
                    VStack(spacing: 3) {
                        Image(systemName: on ? t.icon + ".fill" : t.icon)
                            .font(.system(size: 21, weight: .medium))
                            .frame(height: 24)
                        Text(t.rawValue).font(.system(size: 11, weight: on ? .semibold : .medium))
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(on ? HGTheme.accent : Color.white.opacity(locked ? 0.3 : 0.85))
                    .frame(width: Self.width, height: 54)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(locked)
                .accessibilityIdentifier("hg.tab.\(t.rawValue)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.vertical, 6)
        .frame(width: Self.width)
        .ddMediaGlassCapsule()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hg.tab.rail")
    }
}

/// 根级小路由：右侧胶囊里的「链接」键 → 发现页弹粘贴链接面板
@MainActor @Observable final class HGRootRouter {
    static let shared = HGRootRouter()
    /// 播放页挂在根上，不挂在各个 tab 页上：外屏竖转横时系统把标签栏变竖栏、重建 tab 页，
    /// 挂在 tab 页上的播放页会被跟着拆掉重建（真机日志：一次转屏重建 4 遍 = 黑一下闪一下）
    var player: HGPlayerRequest?
    /// 推荐页横屏返回键 → 切到首页
    var tabRequest: HGRootTab?
    func go(_ t: HGRootTab) { tabRequest = t }

    /// 扫一扫（「我的」右上 / 长按 App 图标）：全屏扫码，扫完按内容分流
    var scanning = false
    /// 扫到红果分享链接：打开这部剧
    var detail: HGSeries?
    var scanNote: String?
    /// 冷启动从长按图标快捷菜单进来：开屏动画自动跳过
    var shortcutLaunched = false
    func scan() { scanning = true }
    /// 扫到的内容：红果分享链接 → 打开剧；其它提示（电视联动暂时取消，遥控/登录码不再分流）
    func handle(_ text: String) async {
        if text.contains("http") || text.contains("hongguo") || text.contains("红果") {
            if let id = try? await HGAPI.resolveShare(text), let d = try? await HGAPI.detail(id) {
                detail = HGSeries(series_id: d.series_id, series_title: d.series_title, cover: d.cover, episode_count: d.episodes.count, description: d.description)
                return
            }
        }
        scanNote = "认不出这个二维码。能扫：红果分享链接"
    }
}

/// 长按 App 图标的快捷菜单：扫一扫（Info.plist UIApplicationShortcutItems；电视联动暂时取消，无遥控项）
enum HGShortcut {
    static let scan = "com.guoyixia.app.scan"
    @MainActor static func perform(_ type: String) {
        HGRootRouter.shared.shortcutLaunched = true
        if type == scan { HGRootRouter.shared.scan() }
    }
}

final class HGSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        // 冷启动从快捷菜单进来：等首页挂好再弹
        if let item = options.shortcutItem {
            MainActor.assumeIsolated { HGRootRouter.shared.shortcutLaunched = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { MainActor.assumeIsolated { HGShortcut.perform(item.type) } }
        }
    }
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        MainActor.assumeIsolated { HGShortcut.perform(shortcutItem.type) }
        completionHandler(true)
    }
}

extension EnvironmentValues {
    /// 横屏右侧胶囊在：导航栏上的链接圆键收起（已并进胶囊）
    @Entry var hgSideRail = false
    /// 推荐页右侧栏进出动画：0 = 缩在首页标签栏胶囊的位置，1 = 在自己位置（完整播放页恒为 1）
    @Entry var hgRailMorph: CGFloat = 1
    /// 刚进推荐的时刻：这之后 1.5 秒内才出现的右侧栏（会话晚建好）自己播一遍长出来的动画
    @Entry var hgRailEnterAt: Date? = nil
    /// 推荐是不是当前选中的 tab（TabView 会把没选中的页也挂着，不能靠 onAppear 判断）
    @Entry var hgFeedFront = false
}

enum HGRootTab: String, CaseIterable, Hashable {
    // 底部居中胶囊：首页 / 推荐 / 搜索 / 我的 / 布局（布局不是页面，见 HGBottomCapsule）
    case discover = "首页", feed = "推荐", search = "搜索", mine = "我的"
    var icon: String {
        switch self {
        case .feed: "play.rectangle"
        case .discover: "house"
        case .search: "magnifyingglass"
        case .mine: "person"
        }
    }
}

/// 底部悬浮胶囊（1.0.4）：收起只剩蓝底「布局」键（带当前页小红点，默认右下）；
/// 点开首页 / 推荐 / 搜索 / 我的向内侧依次弹性弹出（靠右向左、靠左向右防出屏），每键独立玻璃轮廓、当前页高亮，
/// 选功能切换并收起，点空白收起；展开后再点布局键，上方弹 Netflix / Bilibili / YouTube 三布局菜单，
/// 选后切首页并收起。移动超过 6pt 立即拖动跟手（不用等长按），松手吸附左右边缘回弹，位置记住。推荐页整条隐藏（挂载处控制）。
struct HGBottomCapsule: View {
    @Binding var selection: HGRootTab
    @AppStorage(HGHomeLayout.key) private var layoutRaw = HGHomeLayout.netflix.rawValue
    /// 吸附侧与纵向位置（中心 Y 占容器高比例；-1 = 默认贴底），拖动松手后写入，下次打开还在原处
    @AppStorage("hg.capsule.side.v1") private var sideRaw = "right"
    @AppStorage("hg.capsule.y.v1") private var savedY = -1.0
    @State private var expanded = false
    @State private var showLayoutMenu = false
    @State private var containerSize: CGSize = .zero
    @State private var safeTop: CGFloat = 0
    @State private var safeBottom: CGFloat = 0
    /// 拖动：按下时刻 / 是否已越过移动阈值进入拖动 / 起拖时手指已走的位移（扣除后 1:1 跟手不跳变）/ 当前拖动偏移
    @State private var pressStart: Date?
    @State private var dragArmed = false
    @State private var dragGrab: CGSize = .zero
    @State private var dragOffset: CGSize = .zero

    private var layout: HGHomeLayout { HGHomeLayout(rawValue: layoutRaw) ?? .netflix }
    private var isLeft: Bool { sideRaw == "left" }
    private let keyW: CGFloat = 56
    private let keyH: CGFloat = 52
    private let gap: CGFloat = 6
    private let edge: CGFloat = 16
    private static let blue = Color(red: 26.0 / 255, green: 110.0 / 255, blue: 224.0 / 255) // #1A6EE0

    /// 布局键静止时的中心（吸附侧边缘 + 记住的纵向位置）
    private var baseCenter: CGPoint {
        let w = max(containerSize.width, keyW + edge * 2)
        let h = max(containerSize.height, keyH)
        let x = isLeft ? edge + keyW / 2 : w - edge - keyW / 2
        let topY = safeTop + 12 + keyH / 2
        let bottomY = h - safeBottom - 12 - keyH / 2
        let y = savedY < 0 ? bottomY : min(max(CGFloat(savedY) * h, topY), bottomY)
        return CGPoint(x: x, y: y)
    }
    private var center: CGPoint {
        CGPoint(x: baseCenter.x + dragOffset.width, y: baseCenter.y + dragOffset.height)
    }
    /// 键太靠上时三布局菜单改到下方弹，防出屏
    private var menuBelow: Bool { center.y < safeTop + 210 }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // 展开时点空白收起；收起时不吃点击，容器不挡页面
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { collapse() }
                    .allowsHitTesting(expanded || showLayoutMenu)
                ZStack {
                    tabKeys
                    layoutMenu
                    layoutKey
                }
                .position(center)
                // 拖动中关掉一切隐式动画，位置 1:1 跟手指，不被展开/收起弹簧拖滞后；松手吸附动画不受影响（pressStart 已清）
                .transaction { t in if dragArmed, pressStart != nil { t.disablesAnimations = true } }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .opacity(containerSize == .zero ? 0 : 1) // 容器尺寸测得前不显示，防首帧闪到左上角
            .onChange(of: geo.size, initial: true) { _, s in containerSize = s }
            .onChange(of: geo.safeAreaInsets.top, initial: true) { _, v in safeTop = v }
            .onChange(of: geo.safeAreaInsets.bottom, initial: true) { _, v in safeBottom = v }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hg.tab.capsule")
    }

    /// 首页 / 推荐 / 搜索 / 我的：从布局键后面向内侧依次弹出（离布局键越近越先出，间隔约 0.03 秒，弹簧过冲）
    @ViewBuilder private var tabKeys: some View {
        ForEach(Array(HGRootTab.allCases.enumerated()), id: \.element) { index, t in
            // 离布局键的格数：靠右时「我的」最近、「首页」最远；靠左时反过来，阅读顺序不变
            let dist = isLeft ? index + 1 : HGRootTab.allCases.count - index
            let dx = CGFloat(isLeft ? 1 : -1) * CGFloat(dist) * (keyW + gap)
            Button {
                selection = t
                collapse()
            } label: {
                keyLabel(icon: selection == t ? t.icon + ".fill" : t.icon, title: t.rawValue, on: selection == t)
            }
            .buttonStyle(.plain)
            .offset(x: expanded ? dx : 0)
            .scaleEffect(expanded ? 1 : 0.5)
            .opacity(expanded ? 1 : 0)
            .allowsHitTesting(expanded)
            .accessibilityHidden(!expanded)
            .accessibilityIdentifier("hg.tab.\(t.rawValue)")
            .accessibilityAddTraits(selection == t ? .isSelected : [])
            .animation(.spring(response: 0.42, dampingFraction: 0.62)
                .delay(expanded ? Double(dist - 1) * 0.03 : Double(HGRootTab.allCases.count - dist) * 0.02),
                       value: expanded)
            .zIndex(Double(HGRootTab.allCases.count - dist))
        }
    }

    /// 三布局菜单：展开后再点布局键弹出，选后切首页并收起；与设置「首页布局」同步同一状态
    private var layoutMenu: some View {
        VStack(spacing: gap) {
            ForEach(Array(HGHomeLayout.allCases.enumerated()), id: \.element) { index, l in
                // 离布局键的格数：菜单在上方时最下面一项最近，在下方时最上面一项最近
                let dist = menuBelow ? index + 1 : HGHomeLayout.allCases.count - index
                Button {
                    withAnimation(.snappy) { layoutRaw = l.rawValue }
                    selection = .discover
                    collapse()
                } label: {
                    menuLabel(l)
                }
                .buttonStyle(.plain)
                .scaleEffect(showLayoutMenu ? 1 : 0.6, anchor: menuBelow ? .top : .bottom)
                .opacity(showLayoutMenu ? 1 : 0)
                .allowsHitTesting(showLayoutMenu)
                .accessibilityHidden(!showLayoutMenu)
                .accessibilityIdentifier("hg.layout.\(l.rawValue)")
                .accessibilityAddTraits(layout == l ? .isSelected : [])
                .animation(.spring(response: 0.4, dampingFraction: 0.65)
                    .delay(showLayoutMenu ? Double(dist - 1) * 0.03 : Double(HGHomeLayout.allCases.count - dist) * 0.02),
                           value: showLayoutMenu)
            }
        }
        // 与布局键同侧对齐（右靠右、左靠左）防出屏；收起时缩回布局键后面
        .offset(x: CGFloat(isLeft ? 1 : -1) * 46,
                y: CGFloat(menuBelow ? 1 : -1) * (showLayoutMenu ? keyH / 2 + gap + 72 : 36))
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: showLayoutMenu)
        .allowsHitTesting(showLayoutMenu)
        .zIndex(9)
    }

    private func menuLabel(_ l: HGHomeLayout) -> some View {
        HStack(spacing: 8) {
            Image(systemName: l.icon)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 22)
            // 布局名永不折行：单行 + 固定自然宽度 + 最高布局优先级，勾选只占固定宽不挤压文字
            Text(l.title).font(.system(size: 15, weight: layout == l ? .semibold : .medium))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
            Spacer(minLength: 8)
            if layout == l {
                Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold))
                    .frame(width: 16)
            }
        }
        .foregroundStyle(layout == l ? HGTheme.accent : HGTheme.textPrimary)
        .padding(.horizontal, 14)
        .frame(width: 172, height: 44)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .hgGlassPill(22, tint: layout == l ? HGTheme.accent.opacity(0.16) : nil)
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(HGTheme.textPrimary.opacity(layout == l ? 0.28 : 0.16), lineWidth: 1))
    }

    /// 收起时唯一可见的蓝底布局键；右上角小红点标当前页（展开后当前页已有高亮，红点收起）
    private var layoutKey: some View {
        VStack(spacing: 3) {
            Image(systemName: layout.icon)
                .font(.system(size: 20, weight: .medium))
                .frame(height: 23)
            Text("布局").font(.system(size: 11, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(.white)
        .frame(width: keyW, height: keyH)
        .background(Self.blue, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
            .strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
        .overlay(alignment: .topTrailing) {
            if !expanded {
                Circle().fill(Color.red)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
                    .offset(x: 2, y: -2)
            }
        }
        .shadow(color: Self.blue.opacity(0.35), radius: 10, y: 4)
        .scaleEffect(dragArmed ? 1.1 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: dragArmed)
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .gesture(layoutGesture)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("布局，当前 \(layout.title)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { handleLayoutTap() }
        .accessibilityIdentifier("hg.tab.layout")
        .zIndex(10)
    }

    /// 点按与拖动区分：移动超过 6pt 立即进入拖动（不等长按，起拖扣除阈值位移不跳变，之后 1:1 跟手）；
    /// 静止短按松手算点按展开/弹菜单；静止长按松手不触发（防误触）
    private var layoutGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { v in
                if pressStart == nil { pressStart = Date() }
                if !dragArmed, hypot(v.translation.width, v.translation.height) > 6 {
                    dragArmed = true
                    dragGrab = v.translation
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    if expanded || showLayoutMenu { collapse() }
                }
                if dragArmed {
                    dragOffset = clampedOffset(CGSize(width: v.translation.width - dragGrab.width,
                                                      height: v.translation.height - dragGrab.height))
                }
            }
            .onEnded { v in
                let held = pressStart.map { Date().timeIntervalSince($0) } ?? 0
                pressStart = nil
                if dragArmed {
                    snap(predicted: CGSize(width: v.predictedEndTranslation.width - dragGrab.width,
                                           height: v.predictedEndTranslation.height - dragGrab.height))
                } else if held < 0.35 {
                    handleLayoutTap()
                }
                dragArmed = false
                dragGrab = .zero
            }
    }

    /// 拖动时把键中心夹在屏幕内（四边留边距，不出屏）
    private func clampedOffset(_ t: CGSize) -> CGSize {
        let b = baseCenter
        let minX = edge + keyW / 2
        let maxX = max(minX, containerSize.width - edge - keyW / 2)
        let minY = safeTop + 12 + keyH / 2
        let maxY = max(minY, containerSize.height - safeBottom - 12 - keyH / 2)
        return CGSize(width: min(max(b.x + t.width, minX), maxX) - b.x,
                      height: min(max(b.y + t.height, minY), maxY) - b.y)
    }

    /// 松手吸附左右边缘并回弹（按预测落点选边，甩动方向算数），纵向位置一并记住
    private func snap(predicted: CGSize) {
        let b = baseCenter
        let c = CGPoint(x: b.x + predicted.width, y: center.y)
        let w = max(containerSize.width, 1)
        let h = max(containerSize.height, 1)
        let topY = safeTop + 12 + keyH / 2
        let bottomY = h - safeBottom - 12 - keyH / 2
        withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) {
            sideRaw = c.x < w / 2 ? "left" : "right"
            savedY = Double(min(max(c.y, topY), bottomY) / h)
            dragOffset = .zero
        }
    }

    private func handleLayoutTap() {
        if !expanded {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) { expanded = true }
        } else if !showLayoutMenu {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.65)) { showLayoutMenu = true }
        } else {
            collapse()
        }
    }

    private func collapse() {
        withAnimation(.spring(response: 0.38, dampingFraction: 0.75)) {
            expanded = false
            showLayoutMenu = false
        }
    }

    private func keyLabel(icon: String, title: String, on: Bool) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .frame(height: 23)
            Text(title).font(.system(size: 11, weight: on ? .semibold : .medium)).lineLimit(1)
        }
        .foregroundStyle(on ? HGTheme.accent : HGTheme.textPrimary)
        .frame(width: keyW, height: keyH)
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .hgGlassPill(26, tint: on ? HGTheme.accent.opacity(0.16) : nil)
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
            .strokeBorder(HGTheme.textPrimary.opacity(on ? 0.28 : 0.16), lineWidth: 1))
    }
}

struct HGRootView: View {
    @State private var demo: HGPlayerRequest?
    /// 冷启动在首页（推荐要等 10 部备好才能进；初值是 .feed 的话推荐页会先挂出来偷偷开播、自己往下滑）
    @State private var tab: HGRootTab = .discover
    @State private var router = HGRootRouter.shared
    @State private var feed = HGFeedModel.shared
    @State private var storageDemo = false
    /// 启动检查到的新版本（DouDuo 同款：关掉 / 去更新后这个版本不再自动弹）
    @State private var launchUpdate: HGUpdate?
    /// 开屏动画（纯 overlay，不挡加载；设置可关，快捷菜单冷启动跳过）
    @AppStorage(HGSplash.key) private var splashOn = true
    @State private var showSplash = true
    var body: some View {
        GeometryReader { _ in
            // 主菜单是底部居中自绘胶囊（HGBottomCapsule），系统标签栏整条隐藏；推荐页胶囊也隐藏，靠返回键回首页
            TabView(selection: $tab) {
                ForEach(HGRootTab.allCases, id: \.self) { t in
                    Tab(t.rawValue, systemImage: t.icon, value: t) {
                        stack { page(t) }
                            .tint(HGTheme.accent)
                            .environment(\.hgSideRail, false)
                            .environment(\.hgFeedFront, tab == .feed)
                            .toolbarVisibility(.hidden, for: .tabBar)
                            // 底部胶囊让出位置：内容不被胶囊遮住（推荐页无胶囊，不让）
                            .safeAreaPadding(.bottom, t == .feed ? 0 : 76)
                    }
                }
            }
            .tint(HGTheme.textPrimary)
            .background(HGTabBarProbe().allowsHitTesting(false))
            .toolbarVisibility(.hidden, for: .tabBar)
            // 悬浮胶囊全屏挂载、自己定位（默认右下、可拖动吸附）；推荐页不挂，整条隐藏靠返回键回首页
            .overlay {
                if tab != .feed {
                    HGBottomCapsule(selection: $tab)
                }
            }
            // 系统会把上次选中的标签恢复回来（DouDuo 也踩过）：冷启动固定回首页
            .task {
                #if DEBUG
                // 测试：模拟长按图标快捷菜单
                if let sc = ProcessInfo.processInfo.environment["HG_SHORTCUT"] {
                    try? await Task.sleep(for: .seconds(1)); HGShortcut.perform(sc)
                }
                // 测试：模拟扫到一段内容
                if let t = ProcessInfo.processInfo.environment["HG_FAKE_SCAN"] {
                    try? await Task.sleep(for: .seconds(1)); await router.handle(t)
                }
                if let t = ProcessInfo.processInfo.environment["HG_START_TAB"], let start = HGRootTab.allCases.first(where: { "\($0)" == t }) {
                    // 测试直接进推荐：等 10 部备好、推荐键亮了再切
                    tab = start; return
                }
                #endif
                tab = .discover
            }
            .task {
                // 停在首页时后台先备几部推荐（等首屏封面先出来，2 秒后再开始）
                try? await Task.sleep(for: .seconds(2))
                HGFeedModel.shared.start()
            }
            .task { _ = try? await HGAPI.accountStatus() }
            .task {
                // 登录保活：一天碰一次官网账号接口，续期的 cookie 写回钥匙串（会话过期才登出）
                try? await Task.sleep(for: .seconds(5))
                let last = UserDefaults.standard.double(forKey: "hg.account.beat")
                if Date().timeIntervalSince1970 - last > 20 * 3600 {
                    await HGAPI.keepAlive()
                    UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "hg.account.beat")
                    _ = try? await HGAPI.accountStatus()   // 会话过期被登出：库切回游客
                }
            }
            .task {
                // 等首屏稳定再查，不跟推荐流抢网络
                try? await Task.sleep(for: .seconds(3))
                launchUpdate = await HGUpdateChecker.checkAtLaunch()
            }
            .sheet(item: $launchUpdate, onDismiss: nil) { u in
                HGUpdateSheet(update: u)
                    .onDisappear { HGUpdateChecker.dismiss(u) }
            }
            .fullScreenCover(item: $router.player) { HGPlayerScreen(request: $0) }
            .onChange(of: tab) { _, t in HGTrace.log("ui 切到 \(t.rawValue)") }
            .onChange(of: router.tabRequest) { _, t in
                if let t { tab = t; router.tabRequest = nil }
            }
            // 扫一扫（全局）：扫完分流到剧详情
            .fullScreenCover(isPresented: $router.scanning) {
                ZStack(alignment: .topTrailing) {
                    HGQRScanner { text in
                        router.scanning = false
                        Task { try? await Task.sleep(for: .milliseconds(400)); await router.handle(text) }
                    }
                    .ignoresSafeArea()
                    Button { router.scanning = false } label: {
                        Image(systemName: "xmark").font(.headline).foregroundStyle(.white)
                            .frame(width: 44, height: 44).background(.ultraThinMaterial, in: Circle())
                    }
                    .padding(20)
                    .accessibilityIdentifier("hg.scan.close")
                }
            }
            .sheet(item: $router.detail) { s in
                NavigationStack { HGDetailView(series: s) }.presentationDetents([.large])
            }
            .alert(router.scanNote ?? "", isPresented: Binding(get: { router.scanNote != nil }, set: { if !$0 { router.scanNote = nil } })) { Button("好") {} }
            .overlay {
                if splashOn && showSplash && !router.shortcutLaunched {
                    HGSplashView { showSplash = false }
                        .zIndex(10)
                }
            }
            .task { if !splashOn { showSplash = false } }
        }
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.environment["HG_DEMO_STORAGE"] == "1" {
                Task { try? await Task.sleep(for: .seconds(25)); tab = .mine; storageDemo = true }
            }
            // 测试：往观看记录 / 收藏里塞 N 部热播剧（看「我的」页面排版用）
            if let n = Int(ProcessInfo.processInfo.environment["HG_DEMO_LIBRARY"] ?? "") {
                Task {
                    guard let page = try? await HGAPI.browse(.hot, page: 1) else { return }
                    for s in page.results.prefix(n) {
                        HGLibrary.shared.record(s, episode: 2, position: 30)
                        if !HGLibrary.shared.isFavorite(s.id) { HGLibrary.shared.toggleFavorite(s) }
                    }
                }
            }
            if let m = ProcessInfo.processInfo.environment["HG_DEMO_MINIMAL"] { UserDefaults.standard.set(m == "1", forKey: "hg.minimal") }
            // 真机验收：写回官方账号（收藏 / 点赞 / 进度）各走一遍，加上再撤掉，结果写进 hg-trace.log
            if let sid = ProcessInfo.processInfo.environment["HG_DEMO_SYNC"] {
                Task {
                    guard (try? await HGAPI.accountStatus())?.signedIn == true else { HGTrace.log("synctest 未登录"); return }
                    guard let d = try? await HGAPI.detail(sid), let ep = d.episodes.first else { HGTrace.log("synctest 详情失败"); return }
                    let before = ((try? await HGAPI.cloudFavorites()) ?? []).contains { $0.series_id == sid }
                    HGTrace.log("synctest 收藏前=\(before)")
                    await HGAPI.syncFavorite(sid, add: !before)
                    let mid = ((try? await HGAPI.cloudFavorites()) ?? []).contains { $0.series_id == sid }
                    HGTrace.log("synctest 收藏切换后=\(mid)")
                    await HGAPI.syncFavorite(sid, add: before)
                    await HGAPI.syncLike(sid, vid: ep.vid, like: true)
                    await HGAPI.syncLike(sid, vid: ep.vid, like: false)
                    await HGAPI.syncProgress(sid, vid: ep.vid, index: 0, positionMs: 12_000)
                    let h = ((try? await HGAPI.cloudHistoryAll()) ?? []).first { $0.series_id == sid }
                    HGTrace.log("synctest 历史=\(h.map { "第\($0.vid_index)集 \(Int($0.currentTime))s" } ?? "无")")
                }
            }
        }
        // 真机验收用：devicectl 带 HG_DEMO_SERIES 启动直接进播放页（XCUITest 在真机上起不来时的替代）
        .task {
            guard let sid = ProcessInfo.processInfo.environment["HG_DEMO_SERIES"],
                  let d = try? await HGAPI.detail(sid) else { return }
            let ep = Int(ProcessInfo.processInfo.environment["HG_DEMO_EP"] ?? "1") ?? 1
            let s = HGSeries(series_id: d.series_id, series_title: d.series_title, cover: d.cover,
                             episode_count: d.episodes.count, description: d.description)
            let at = Double(ProcessInfo.processInfo.environment["HG_DEMO_AT"] ?? "0") ?? 0
            demo = HGPlayerRequest(series: s, episodes: d.episodes, index: max(0, ep - 1), startAt: at)
        }
        .fullScreenCover(item: $demo) { HGPlayerScreen(request: $0) }
        .sheet(isPresented: $storageDemo) { NavigationStack { DYStorageScreen() } }
        #endif
    }

    @ViewBuilder private func page(_ t: HGRootTab) -> some View {
        switch t {
        case .feed: HGFeedView()
        case .discover: HGHomeView()
        case .search: HGSearchView(isTab: true)
        case .mine: HGMineView()
        }
    }

    private func stack<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack {
            content()
                .background(HGTheme.background)
                .navigationDestination(for: HGSeries.self) { HGDetailView(series: $0) }
                .navigationDestination(for: HGReviewsRoute.self) { HGReviewsScreen(seriesID: $0.seriesID, title: $0.title) }
        }
    }
}


extension View {
    /// 各页的「播放」交给根上的播放页弹出（见 HGRootRouter.player）
    func hgPresentsPlayer(_ request: Binding<HGPlayerRequest?>) -> some View {
        onChange(of: request.wrappedValue?.id) { _, id in
            guard id != nil, let r = request.wrappedValue else { return }
            HGRootRouter.shared.player = r
            request.wrappedValue = nil
        }
    }
}
