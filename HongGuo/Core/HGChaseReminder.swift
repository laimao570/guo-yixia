import Foundation
import Observation
import UserNotifications

/// 追剧更新本地提醒（guo一下自有功能，1.0.1）：设置开关默认关，
/// 打开才请求通知权限；首次打开先记基线不发通知。之后在打开 App /
/// 回到前台时节流检查（6 小时一次、最多 30 部，只查红果来源），
/// 总集数比基线多了就发本地通知并给「我的追剧」挂 +N 集角标。
/// 这不是后台实时推送：App 不打开就不会查，下次打开集中提醒。
/// 回退点：关开关即停；删本文件并去掉设置行与根视图检查调用即可。
@MainActor @Observable
final class HGChaseReminder {
    static let shared = HGChaseReminder()
    static let enabledKey = "hg.chase.reminder.enabled"
    private static let baselineKey = "hg.chase.reminder.baseline"
    private static let badgeKey = "hg.chase.reminder.badges"
    private static let lastCheckKey = "hg.chase.reminder.lastCheck"
    private static let throttle: TimeInterval = 6 * 3600
    private static let maxCheck = 30

    private(set) var enabled: Bool
    /// series_id -> 未看的新集数（角标）
    private(set) var badges: [String: Int]
    private var checking = false

    private init() {
        enabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        badges = Self.loadDict(Self.badgeKey)
    }

    var totalBadge: Int { badges.values.reduce(0, +) }

    private static func loadDict(_ key: String) -> [String: Int] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let d = try? JSONDecoder().decode([String: Int].self, from: data) else { return [:] }
        return d
    }

    private func saveDict(_ d: [String: Int], _ key: String) {
        if let data = try? JSONEncoder().encode(d) { UserDefaults.standard.set(data, forKey: key) }
    }

    /// 设置开关打开：请求权限（被拒只保留 App 内角标），建基线不刷屏。
    func setEnabled(_ on: Bool) async {
        enabled = on
        UserDefaults.standard.set(on, forKey: Self.enabledKey)
        guard on else { return }
        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .badge, .sound])
        await check(force: true, baselineOnly: UserDefaults.standard.data(forKey: Self.baselineKey) == nil)
    }

    /// 打开 App / 回前台时调：开关关或未到节流间隔直接返回。
    func checkIfNeeded() async {
        guard enabled else { return }
        let last = UserDefaults.standard.double(forKey: Self.lastCheckKey)
        guard Date().timeIntervalSince1970 - last >= Self.throttle else { return }
        await check(force: false, baselineOnly: false)
    }

    func clearBadge(_ seriesID: String) {
        guard badges[seriesID] != nil else { return }
        badges[seriesID] = nil
        saveDict(badges, Self.badgeKey)
    }

    func clearAllBadges() {
        guard !badges.isEmpty else { return }
        badges = [:]
        saveDict(badges, Self.badgeKey)
    }

    /// 本机收藏 + 云端追剧合并去重，只留红果来源（西饭 / 河马详情路径不同，第一版不查）。
    private func chaseList() async -> [HGSeries] {
        var seen = Set<String>()
        var list = HGLibrary.shared.favorites.filter { $0.source == .hongguo && seen.insert($0.id).inserted }
        if let cloud = try? await HGAPI.cloudFavorites() {
            for f in cloud.map(\.series) where f.source == .hongguo && seen.insert(f.id).inserted {
                list.append(f)
            }
        }
        return Array(list.prefix(Self.maxCheck))
    }

    private func check(force: Bool, baselineOnly: Bool) async {
        guard enabled, !checking else { return }
        checking = true
        defer { checking = false }
        let list = await chaseList()
        guard !list.isEmpty else { return }
        var baseline = Self.loadDict(Self.baselineKey)
        var newBadges = badges
        var notices: [(title: String, total: Int)] = []
        for s in list {
            guard let d = try? await HGAPI.detail(s.id) else { continue }
            let total = d.episodes.count
            guard total > 0 else { continue }
            if baselineOnly || baseline[s.id] == nil {
                baseline[s.id] = total
                continue
            }
            let old = baseline[s.id] ?? total
            if total > old {
                newBadges[s.id, default: 0] += total - old
                notices.append((s.series_title, total))
                baseline[s.id] = total
            } else if total < old {
                baseline[s.id] = total
            }
        }
        saveDict(baseline, Self.baselineKey)
        badges = newBadges
        saveDict(badges, Self.badgeKey)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastCheckKey)
        guard !baselineOnly, !notices.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        for n in notices {
            let content = UNMutableNotificationContent()
            content.title = "追剧更新啦"
            content.body = "《\(n.title)》已更新至第 \(n.total) 集"
            content.sound = .default
            let req = UNNotificationRequest(identifier: "hg.chase.\(n.title).\(n.total)",
                                            content: content, trigger: nil)
            try? await center.add(req)
        }
    }
}
