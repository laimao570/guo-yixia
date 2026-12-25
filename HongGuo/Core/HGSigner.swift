import Foundation
import Openhongguo

/// 自部署签名服务（openhongguo-signer）播放兜底，借鉴开心果二次开发。
/// 平时走现有链路（绿果核心 / JS 核心）；取播放地址失败且已配置签名服务时，
/// 用 openhongguo SDK + 签名服务取播放地址。签名服务成功后 30 分钟内播放
/// 优先走签名服务，过后再试回现有链路；签名服务挂了退回原错误。
enum HGSigner {
    static let urlKey = "hg.signer.url"
    static let tokenKey = "hg.signer.token"

    static var url: String { UserDefaults.standard.string(forKey: urlKey) ?? "" }
    static var token: String { HGKeychain.get(tokenKey) ?? "" }
    static var isConfigured: Bool { !url.isEmpty }

    static func save(url: String, token: String) {
        lock.lock(); cachedClient = nil; cachedKey = ""; remoteUntil = .distantPast; lock.unlock()
        let u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if u.isEmpty {
            UserDefaults.standard.removeObject(forKey: urlKey)
            HGKeychain.delete(tokenKey)
        } else {
            UserDefaults.standard.set(u, forKey: urlKey)
            HGKeychain.set(tokenKey, token.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// 探活：GET /ready 须 ready=true，再 POST /feature-hash {} 验 token（400=通过，401=token 不对）。
    static func probe(url: String, token: String) async throws {
        var base = url.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard let ready = URL(string: base + "/ready"), let hash = URL(string: base + "/feature-hash"),
              ["http", "https"].contains(ready.scheme?.lowercased() ?? "") else {
            throw NSError(domain: "HGSigner", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "请填写以 http:// 或 https:// 开头的地址"])
        }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 15
        let session = URLSession(configuration: cfg)
        struct Ready: Decodable { var ready = false }
        guard let (data, resp) = try? await session.data(from: ready),
              let http = resp as? HTTPURLResponse else {
            throw NSError(domain: "HGSigner", code: 2, userInfo: [NSLocalizedDescriptionKey: "连不上签名服务"])
        }
        guard http.statusCode == 200 else {
            throw NSError(domain: "HGSigner", code: 3,
                          userInfo: [NSLocalizedDescriptionKey: "这个地址不是签名服务（HTTP \(http.statusCode)）"])
        }
        guard (try? JSONDecoder().decode(Ready.self, from: data))?.ready == true else {
            throw NSError(domain: "HGSigner", code: 4,
                          userInfo: [NSLocalizedDescriptionKey: "签名服务还在启动，稍后再试"])
        }
        var req = URLRequest(url: hash)
        req.httpMethod = "POST"
        req.httpBody = Data("{}".utf8)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let t = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { req.setValue(t, forHTTPHeaderField: "X-Signer-Token") }
        guard let (_, resp2) = try? await session.data(for: req),
              let http2 = resp2 as? HTTPURLResponse else {
            throw NSError(domain: "HGSigner", code: 2, userInfo: [NSLocalizedDescriptionKey: "连不上签名服务"])
        }
        switch http2.statusCode {
        case 400: return
        case 401:
            throw NSError(domain: "HGSigner", code: 5,
                          userInfo: [NSLocalizedDescriptionKey: t.isEmpty ? "签名服务要求填写 token" : "token 不对"])
        default:
            throw NSError(domain: "HGSigner", code: 6,
                          userInfo: [NSLocalizedDescriptionKey: "签名服务返回 HTTP \(http2.statusCode)"])
        }
    }
}

extension HGSigner {
    /// 签名服务成功后优先使用的时长（借鉴开心果 30 分钟）。
    static let remoteFor: TimeInterval = 30 * 60
    private static let lock = NSLock()
    private static var remoteUntil = Date.distantPast
    private static var cachedClient: OpenhongguoClient?
    private static var cachedKey = ""

    static var remoteFirst: Bool {
        lock.lock(); defer { lock.unlock() }
        return isConfigured && Date() < remoteUntil
    }

    private static func markRemoteSuccess() {
        lock.lock(); remoteUntil = Date().addingTimeInterval(remoteFor); lock.unlock()
    }

    /// SDK 客户端（签名服务单独一台匿名设备，档案与现有链路互不影响）。
    private static func client() throws -> OpenhongguoClient {
        let key = url + "\n" + token
        lock.lock(); defer { lock.unlock() }
        if let c = cachedClient, cachedKey == key { return c }
        var options = ClientOptions(retryAttempts: 3, deviceResets: 3)
        options.signerUrl = url
        options.signerToken = token.isEmpty ? nil : token
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("openhongguo", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let c = try OpenhongguoClient.create(
            profile: dir.appendingPathComponent("anonymous-signer.json"), options: options)
        cachedClient = c; cachedKey = key
        return c
    }

    /// 用签名服务取播放地址，映射成猫果 HGSource。失败抛错，调用方退回原错误。
    static func source(_ vid: String) async throws -> HGSource {
        let r = try await client().resolvePlayback(vid)
        let pb = r.playback
        guard pb.audioUrl.isEmpty else {
            throw NSError(domain: "HGSigner", code: 7,
                          userInfo: [NSLocalizedDescriptionKey: "签名服务返回的音视频分离格式暂不支持"])
        }
        let key = (pb.protected || pb.streams.contains { $0.protected }) ? r.contentKey?.key : nil
        let variants: [HGVariant] = pb.streams.compactMap { st in
            let u = st.url.trimmingCharacters(in: .whitespaces)
            guard !u.isEmpty, !st.hls, !st.dash, st.codec.lowercased() != "bytevc2" else { return nil }
            if st.protected || pb.protected, key == nil { return nil }
            let codec = st.codec.lowercased()
            return HGVariant(url: u, contentKey: (st.protected || pb.protected) ? key : nil,
                             codec: codec == "h265" ? "hevc" : codec, quality: st.definition,
                             userAgent: "", referer: "",
                             width: st.width > 0 ? st.width : nil,
                             height: st.height > 0 ? st.height : nil,
                             bitrate: st.bitrate > 0 ? st.bitrate : nil)
        }
        guard !variants.isEmpty else {
            throw NSError(domain: "HGSigner", code: 8,
                          userInfo: [NSLocalizedDescriptionKey: "签名服务没有返回可播放的视频"])
        }
        markRemoteSuccess()
        let first = variants[0]
        return HGSource(vid: vid, variants: variants, width: first.width, height: first.height)
    }
}
