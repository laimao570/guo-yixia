<p align="center">
  <img src="docs/brand/app-icon.png" width="128" alt="guo一下 icon">
</p>

<h1 align="center">guo一下</h1>

<p align="center">原生 SwiftUI 的红果短剧客户端，适配 iPhone Duo 折叠屏、iPad 与普通 iPhone。开源免费，非官方。</p>

**guo一下基于 [GuoDuo](https://github.com/81199000/GuoDuo) 二次开发**（GPL-3.0，LICENSE 与 NOTICE 原样保留），界面改成三布局 + 可移动布局胶囊 + 视频圆圈功能区，并加了开屏动画、书架搜索排序、首页随机一部（全库随机抽取）、本地观看小结四项自有改动；其余功能沿用原项目：竖滑追剧、弹幕、环境光、折叠屏半折布局、账号同步。

> 数据来自红果平台接口（非官方），部分片源来自西饭 / 河马接口。接口未公开，随时可能失效；内容是平台真实数据，不造假。

## 界面

- **底部布局胶囊**：收起只剩蓝底「布局」键，点开首页 / 推荐 / 搜索 / 我的向左依次弹性弹出，选功能自动收起，展开再点布局切换三布局；长按拖动换位置、松手吸附边缘并记住。推荐页播放时胶囊隐藏，靠返回键回首页。颜色跟随系统，统一全浅或全深。
- **首页三布局**（冷启动默认 Netflix，胶囊「布局」键或「我的 → 设置 → 首页布局」切换，三布局共用同一份分区与数据，只换排版）：
  - **Netflix**：大海报轮播（播放 / 追剧，整页底色跟着封面主色变）+ 一行一个榜单横着滑：继续观看、我的追剧、今日热播 Top 10（描边大数字）、各榜单。
  - **Bilibili**：双列网格海报卡（封面 + 剧名 + 热度 / 标签）。
  - **YouTube**：大卡纵列（16:9 封面 + 标题 + 集数 / 热度 / 标签信息行）。
- **顶部**：guo一下字标 + 右侧搜索圆键 + 真实分区行：全部 / 真人剧 / 漫剧 / AI 剧 / 系列剧 / 西饭 / 河马，按屏幕宽度自动排，放不下的收进「类别」菜单；往下滑分区栏收起，往上滑弹回来。

## 功能（沿用 GuoDuo）

**搜索**：热门搜索、为你推荐、边打字边出联想（剧名 + 演员）、粘贴红果分享链接直接打开。

**推荐**：竖滑一屏一部，后台提前备好；顶部频道：关注 / 合集 / 漫剧 / 真人剧 / 推荐。

**播放**：竖滑切集、横滑快进快退（带预览）、长按加速、倍速、画中画；清晰度自动 / 1080P / 720P / 480P / 360P；黑边环境光；视频右侧圆圈功能区（封面圆 + 彩虹呼吸灯进度环，长按半包围展开点赞 / 评论 / 收藏 / 返回，滑到松手触发；长按视频下半部分出播放设置：选集、清晰度、倍速、弹幕、画面、环境光、截图、锁定）；分集评论只读；听书模式。

**账号**：手机号 + 验证码登录，或扫码登录红果账号；登录后同步个性化推荐、云端观看记录、收藏、预约。

**折叠屏 / iPad**：桌面半折、书本半折、外屏 / 内屏 / 横竖屏单独调过布局。

**我的 / 设置**：历史 / 收藏 / 点赞 / 预约（书架可本地搜剧名、按最近看 / 剧名 / 集数排序），「我的」有本地观看小结；设置按 iOS 设置样式分组：外观（跟随系统 / 白天 / 夜晚、首页布局、开屏动画、首页随机一部）、播放、存储（缓存管理）、反馈、关于（版本、检查更新、致谢、数据来源、协议）。

**检查更新与反馈**：检查更新指向本仓库 [laimao570/guo-yixia](https://github.com/laimao570/guo-yixia)（软件源 `docs/source/guo-yixia-github.json` + `docs/releases/` 更新说明）；问题反馈走 [GitHub Issues](https://github.com/laimao570/guo-yixia/issues)。取源核心热更新保留并已启用，清单在本仓库 `core/manifest.json`，Ed25519 验签为 guo一下自己的密钥对（接口变化时可经热更新修复，不必发新版）。

## 下载安装

支持 iOS / iPadOS **18.4 及以上**。guo一下没有上架 App Store，安装包是**未签名 IPA**，需要用自己的证书签名安装。

最新版本 **1.0.6**，在 [Releases](https://github.com/laimao570/guo-yixia/releases) 下载 `guo-yixia-1.0.6-unsigned.ipa`（Release 标题「guo一下 1.0.6」，只保留最新版），或添加软件源后在签名工具里安装 / 更新：

| 软件源 | 地址 |
| --- | --- |
| guo一下源 | `https://raw.githubusercontent.com/laimao570/guo-yixia/main/docs/source/guo-yixia.json` |
| guo一下源（GitHub） | `https://raw.githubusercontent.com/laimao570/guo-yixia/main/docs/source/guo-yixia-github.json` |

> ⚠️ 买来的证书可能被苹果吊销（「掉签」），掉签后 App 打不开，只能换证书重签。不要用网上流传的免费 / 共享证书。请勿分发已签名安装包。

## 常见问题

- **打开就闪退**：签名过期了，重新签名安装。
- **某部剧放不了**：部分集数只有 ByteVC2 编码，iOS 不支持；或在红果需要解锁。
- **推荐 / 取源全部失败**：红果接口变了。取源修复可经热更新下发（重开一次 App 即可）；仍不行再等 guo一下更新。
- **占用空间大**：「我的 → 设置 → 缓存管理 → 清理缓存」。
- **在 App 里发不了评论**：红果会把第三方客户端发的评论设成「仅自己可见」，所以 guo一下只做看评论。
- **遇到别的问题**：去 [GitHub Issues](https://github.com/laimao570/guo-yixia/issues) 提。

## 构建

需要 Xcode 26 以上、Node.js 和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。内部工程名保留 HongGuo / HG 前缀，只改显示名（guo一下）、bundle ID（`com.guoyixia.app`）与版本（1.0.0 起顺序递增，1.0.1 回退后跳至 1.0.2）。

```sh
git clone https://github.com/laimao570/guo-yixia.git && cd guo-yixia
brew install xcodegen
cd core && npm ci && node build.cjs && cd ..
xcodegen generate
xcodebuild -project HongGuo.xcodeproj -scheme HongGuo -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO
```

GitHub Actions 编译流程在 `.github/workflows/build-ipa.yml`（手动触发：macOS runner + XcodeGen + Node 打包 JS 核心 + 未签名 IPA）。

## 目录结构

- `Vendor/lvguo/`：绿果 Rust 核心（全集列表、取流、本地解密流），`HongGuo/Core/LVCore.swift` 是它的 Swift 封装
- `core/upstream/`：取源核心（签名 / 设备注册 / 目录 / 搜索 / 取源），原样搬运自上游，只改了 transport 路径，版本见 `core/UPSTREAM_COMMIT`
- `core/account-feed.cjs`、`core/catalog-more.cjs`、`core/phone-login.cjs`：账号推荐流、云端记录、手机号登录、分集评论、搜索联想
- `core/shims/`：Node 内置模块在 JavaScriptCore 里的替身
- `core/entry.js`：导出给 Swift 调用的 `HG.*` 接口
- `HongGuo/Core/HGCore.swift`：JSContext 宿主 + Native.*（网络、AES、摘要、gzip、计时器）
- `HongGuo/Core/HGCencDecryptor.swift`：CENC AES-CTR MP4 解密
- `HongGuo/Core/HGTVRemote.swift`、`HongGuo/UI/HGTVRemoteView.swift`：电视联动代码（1.0.3 起入口暂时取消，代码保留不可达）
- `HongGuo/UI/HGHomeView.swift`：首页三布局（Netflix / Bilibili / YouTube，共用同一份数据）
- `HongGuo/Player`、`HongGuo/Storage`：播放器手势、弹幕、环境光、缓存管理，改自 [DouDuo](https://github.com/81199000/DouDuo)（GPL-3.0，2.0.0 前为 MIT）

## 免责声明

> 本声明说明项目意图与边界，**不构成法律意见，也不能免除法律责任**。

guo一下是非官方客户端，与红果短剧 / 字节跳动、西饭、河马及任何内容方**没有任何隶属、合作或授权关系**，不存储、不提供任何视频内容。数据来自红果平台接口（非官方）及西饭 / 河马接口，接口未公开，随时可能失效；不支持 ByteVC2 编码的集数。仅供个人学习研究使用，请勿用于商业用途或传播，所有商标归各自权利人所有。

仓库和软件源只提供**未签名 IPA**，由使用者自备证书签名安装。本项目**不出售、不提供任何证书**，证书来源、掉签等风险由使用者自行判断。

## 致谢、上游与许可

guo一下**基于 [GuoDuo](https://github.com/81199000/GuoDuo) 二次开发**，感谢原作者。GuoDuo 借鉴和使用的上游项目一并致谢：

- **取源核心**：[jackotom/hongguo-drama](https://github.com/jackotom/hongguo-drama)（GPL-3.0）。`core/upstream/` 原样搬运自它，在 App 里用 JavaScriptCore 运行。它的上游贡献者包括 woshishiq1/drpys、N3urda/hongguoTV、tsukiyo-zero/hongguoTV、charlie901208/HGTV 等，详见 [NOTICE](NOTICE) 和各文件头部。
- **播放核心**：[Amor5207/lvguo-core](https://github.com/Amor5207/lvguo-core)（绿果核心，GPL-3.0）。全集列表和取流由它的 Rust 核心完成，编译成静态库放在 `Vendor/lvguo/`；对应的上游提交见 `Vendor/lvguo/LVGUO_CORE_COMMIT`，本地改动和借鉴的上游修复见 `Vendor/lvguo/*.patch`，编译脚本 `scripts/build_lvcore.sh`。JS 备用核心里的 `core/lv-single.cjs` 是它 1.1.7 取源路线的 JavaScript 二次开发实现，可经签名热更新下发。
- **借鉴项目**：[Amor5207/lvguo-tv](https://github.com/Amor5207/lvguo-tv)（绿果 TV，GPL-3.0）。账号推荐流、云端观看记录 / 收藏、手机号登录、分集评论、头像地址、写接口签名这些部分，照它的请求格式实现（没有直接拷贝文件），详见 [NOTICE](NOTICE)。
- **播放器等组件**：姊妹项目 [DouDuo](https://github.com/81199000/DouDuo)（GPL-3.0，2.0.0 前为 MIT）。

本项目以 [GPL-3.0](LICENSE) 协议开源：你可以自由使用、修改和再分发，但衍生作品同样必须以 GPL-3.0 开源。LICENSE 与 NOTICE 原样保留。
