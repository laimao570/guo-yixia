import SwiftUI

/// 反馈中心在 guo一下里的配置（问题反馈已改走 GitHub Issues，此配置供「我的反馈」查询旧记录）：名称 / 颜色 / 日志（FCFeedback.swift 是两个 App 共用的，别在那里写 App 专属的东西）
enum FCFeedbackApp {
    static let name = "guo一下"
    /// 原反馈接口的项目名（查询旧反馈记录用，保留原值）
    static let project = "GuoDuo"

    static var background: Color { HGTheme.background }
    static var surface: Color { HGTheme.surface }
    static var surfaceHigh: Color { HGTheme.surfaceHigh }
    static var accent: Color { HGTheme.accent }
    static var onAccent: Color { HGTheme.textPrimary }
    static var textPrimary: Color { HGTheme.textPrimary }
    static var textSecondary: Color { HGTheme.textSecondary }
    static var textTertiary: Color { HGTheme.textTertiary }
    static var radius: CGFloat { HGTheme.radius }

    static func log(_ s: String) { HGTrace.log(s) }
    static var logURL: URL { HGTrace.url }
    static var logSize: Int? { HGTrace.fileSize }
    /// guo一下日志里没有用户名（只有剧名、集数、接口状态），原样上传
    static func scrubLog(_ d: Data) -> Data { d }
}
