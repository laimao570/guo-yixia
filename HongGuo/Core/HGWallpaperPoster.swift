import Foundation
import UIKit
import ImageIO

/// Netflix 顶部海报壁纸（guo一下自有功能，1.0.1）：壁纸清单复用
/// laimao570/dou-yixia-wallpapers 的 manifest.json 索引（约 6000 张
/// 高清横屏原图）；清单拉不到时回退 Wallhaven 公开 API 同条件池。
/// 以本地日期为种子每日确定性抽 40 张，当天固定、跨天换新；
/// 断网用上次缓存。回退点：删本文件并把 HGHomeView.hero 换回
/// heroLegacy 即可恢复 1.0.0 竖版海报。
struct HGWallpaper: Identifiable, Codable, Equatable {
    let id: String
    let imageURL: String
}

enum HGWallpaperPoster {
    private static let cacheKey = "guoyixia_wallpaper_daily_v1"

    private struct Cache: Codable {
        let day: String
        let items: [HGWallpaper]
    }

    private struct Manifest: Decodable { let items: [HGWallpaper] }

    private struct Response: Decodable {
        struct Item: Decodable {
            struct Thumbs: Decodable { let large: String? }
            let id: String
            let thumbs: Thumbs?
            let path: String?
        }
        struct Meta: Decodable {
            let lastPage: Int
            enum CodingKeys: String, CodingKey { case lastPage = "last_page" }
        }
        let data: [Item]
        let meta: Meta?
    }

    /// SplitMix64：日期种子确定性随机，同一天每次打开同一组。
    private struct SeededRNG: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }

    private static func dayKey(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd"
        return f.string(from: date)
    }

    private static func cached() -> Cache? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey) else { return nil }
        return try? JSONDecoder().decode(Cache.self, from: data)
    }

    private static func fetchPage(_ page: Int) async -> Response? {
        var c = URLComponents(string: "https://wallhaven.cc/api/v1/search")
        c?.queryItems = [
            URLQueryItem(name: "categories", value: "110"),
            URLQueryItem(name: "purity", value: "100"),
            URLQueryItem(name: "ratios", value: "16x9,16x10,21x9"),
            URLQueryItem(name: "atleast", value: "2560x1440"),
            URLQueryItem(name: "sorting", value: "favorites"),
            URLQueryItem(name: "page", value: String(page)),
        ]
        guard let url = c?.url else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(Response.self, from: data)
    }

    /// 当日 40 张：缓存命中直接回；否则优先壁纸仓库清单全池洗牌，
    /// 失败回退 Wallhaven 抽 2 页洗牌取 40。再失败回上次缓存，
    /// 没有就空，海报区渐变垫底，不拿别的图凑。
    static func dailyWallpapers(now: Date = Date()) async -> [HGWallpaper] {
        let day = dayKey(now)
        if let hit = cached(), hit.day == day, !hit.items.isEmpty {
            return hit.items
        }
        guard let seed = UInt64(day) else { return cached()?.items ?? [] }
        var rng = SeededRNG(state: seed)
        if let manifestURL = URL(string: "https://raw.githubusercontent.com/laimao570/dou-yixia-wallpapers/main/manifest.json"),
           let (data, resp) = try? await URLSession.shared.data(from: manifestURL),
           (resp as? HTTPURLResponse)?.statusCode == 200,
           let manifest = try? JSONDecoder().decode(Manifest.self, from: data),
           manifest.items.count >= 40 {
            var pool = manifest.items
            pool.shuffle(using: &rng)
            let items = Array(pool.prefix(40))
            if let encoded = try? JSONEncoder().encode(Cache(day: day, items: items)) {
                UserDefaults.standard.set(encoded, forKey: cacheKey)
            }
            return items
        }
        guard let first = await fetchPage(1), let lastPage = first.meta?.lastPage,
              lastPage > 1 else { return cached()?.items ?? [] }
        var pages = Set<Int>()
        while pages.count < 2 {
            pages.insert(Int(rng.next() % UInt64(lastPage)) + 1)
        }
        var pool: [HGWallpaper] = []
        var seen = Set<String>()
        await withTaskGroup(of: Response?.self) { group in
            for p in pages { group.addTask { await fetchPage(p) } }
            for await resp in group {
                for item in resp?.data ?? [] {
                    guard let url = item.path ?? item.thumbs?.large,
                          seen.insert(item.id).inserted else { continue }
                    pool.append(HGWallpaper(id: item.id, imageURL: url))
                }
            }
        }
        guard !pool.isEmpty else { return cached()?.items ?? [] }
        pool.shuffle(using: &rng)
        let items = Array(pool.prefix(40))
        if let data = try? JSONEncoder().encode(Cache(day: day, items: items)) {
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
        return items
    }
}

/// 壁纸图加载：原始字节走 HGImageCache 磁盘缓存（与封面共用上限），
/// 解码时用 ImageIO 降采样到显示像素，不把 2560+ 原图整张解进内存。
/// 只由海报视图预载当前 + 下一张。
final class HGWallpaperImageLoader: @unchecked Sendable {
    static let shared = HGWallpaperImageLoader()
    private let memory = NSCache<NSString, UIImage>()
    private init() { memory.totalCostLimit = 48 << 20 }

    func cached(_ url: URL, maxPixel: Int) -> UIImage? {
        memory.object(forKey: "\(url.absoluteString)|\(maxPixel)" as NSString)
    }

    func image(_ url: URL, maxPixel: Int) async -> UIImage? {
        let key = "\(url.absoluteString)|\(maxPixel)" as NSString
        if let hit = memory.object(forKey: key) { return hit }
        guard let data = await HGImageCache.shared.data(url) else { return nil }
        let img = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
            return UIImage(cgImage: cg)
        }.value
        if let img {
            let cost = Int(img.size.width * img.size.height * img.scale * img.scale * 4)
            memory.setObject(img, forKey: key, cost: cost)
        }
        return img
    }

    /// 只预载当前 + 下一张（调用方传下标集合，已去重限界）。
    func preload(_ urls: [URL], maxPixel: Int) {
        for u in urls {
            Task.detached(priority: .utility) { _ = await self.image(u, maxPixel: maxPixel) }
        }
    }
}
