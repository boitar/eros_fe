# Eros-FE
[English](./README.md) | 简体中文

一个使用 Flutter 编写的跨平台非官方 E-Hentai / ExHentai 客户端，原生覆盖 **iOS / iPadOS / Android / macOS / Windows**（支持平板、桌面与折叠屏自适应分栏）。

本仓库是 [erosTeam/eros_fe](https://github.com/erosTeam/eros_fe) 的个人深度增强 fork。`custom` 分支围绕现代液态玻璃视觉体系、多端原生交互、内置网络直连、收藏与画廊全链路管理、账号资产与配额体验以及双渠道自动化发布进行了系统重构。

- **当前正式版（Stable）**：[`v1.14.0`](https://github.com/boitar/eros_fe/releases/latest)
- **最新预览版（Nightly）**：见 [GitHub Releases](https://github.com/boitar/eros_fe/releases)（可在应用内「设置 › 关于」切换接收 Nightly 更新）
- **iOS Bundle ID**：`cn.honjow.fehv`

## 应用截图

以下为 iOS 27.1 模拟器上的 iPhone Duo 截图，深色石墨主题，画廊内容均为 Non-H 分类。

### 合上（外屏）

| 首页（瀑布流大卡） | 搜索 | 画廊详情 |
| :---: | :---: | :---: |
| <img width="220" src="./screenshot/outer-home.png"> | <img width="220" src="./screenshot/outer-search.png"> | <img width="220" src="./screenshot/outer-detail.png"> |
| **缩略图** | **阅读** | **设置** |
| <img width="220" src="./screenshot/outer-thumbnails.png"> | <img width="220" src="./screenshot/outer-reader.png"> | <img width="220" src="./screenshot/outer-settings.png"> |
| **站点设置与 Cloudflare 验证** | | |
| <img width="220" src="./screenshot/outer-site.png"> | | |

### 展开（内屏）

展开后自动改为双栏：左栏是列表或设置首页，右栏显示画廊详情或设置子页；阅读器按可用宽度并排显示两页。原生竖向栏位于右侧。

| 首页与画廊详情（双栏） |
| :---: |
| <img width="720" src="./screenshot/inner-split.png"> |
| **双页阅读与缩略图条** |
| <img width="720" src="./screenshot/inner-reader.png"> |
| **设置（双栏）** |
| <img width="720" src="./screenshot/inner-settings.png"> |

## 相比上游的增强

**全平台视觉与材质体系**
- 统一浅色、石墨（细颗粒质感）、纯黑三种底色及增强对比度变体；支持「液态玻璃 / 毛玻璃 / 关闭玻璃」三态切换，并在开启系统「降低透明度 / 高对比度」时自动回退为高可读不透明卡片。
- 新增 4 档多外观应用图标（自适应跟随系统 / 凝脂白 / 曜石黑 / 紫韵经典），覆盖 iOS、macOS、Android 与 Windows。
- 瀑布流大卡连续圆角、分类胶囊、关注标签置顶着色及按实际栏宽自适应的 5 档卡片大小；全新增界面补齐中 / 繁 / 英 / 日 / 韩 / 俄 6 语言本地化。

**五端原生交互与自适应布局**
- **iOS / iPadOS 与折叠屏**：iOS 27.1+ 原生导航壳与铰链几何双栏、弹层竖向/水平折痕避让、原位抬起的灵动岛卡片长按菜单与原生 Core Haptics 触觉反馈。
- **Android**：提供玻璃版（首页搜索胶囊、详情底栏、玻璃阅读器、大屏导航轨）与实色 Material 3 双套界面、Android 16 风格设置首页与预测性返回。
- **macOS & Windows**：桌面三栏浮岛布局、侧边栏导航与自定义分组管理、卡片悬停操作、右键菜单、快捷键、设置双栏与桌面阅读器（版式切换、缩略图侧栏、滚轮翻页、Ctrl+滚轮缩放、F 全屏）；macOS 26+ 接入 AppKit 原生液态玻璃。

**网络直连、登录态与安全隔离**
- 内置零依赖「网络直连（绕过 SNI 与 DoH）」：移除旧版「域名前置」的证书跳过风险，保留完整 HTTPS 证书校验，提供标准连接（默认对 Surge / Clash / VPN 零侵入）、增强连接与兼容模式，附代理冲突检测、每日自动维护的 DoH 清单同步测速与 E 站 4 节点诊断。
- 重设计三端登录页、Cloudflare 验证闭环与 30 天登录态中心；GitHub 更新请求采用无 Cookie 独立客户端，加固跨站重定向与缓存凭证边界。

**账号全资产、图片配额与每日登录奖励**
- 账号页按需展示 GP / Credits / Hath 三币余额、管理权重（Moderation Power）与一键刷新，并同步点亮统一图片限额弹层。
- 三态图片配额准确区分「账户额度 / IP 不受限 / IP 高清受限」，重写深色可滚动阅读器 509 同页强刷与 MPV 509 透传。
- 支持 E-Hentai「Dawn of a New Day」每日登录奖励自动领取、设置页签到状态胶囊、统一顶部横幅队列，以及手动强制重载论坛头像与零闪烁头像固定缓存。

**收藏与画廊阅读/下载全链路**
- **收藏体系**：按标签（命名空间/译文/正则/排除）与 10 类画廊分类自动分流的「收藏规则」、收藏多选/滑选批量移动（可撤销）与移出、平铺收藏备注与 200 字编辑、分段范围检索（全部 / 标题 / 标签 / 备注）与关键词高亮。
- **画廊与下载**：重构画廊元数据详情页与沉底按需展开的画廊统计（四周期榜单与交互柱状图）；新增版本血缘总览与已下载画廊增量更新；新增 iOS 后台下载保活与实时进度通知，彻底修复 Dio 超时单位放大导致的 0 B/s 卡死与 H@H 死节点自动换源补下。

**阅读器漫画图片 AI 翻译**
- 内置本地漫画气泡检测与日文文字识别（Apple 端采用原生 CoreML 硬件加速，Android / Windows 采用 ONNX Runtime，模型按需下载不打入安装包），支持无痕擦字、竖/横排漫画嵌字、黑底白字保留、双页按阅读顺序依次显示与单气泡查看原文/手改译文。
- 支持 Apple 本机 / Android ML Kit 离线翻译、谷歌翻译、免费云端源哔哩哔哩 `Index-Translate`（仅上传纯文本）及自定义 OpenAI 兼容 / DeepL API（含本机/局域网免 Key 与每画廊自费源防误扣确认）。

**双渠道更新与自动化发布**
- 全新关于页展示编译期注入的完整版本、发布渠道（Stable / Nightly / Dev）与提交信息，应用内支持 Stable / Nightly 双渠道 SemVer 更新检测、冷启动提醒浮条、更新详情弹层，以及 Android / macOS（Sparkle 2）/ Windows（Velopack）应用内下载与安装更新。

## 版本更新迭代

| 版本 | 日期 | 核心迭代内容 |
| --- | --- | --- |
| [**v1.14.0**](https://github.com/boitar/eros_fe/releases/tag/v1.14.0) | 2027-01-02 | 新增年度阅读报告（#54）：纯离线秒开聚合与跨设备云端收藏增量同步、暗房杂志特刊纸色/3 档隐私防护与完整无裁切封面、24h 深夜表盘与致命开关 Top 5 离线锐评、弹射世界物理等待台、12/20–01/31 季节展示窗口、手机/iPhone Duo/平板多形态适配及三形态高清 PNG 导出 |
| [**v1.13.3**](https://github.com/boitar/eros_fe/releases/tag/v1.13.3) | 2026-12-29 | 修复 Android 正式包本地图片翻译首次推理闪退并增加发版自动化包体校验（修复 #59，#60）；将 macOS 应用包名、显示名与系统菜单统一为 `Eros-FE` 并修复全屏阅读顶部白条遮挡顶栏（修复 #55，#56） |
| [**v1.13.2**](https://github.com/boitar/eros_fe/releases/tag/v1.13.2) | 2026-12-28 | 修复二次搜索清空与软键盘残留并补齐搜索页全屏右滑返回（修复 #44、#45，#49）；修复阅读器翻译按钮隐藏开关并新增韩语图片翻译（修复 #46，#48）；将「单点收藏」与「规则收藏」拆分为独立设置选项（修复 #47，#50） |
| [**v1.13.1**](https://github.com/boitar/eros_fe/releases/tag/v1.13.1) | 2026-12-25 | 全屏右滑返回扩展至垂直阅读、画廊详情页及全部 4 个子页，缩短阅读器滑出阈值并新增轻甩/反向取消（修复 #39，#40）；修复竖屏收藏框偏左及居中浮层底部安全区与键盘避让（#41） |
| [**v1.13.0**](https://github.com/boitar/eros_fe/releases/tag/v1.13.0) | 2026-12-16 | 阅读器漫画图片 AI 翻译（本地气泡检测/OCR、无痕擦字与竖/横排嵌字、多翻译源与隐私保护、双页顺序显示，#38）；Apple 端最低系统要求提升至 iOS/iPadOS 16.0+、macOS 14.0+（旧系统保留 `v1.12.2` 与 `archive/v1.12-legacy-ios15` 存档） |
| [**v1.12.2**](https://github.com/boitar/eros_fe/releases/tag/v1.12.2) | 2026-12-06 | Android / macOS / Windows 应用内下载安装更新、详情页上拉缩略图续滚对齐修复（#33）、iOS 多页点击状态栏回顶修复（#34）、iPhone Duo 分组完成按钮避让与画廊作者 4 级解析/零结果兜底 |
| [**v1.12.0**](https://github.com/boitar/eros_fe/releases/tag/v1.12.0) | 2026-12-01 | 网络直连（SNI 绕过 / DoH）、账号全资产与三态图片配额、每日登录奖励、规则/批量/备注收藏、画廊信息与版本血缘重设计、0 B/s 下载卡死修复、双渠道更新检测、防闪烁头像与 iOS 浮条/搜索闪烁修复 |
| [**v1.11.2**](https://github.com/boitar/eros_fe/releases/tag/v1.11.2) | 2026-11-26 | 移动端与窄窗登录页空白修复、iOS 后台画廊下载保活与通知、画廊版本血缘与增量更新初版 |
| [**v1.11.1**](https://github.com/boitar/eros_fe/releases/tag/v1.11.1) | 2026-11-24 | 网页登录旧 Cookie 清理竞速与安全验证状态修复、Windows 便携包正式上线 |
| [**v1.11.0**](https://github.com/boitar/eros_fe/releases/tag/v1.11.0) | 2026-11-24 | 跨平台登录页、Cloudflare 闭环、30 天登录态、侧栏与设置重设计、4 档应用图标、桌面三栏浮岛 |
| [**v1.10.1**](https://github.com/boitar/eros_fe/releases/tag/v1.10.1) | 2026-11-11 | 新增「显示完整标题」模式，分行展示活动/社团前缀、主标题与副标题 |
| **v1.10.0-nightly** | 2026-11-10 | 整套新版 UI 与液态玻璃架构首次跨平台落地 Android 与桌面端（macOS / Windows） |
| **v1.9.2+566 (custom)** | 2026-10-16 ~ 11-03 | 从上游 `master` 起步整合 11 个基础修复模块，完成 iOS 27.1 原生壳、iPhone Duo 与 UI P1–P5 重构 |

### 2027-01-02：v1.14.0，全新年度阅读报告

Tag：`v1.14.0`（[Release](https://github.com/boitar/eros_fe/releases/tag/v1.14.0)）。

- **纯离线聚合与跨设备云端收藏增量同步（[#54](https://github.com/boitar/eros_fe/pull/54)）：** 打开即自动基于本机阅读历史、阅读进度、下载记录与本地收藏完成离线聚合，无需等待网络；按需开启云端收藏增量同步即可拉取全部 10 个云端收藏夹与收藏备注，自动融合换机前的跨设备阅读足迹。
- **暗房杂志特刊、完整无裁切封面与 3 档隐私防护：** 内置「暗房赤箔」「深夜蓝调」「和纸特刊」「画廊白册」4 套暗房杂志特刊纸色主题与「露骨 / 微糊 / 社死防护」3 档隐私保护；采用双层画展装帧呈现完整无裁切封面，搭配 3D 扇形藏书抽牌浏览、3D 透视赤金箔年度鉴定卡与「层叠 / 翻页 / 幕布」3 套 3D 翻页动效。
- **24h 深夜表盘、致命开关 Top 5 锐评与弹射世界等待台：** 通过 24 小时精密深夜表盘与双色月度火力曲线刻画作息峰值及本机/云端阅读节奏（本机计时支持 30 分钟会话自动合并并过滤锁屏误计）；自动过滤噪声标签提炼年度「致命开关 Top 5」「偷偷在刷 Top 3」并基于内置离线词库生成专属锐评与年度称号；云端同步等待期间内置纯物理双弹板弹射台，实时将拉取的画廊封面化作弹球开玩。
- **12/20–01/31 季节展示窗口、多形态适配与三形态高清 PNG 导出：** 每年 **12 月 20 日至次年 1 月 31 日** 自动开放季节入口并在跨年后锁定当届回顾年份；全面适配手机、iPhone Duo（折叠外屏 / 内屏平展 / 书本半折 / 桌面半折）、平板及桌面大屏，支持一键导出「精简鉴定卡」「竖版完整长图」「横屏双栏全景」三种高清 PNG 海报并保留所选纸色与隐私档位。

### 2026-12-29：v1.13.3，Android 图片翻译首次推理闪退修复、macOS 应用名称统一与全屏阅读顶栏修复

Tag：`v1.13.3`（[Release](https://github.com/boitar/eros_fe/releases/tag/v1.13.3)）。

- **Android 图片翻译首次推理闪退修复（修复 [#59](https://github.com/boitar/eros_fe/issues/59)，[#60](https://github.com/boitar/eros_fe/pull/60)）：** 修复 Android 正式安装包在阅读器中首次点击「译」触发本地图片翻译推理时应用立即闪退的问题（补齐 ONNX Runtime 构建优化保留规则），并在发版构建与签名流程中增加自动化包体校验，防止后续 Android 版本回归。
- **macOS 应用名称统一与全屏阅读体验修复（修复 [#55](https://github.com/boitar/eros_fe/issues/55)，[#56](https://github.com/boitar/eros_fe/pull/56)）：** 将 macOS 应用包名（`Eros-FE.app`）、系统显示名称与全语言菜单栏菜单项统一由旧称 `fehviewer` / `APP_NAME` 更新为 `Eros-FE`（应用标识不变，升级完整保留本地配置与数据）；修复进入原生全屏阅读时窗口标题栏占位残留纯白横条并遮挡顶部操作栏的问题，退出全屏后红绿灯与顶栏排版正常恢复，完整支持玻璃态/实色双模式与刘海屏安全区。

### 2026-12-28：v1.13.2，搜索稳定性与全屏滑动返回、图片翻译开关修复与韩语支持、单点收藏与规则收藏拆分

Tag：`v1.13.2`（[Release](https://github.com/boitar/eros_fe/releases/tag/v1.13.2)）。

- **图片翻译开关修复与韩语支持（修复 [#46](https://github.com/boitar/eros_fe/issues/46)，[#48](https://github.com/boitar/eros_fe/pull/48)）：** 关闭「在阅读器里显示『译』」后在所有语言画廊内立即彻底隐藏翻译按钮与状态浮层，且不再触发后台预热或自动翻译；「目标语言」新增韩语（한국어）支持（含系统离线翻译、DeepL、Google、OpenAI 兼容接口等及自动语言识别），并针对韩文气泡优化横排默认排版、按词边界折行与混排字距。
- **搜索稳定性修复与搜索页全屏滑动返回（修复 [#45](https://github.com/boitar/eros_fe/issues/45)、[#44](https://github.com/boitar/eros_fe/issues/44)，[#49](https://github.com/boitar/eros_fe/pull/49)）：** 修复连续多次搜索时输入框文本异常清空与软键盘跨画廊详情/阅读页/首页残留的问题，清空按钮即时回到初始页并取消旧搜索，拖动列表、提交搜索或跳转页面时自动收起键盘；开启「拖动返回」后，搜索初始页、标签建议页及搜索结果页均支持全屏右滑返回（起滑自动收起键盘，收藏多选与大屏分栏空详情页自动避让）。
- **「单点收藏」与「规则收藏」拆分为独立选项（修复 [#47](https://github.com/boitar/eros_fe/issues/47)，[#50](https://github.com/boitar/eros_fe/pull/50)）：** 在「E·H 设置」中将两项能力拆分为独立开关：仅开「单点收藏」时单击静默收藏至上次分类（无「新建规则」提示），长按呼出纯净收藏夹选择器；两项同时开启时支持协同与清晰的多语言优先级说明，此前自动迁移且未设规则的用户升级后自动还原为「单点收藏」开启，已有自定义规则原样保留。

### 2026-12-25：v1.13.1，全屏滑动返回扩展、阅读器滑出阈值优化与竖屏浮层安全区修复

Tag：`v1.13.1`（[Release](https://github.com/boitar/eros_fe/releases/tag/v1.13.1)）。

- **全屏滑动返回与阅读器滑出体验优化（修复 [#39](https://github.com/boitar/eros_fe/issues/39)，[#40](https://github.com/boitar/eros_fe/pull/40)）：** 开启「阅读设置 › 拖动返回」后，垂直阅读未放大时支持在屏幕任意位置右滑返回（保留垂直滚动、双击缩放与单击呼出工具栏，放大后自动禁用并支持双指取消）；画廊详情页及「所有缩略图 / 全部评论 / 画廊详细信息 / 版本历史」全部 4 个子页同步支持全屏右滑返回（不影响桌面端鼠标框选与触控板）；横向单页、双页与折叠屏阅读的上下滑出阈值缩短至最高 `96pt`，并新增同向轻甩退出与反向回拉即时取消。
- **竖屏收藏框及居中浮层安全区修复（[#41](https://github.com/boitar/eros_fe/pull/41)）：** 修正竖屏顶角状态栏/系统胶囊遮挡被误算为全高侧边栏导致的偏左问题，使「收藏到」及规则、标签详情、作者信息、卡片长按菜单等居中浮层恢复水平对称居中；同时在常规高度下为底部导航栏预留舒适呼吸间距，并完善软键盘弹出中途与极矮窗口的避让及防溢出逻辑。

### 2026-12-16：v1.13.0，阅读器漫画图片 AI 翻译与 Apple 端最低系统版本提升

Tag：`v1.13.0`（[Release](https://github.com/boitar/eros_fe/releases/tag/v1.13.0)）。

- **阅读器漫画图片 AI 翻译（[#38](https://github.com/boitar/eros_fe/pull/38)）：** 阅读器底部进度条右端新增 Liquid Glass「译」按钮、轻量阶段状态胶囊与系统原生长按菜单；支持本地按需下载模型完成气泡检测与日文 OCR、保留网点与黑边的无痕擦字、竖/横排漫画嵌字、单气泡查看原文与手改保留，以及双页阅读顺序亮出译文与智能预取。
- **多翻译来源与隐私保护：** 支持 Apple 本机（iOS 18+ / macOS 15+）与 Android ML Kit 离线翻译、谷歌翻译、免费云端源哔哩哔哩 `Index-Translate`（仅上传纯文本）与自定义 OpenAI 兼容 / DeepL API（支持编辑留空保密、本机/局域网免 Key、自费源翻译前确认提示与自定义超时回退），并内置实时排版预览卡片与 6 语种本地化。
- **最低系统版本要求提升与 `v1.12` 存档：** 因 Apple 端采用原生 CoreML 推理，自 `v1.13.0` 起最低系统要求提升至 **iOS / iPadOS 16.0+** 与 **macOS 14.0+**；仍停留在 iOS 15.5/15.6 或 macOS 12.1 的设备请继续使用已存档的 [`v1.12.2`](https://github.com/boitar/eros_fe/releases/tag/v1.12.2) Release 与 [`archive/v1.12-legacy-ios15`](https://github.com/boitar/eros_fe/tree/archive/v1.12-legacy-ios15) 分支。

### 2026-12-06：v1.12.2，应用内更新安装、缩略图续滚与 iOS 状态栏回顶修复、作者 4 级解析与 Duo 顶栏避让

Tag：`v1.12.2`（[Release](https://github.com/boitar/eros_fe/releases/tag/v1.12.2)）。

- **应用内下载与安装更新（[#32](https://github.com/boitar/eros_fe/pull/32)）：** 更新弹窗新增下载进度、安装状态、失败重试与桌面端退出后安装；Android 按架构自动匹配校验签名 APK 并调起安装器，macOS 接入 Sparkle 2，Windows x64 便携版接入 Velopack，iOS 保留发布页入口。
- **缩略图上拉续滚对齐修复（修复 [#33](https://github.com/boitar/eros_fe/issues/33)，[#35](https://github.com/boitar/eros_fe/pull/35)）：** 详情页保持 9 张预览；底部上拉改按实际最后渲染序号与真实网格列宽向下取整续滚（3 列精准衔接 #10，修复二次上拉跳 #16、单页 40 张错位与分栏失真），点击标题始终从 #1 开始，并移除强解包与负偏移隐患。
- **iOS 点击状态栏回顶修复（修复 [#34](https://github.com/boitar/eros_fe/issues/34)，[#36](https://github.com/boitar/eros_fe/pull/36)）：** 恢复主页、收藏、搜索、所有缩略图、排行榜与日志页的状态栏点击回顶，隔离下载页「画廊 / 归档」双子页滚动状态，并为原生水平分类条关闭 `scrollsToTop`；阅读页为防误触丢进度有意不接入。
- **iPhone Duo 分组完成按钮避让与作者 4 级解析（[#31](https://github.com/boitar/eros_fe/pull/31)、[#30](https://github.com/boitar/eros_fe/pull/30)、[#29](https://github.com/boitar/eros_fe/pull/29)）：** 修复折叠态与横向展开态新建/编辑画廊分组完成按钮被竖排系统栏遮挡并统一双栏 24pt 顶栏带；重构详情页标题作者 4 级解析、长按液态玻璃菜单与零结果本地关键词兜底，并刷新双语文档。

### 2026-12-01：v1.12.0，网络直连、账号全资产与配额、规则与批量收藏、画廊血缘统计、双渠道更新、下载卡死与搜索闪烁修复

Tag：`v1.12.0`（[Release](https://github.com/boitar/eros_fe/releases/tag/v1.12.0)）。

- **网络直连与凭证隔离（[#13](https://github.com/boitar/eros_fe/pull/13)、[#24](https://github.com/boitar/eros_fe/pull/24)）：** 替代旧版「域名前置」并保留完整 HTTPS 证书校验，在 **设置 › 高级 › 网络直连** 新增标准连接（默认对代理零侵入）、增强连接与兼容模式，附代理冲突检测、DoH 同步测速与 4 节点诊断；GitHub 更新请求改用无 Cookie 独立客户端并加固跨站重定向与缓存凭证边界。
- **账号全资产、图片配额与每日登录奖励（[#22](https://github.com/boitar/eros_fe/pull/22)、[#21](https://github.com/boitar/eros_fe/pull/21)）：** 账号页新增 GP / Credits / Hath 三币余额、管理权重与一键三路刷新并同步点亮图片限额弹层；重设计三态图片配额（准确区分账户额度、IP 不受限与 IP 高清受限）及深色可滚动阅读器 509 重载；新增「Dawn of a New Day」每日登录奖励自动领取、设置页签到状态胶囊与统一顶部横幅队列。
- **规则收藏、批量管理、备注与收藏内检索（[#16](https://github.com/boitar/eros_fe/pull/16)、[#15](https://github.com/boitar/eros_fe/pull/15)）：** 新增按标签与 10 类画廊分类自动分流的「收藏规则」、原位抬起的灵动岛卡片长按菜单、双列收藏夹选择器与详情页分类气泡；新增收藏多选/滑选批量移动（可撤销）与移出、卡片与详情页备注编辑、分段范围检索（全部/标题/标签/备注）高亮与 iPhone Duo 双栏预览。
- **画廊信息页、按需统计与版本血缘重设计（[#14](https://github.com/boitar/eros_fe/pull/14)、[#19](https://github.com/boitar/eros_fe/pull/19)）：** 重构画廊元数据页微光立体卡片并在底部新增按需加载的画廊统计（四周期榜单与交互柱状图）；升级版本血缘总览弹层、已下载新版本角点与差异后缀高亮，优化下载页更新条与增量更新弹层，修复筛选态误删并完善折叠屏竖向/水平折痕避让。
- **下载卡死修复、双渠道更新与交互打磨（[#23](https://github.com/boitar/eros_fe/pull/23)、[#24](https://github.com/boitar/eros_fe/pull/24)、[#25](https://github.com/boitar/eros_fe/pull/25)、[#20](https://github.com/boitar/eros_fe/pull/20)、[#27](https://github.com/boitar/eros_fe/pull/27)、[#28](https://github.com/boitar/eros_fe/pull/28)）：** 修复 Dio 超时单位放大 1000 倍导致的 0 B/s 卡死，重构 H@H 换节点、单图错误隔离与 3 轮自动补下；重构关于页与 Stable/Nightly 双渠道更新检测；新增手动重载论坛头像（支持 CF 重试）与零闪烁头像固定缓存；修复 iOS 原生搜索页键盘弹出、连续输入与中文拼音组字时的顶部及结果区黑屏闪烁，优化收藏内搜索局部刷新与防抖识别画廊链接菜单联动（[#28](https://github.com/boitar/eros_fe/pull/28)）；修复 iOS 首页顶部签到/登录态/更新浮条的原生分组栏异常遮罩、导航栏穿模与玻璃外阴影问题（[#27](https://github.com/boitar/eros_fe/pull/27)）；提升 Android / macOS / Windows 玻璃弹窗可读性并支持降低透明度/高对比度不透明回退；CI 支持按 Git Tag 动态注入四端版本号（[#17](https://github.com/boitar/eros_fe/pull/17)、[#18](https://github.com/boitar/eros_fe/pull/18)）。

### 2026-11-26：v1.11.2，登录页空白修复、iOS 后台下载与增量更新

Tag：`v1.11.2`（[Release](https://github.com/boitar/eros_fe/releases/tag/v1.11.2)）。

- 修复 Android、iOS 与窄窗桌面端登录页表单坍缩为空白（仅见右上角出口地区胶囊）的问题，并补齐矮屏与 macOS 窄窗安全区保护（修复 [#9](https://github.com/boitar/eros_fe/issues/9)，[#10](https://github.com/boitar/eros_fe/pull/10)）。
- 新增 iOS 后台画廊下载保活、实时进度（iOS 26+ 原生 `BGContinuedProcessingTask` 与不打断音乐的静音混音回退）与后台完成无声本地通知（[#8](https://github.com/boitar/eros_fe/pull/8)）。
- 新增画廊版本血缘（Parent / Newer Versions 跳转）与已下载画廊的崩溃安全原子增量更新，自动复用已有本地图片并保留阅读进度。

### 2026-11-24：v1.11.1，网页登录修复

Tag：`v1.11.1`（[Release](https://github.com/boitar/eros_fe/releases/tag/v1.11.1)）。

- 清理完旧登录 Cookie 再打开登录页；清理失败时显示重试，避免用旧登录状态继续加载。
- 验证窗口打开失败后可重新点击，里站访问重试结束后也会恢复按钮状态。
- 区分「网页登录」与「安全验证」，修正跨平台内置浏览器的布局和交互（[#7](https://github.com/boitar/eros_fe/pull/7)）。

### 2026-11-24：v1.11.0，跨平台登录、侧栏与设置界面重设计

Tag：`v1.11.0`（[Release](https://github.com/boitar/eros_fe/releases/tag/v1.11.0)）。

- **侧栏、设置与多外观应用图标重设计（[#6](https://github.com/boitar/eros_fe/pull/6)）：** 统一跨平台侧栏与设置导航布局并引入新 SVG 图标体系；新增 **自适应（跟随系统）／凝脂白／曜石黑／紫韵经典** 4 档应用图标切换（覆盖 iOS 备选图标、macOS 动态程序坞图标、Android `<activity-alias>` 与 Windows 多分辨率图标及系统主题同步），登录页品牌徽章同步联动；修复 iOS 设置分栏分类/账号选中态与详情栈同步，桌面设置分栏初始及双击重置宽度统一为 34%。
- **三端登录页、Cloudflare 验证闭环与 30 天登录态管理（[#6](https://github.com/boitar/eros_fe/pull/6)）：** 重做移动端封面幕布与桌面端左右分栏登录页，支持剪贴板 Cookie 智能识别、出口探测与亚洲节点提醒；网络层优先识别 `cf-mitigated: challenge` 并支持里站 Cookie 重握手，内置验证浏览器通过后自动填表并获取 `igneous`；设置页点击已登录头像改为进入账号与 30 天登录态管理页，整合「重新认证」面板并新增进入应用顶部轻提醒。
- **桌面端三栏浮岛布局与分组管理重设计：** 桌面端升级三栏独立浮岛与发丝边框、重做桌面分组管理与编辑页；修复 Windows 设置中栏灰屏、代理插件注册与 Impeller 启动白/黑屏回退（Skia）；修复 macOS 阅读器顶栏与红绿灯重叠并补齐文件选择权限。
- **二级页面与弹层重设计：** 搜索、添加标签、评分、归档、种子、筛选、以图搜图、跳页/搜寻（新增首/上/下/末页四按钮）、收藏夹排序与搜索「更多」统一为新弹层与四级按钮体系（iOS 液态玻璃优先走原生 UIKit 弹层）。
- **iOS 原生壳、iPhone Duo 与 Android 玻璃打磨：** 修复 iPhone Duo 竖向侧栏开启「历史」后超过 5 项溢出卡死无法进设置（[#5](https://github.com/boitar/eros_fe/pull/5)）；Duo 横屏展开详情页背景延展至右侧系统栏下方、搜索操作迁至右侧系统栏，修复分栏工具栏归属与详情进场动画右缘闪烁；为单行栏页面补全顶部滚动渐隐，缓存复用原生玻璃视图以消除分栏弹窗穿透与重绘闪烁；优化 Android 液态玻璃顶栏与 `GlassBackdropGroup` 共享；修复长按画廊卡片收藏缺少震动反馈及 LiveContainer 分页 NaN 崩溃。
- **Issue 响应：**
  - 修复 [#2](https://github.com/boitar/eros_fe/issues/2)（[#4](https://github.com/boitar/eros_fe/pull/4)）：点击画廊标题下方作者/社团副标题时不再错误重复拼接引号（`artist:""name"$"`），统一与标签列表一致。
  - 响应 [#1](https://github.com/boitar/eros_fe/issues/1#issuecomment-6833126811) 后续反馈：关于画廊详情页任意位置横滑返回与阅读页双击退出的建议已记录，将在后续版本评估。

### 2026-11-11：v1.10.1，显示完整标题

Tag：`v1.10.1`（[Release](https://github.com/boitar/eros_fe/releases/tag/v1.10.1)）。

- **显示完整标题**（设置 › 外观与布局，位于「画廊页面显示日文标题」下方，默认关闭）。很多画廊标题形如 `(展会) [社团 (作者)] 罗马音标题 | 原文标题 [语言]`，只看罗马音往往读不懂。开启后：
  - 画廊卡片（列表、小列表、网格、瀑布流）把展会和社团前缀单独弱化成一行，接着是主标题，`|` 后面的另一语言标题另起一行；
  - 画廊详情页的大标题显示完整标题并分两段，不再只显示英文部分。
  关闭时与原来完全一致。

### 2026-11-10：v1.10.0-nightly，UI 重构适配 Android 与桌面端

Tag：`v1.10.0-nightly`（[Release](https://github.com/boitar/eros_fe/releases/tag/v1.10.0-nightly)）。

- **整个 UI 重构，适配 Android 与桌面端。** 液态玻璃组件接入 Android、macOS、Windows，macOS 26+ 使用 AppKit 原生玻璃，详见上方「五端原生交互与自适应布局」。
- **桌面端：** 侧边栏导航、卡片悬停与右键操作、键盘快捷键、设置双栏、桌面阅读器。
- **Android：** 玻璃版首页搜索胶囊、大屏导航轨、实色 Material 3 版本、玻璃阅读器与新版设置。
- **顶栏模糊（[#1](https://github.com/boitar/eros_fe/issues/1)）：** 列表静止时首项不再被液态玻璃模糊遮挡，内容滚入栏下后才出现软边（iOS、iPadOS、Android）；macOS 标题栏不再单独留出一条白色。
- **安装包：** iOS（无签名 IPA）、Android（arm64-v8a、armeabi-v7a、x86_64 分架构包与通用包）、macOS（DMG）；Windows 稍后提供。

<details>
<summary>早期 custom 起步与原型迭代记录（2026-10 ～ 2026-11-03）</summary>

### 2026-11-03：顶栏隐藏入口与语言设置着色修复（包 94–95）

关联 tag：`2026-11-02-hidden-tab-entry`、`2026-11-02-language-section-fix`、`2026-11-03-custom-hidden-tab-language`。

- **旧版玻璃顶栏的隐藏栏目入口**（原仓库 [erosTeam/eros_fe#24 的反馈](https://github.com/erosTeam/eros_fe/issues/24#issuecomment-6528333971)）：iOS 27.1 以下开启液态玻璃时，无论在「主页栏位设置」关闭哪一项，画廊、收藏、排行、下载顶栏左侧的入口都固定是「浏览历史」。现在按实际隐藏项显示：只隐藏 1 项时显示该项并直接打开，隐藏多项时显示 ⋯ 选择面板（顺序跟随设置），没有隐藏项时不显示；从入口打开的页面显示返回按钮；安全模式下不显示。与 iOS 27.1 原生导航共用同一份隐藏项数据。
- **语言设置分组着色**：深色模式下 设置 › 高级 的「语言设置」外层有一整块纯黑直角底，卡片更窄、偏灰、圆角更小。原因是该分组仍用 Flutter 原生 `CupertinoListSection.insetGrouped`，现已改为与其他分组相同的 `SliverCupertinoListSection.listInsetGrouped`，并加测试防止原生分组再次出现在 `lib/`。
- 验证：Flutter 全量 870 项通过；新增测试在回退修复时会失败。本机最高 runtime iOS 27.1（24A94425）／iPhone Duo 模拟器验证语言分组与其他分组一致、语言菜单正常；旧玻璃顶栏入口在 iPhone 18 Pro Max／iOS 27.0 模拟器完整矩阵通过。无签名 IPA（包 95）已发布到本 fork 的 [Releases](https://github.com/boitar/eros_fe/releases/latest)。真机效果仍待确认。

### 2026-11-01：Cloudflare 验证与 UI 打磨（包 79–93）

关联 tag：`2026-11-01-cf-verification`、`2026-11-01-custom-ui-refresh`。

- **Cloudflare 验证**：论坛（forums.e-hentai.org）受 Cloudflare 保护，旧版切换站点时会顺带请求论坛，被拦截后把整页「Just a moment...」HTML 当作报错弹出。现在切换站点只设置站点、取 igneous、选择配置，不再请求论坛。论坛请求被拦截时识别为 Cloudflare 拦截，弹窗询问是否在内置浏览器中验证，验证后自动重试一次。设置 › 站点新增「Cloudflare 验证」入口。网络报错只显示正文长度，不再输出整页 HTML。同时修复内置验证页一直空白的问题，头像上传里的验证也恢复可用。
- **瀑布流（大）标签**：标签由 2 行增加到 3 行，窄卡 4 行；关注标签排在最前，不会被「+N」折叠。
- **触感**：标签切换使用玻璃质感的清脆触感；原生栏按钮、竖向栏按钮、菜单打开与返回补齐轻触感；selection 改走应用自己的原生通道。
- **卡片大小**：「自定义宽度」改为每种列表样式 5 档，列数按实际栏宽计算。
- **原生壳打磨**：再次点当前标签先退回根页面；单栏详情转场主栏保持可见；详情背景与封面同图，消除切换画廊时的闪烁；对话框打开时原生栏保持标题；所有推入页统一向原生壳提供顶栏配置，并加源码守卫测试。
- **石墨颗粒**：修复背景颗粒的方格接缝。
- 验证：Flutter 全量 841 项通过，`flutter analyze lib test` 0 error。本机最高 runtime iOS 27.1（24A94425）／iPhone Duo 模拟器验证站点来回切换无弹窗、Cloudflare 验证页正常加载并提示「验证完成」。无签名 IPA（包 93）已发布到本 fork 的 [Releases](https://github.com/boitar/eros_fe/releases/tag/2026-11-01-custom-readme-refresh)。真机效果仍待确认。

### 2026-10-30：修复真机启动黑屏

关联 tag：`2026-10-29-ui-refresh-blackscreen-fix`。

- 画布底色只设置给应用自有窗口（有 rootViewController 且 windowLevel 为 normal），系统文本与键盘窗口保持透明，修复真机启动后整屏黑色的问题。

### 2026-10-29：UI 重构（P1–P5）

关联 tag：`2026-10-29-ui-refresh-p1-palette` 至 `2026-10-29-ui-refresh-p5-unification`。

- **P1 配色管线**：新增语义色 token（canvas、surface、field、hairline、text1–3 等），覆盖浅色、深色、增强对比度与 elevated 共 8 个变体；恢复「深色模式效果」（石墨／纯黑）；原生侧同步窗口与标签栏宿主底色。
- **P2 瀑布流（大）**：重写卡片外观、封面比例与解码、信息区和两行标签；按列表实际宽度自适应列数，展开的 iPhone Duo 列表跨过折痕。
- **P3 画廊详情**：重做首屏（氛围背景、等面积封面、标题解析与标题面板）、原生栏「分享 +…」菜单、标签、评论与缩略图；宽度 ≥ 700pt 或展开的 iPhone Duo 改为两栏。
- **P4 设置页**：分组首页、个人资料行、原生下拉菜单、统一分组列表样式与子页面外壳。
- **P5 统一质感**：开关跟随强调色；iOS 26–27.0 玻璃回退栏；行内说明移到分组页脚；沉浸大卡与画布颗粒。

### 2026-10-28：iPhone Duo 自适应与阅读器更新

关联 tag：`2026-10-28-iphone-duo-adaptive`、`2026-10-28-custom-iphone-duo`。

- 增加 iOS 27.1 保留区域与铰链几何桥接，按可用空间选择自适应布局，保留旧系统回退。
- 各标签维护独立的导航、画廊与搜索状态；更新原生顶栏、分段分类栏、滚动渐隐与多语言文案。
- 阅读器优化单双页、连续阅读、缩略图、系统栏与安全区，修复重进时的控制器生命周期与图片请求锁。

### 2026-10-26：收藏表单兼容与保存确认

关联 tag：`2026-10-26-favorite-form-fix`、`2026-10-26-custom-favorite-form-fix`。

- 收藏提交改用 URL 编码表单，避开 multipart 文本表单触发的 HTTP 403；归档下载、My Tags、站点设置与评论同步修正。
- 保存需服务端回读确认分类与备注，删除需确认已取消收藏；每次操作只发送一次 POST，不确定时有限回读。
- Flutter 全量 554 项通过；iPhone 18 Pro、iPad Pro 11-inch (M5) 与 iPhone Duo 共 12 项原生用例通过。

### 2026-10-18：画廊图片保存到相册

关联 tag：`2026-10-18-gallery-save-cache`、`2026-10-18-custom-gallery-save-cache`。

- 菜单统一为「保存当前图片／保存原图」，当前图片优先复用缓存，原图只复用已确认的原版文件。
- iOS 通过 PhotoKit 以仅添加权限导入，保留格式、透明度和动画；区分权限、下载、格式与写入错误。
- 全量 511 项测试通过；相册中的 PNG、JPEG、GIF 与源文件 SHA-256 一致。

### 2026-10-16：十一个模块整合进 custom

`custom` 从固定 master `2fe86b737` 起步，按序合入 11 个可独立交付的模块，每个模块分支只含一个直接基于 master 的完整提交：

| 模块 | 使用方式 | 独立分支 |
| --- | --- | --- |
| 瀑布流稳定性 | 设置 › 布局 › 瀑布流／瀑布流大卡片 | `codex/custom-waterfall` |
| 下载 | 暂停、继续或移回目录后重新检查已有文件 | `codex/custom-downloads` |
| 收藏 | 传统／玻璃表单、服务端确认、账号隔离 | `codex/custom-favorites-verified` |
| 分享 | iOS／iPadOS 链接、图片、文件与导出 | `codex/custom-sharing` |
| 历史 | 共享初始化、串行写入与等待同步 | `codex/custom-history` |
| 可见分组索引 | 可见 UUID／页面对应与重启恢复 | `codex/custom-group-index` |
| 操作语义 | 传统控件的操作标签 | `codex/custom-accessibility` |
| 触感 | 原生桥接、渐进下拉与操作反馈 | `codex/custom-haptics` |
| 头像 | 相册／文件／URL、验证重试与本机预览 | `codex/custom-avatar` |
| 网格标签 | 等高卡片、两行横滑标签 | `codex/custom-grid-tags` |
| 液态玻璃 | 设置 › 样式：原生导航、顶栏、弹窗与安全区 | `codex/custom-liquid-glass-verified` |

整合树通过全量 486 项测试，iPhone 18 Pro 与 iPad Pro 11-inch (M5) 通过 42 项原生用例。网格标签的当前独立 tag 为 `2026-10-15-custom-grid-tags-independent-verifier`。

</details>

## 构建与验证

工具链为 Flutter 3.47.1（最低 3.47.0）与 Xcode 27。首次检出后先准备本机配置，再执行：

```sh
cp lib/config/config.dart.sample lib/config/config.dart
analysis_before="$(mktemp)"
cp analysis_options.yaml "$analysis_before"
flutter pub get --enforce-lockfile
cp "$analysis_before" analysis_options.yaml
dart analyze --format=machine
flutter test --no-pub
```

模拟器构建使用 `Debug-SimulatorUI` 配置（不含 MLKit 与旧归档下载插件注册）。原生验收脚本位于 `benchmark/*_ui_tests/run-native.sh`，参数依次为设备 UUID、仓库外的输出目录和唯一运行名，例如：

```sh
bash benchmark/favorites_ui_tests/run-native.sh \
  "$DEVICE_UUID" "$OUTPUT_DIRECTORY" favorites
```

玻璃组合验收在收藏、头像、分组索引、触感或下载脚本前加 `EROS_VERIFY_GLASS=1`。

**尚未验收**：真机 VoiceOver 与震动强度、OCR、旧归档下载、LiveContainer，以及真实网络下的 Cloudflare 拦截与论坛上传。模拟器结果不能替代这些验收。

## 安装

本 fork 的四端安装包统一发布在 [GitHub Releases](https://github.com/boitar/eros_fe/releases)，提供 **Stable 正式版**（[Latest](https://github.com/boitar/eros_fe/releases/latest)）与 **Nightly 预览版** 双渠道，并附 `SHA256SUMS.txt` 校验文件：

- **Android**：提供签名 APK，大多数现代手机选择 `arm64-v8a`，不确定架构可选通用包 `universal`。
- **iOS / iPadOS**：提供无签名 arm64 IPA（`Eros-FE_<version>-unsigned.ipa`，Bundle ID `cn.honjow.fehv`，自 `v1.13.0` 起最低 iOS 16.0+；旧版 iOS 15.5/15.6 请使用 [`v1.12.2`](https://github.com/boitar/eros_fe/releases/tag/v1.12.2)），需使用 [AltStore](https://altstore.io) / SideStore 等工具自签安装；同 Bundle ID 覆盖前建议备份数据。
- **macOS**：提供通用架构 DMG（Apple Silicon + Intel，ad-hoc 签名，自 `v1.13.0` 起最低 macOS 14.0+；旧版 macOS 12.1 请使用 [`v1.12.2`](https://github.com/boitar/eros_fe/releases/tag/v1.12.2)），打开后拖入「应用程序」，首次启动可能需要右键 › 打开。
- **Windows**：提供 x64 便携 ZIP 包，解压后直接运行 `fehviewer.exe`。

> 应用内「设置 › 关于」支持检查 Stable / Nightly 双渠道更新。上游原版构建见 [erosTeam/eros_fe Releases](https://github.com/erosTeam/eros_fe/releases/latest)（不包含本 fork 的增强）。

## 功能

- [x] 跨平台原生支持：iOS / iPadOS / Android / macOS / Windows，平板、桌面与折叠屏自适应布局
- [x] 浅色／石墨／纯黑主题、液态玻璃／毛玻璃／实色材质切换与 4 档多外观应用图标
- [x] 热门、关注、主页、收藏与自定义分组（多条件组合与独立样式）
- [x] 列表、瀑布流、网格等视图切换与 5 档卡片大小
- [x] 画廊信息与按需统计、版本血缘总览与图片浏览、自动翻页
- [x] 内置网络直连（绕过 SNI 与 DoH）、里站表站切换与 Cloudflare 验证闭环
- [x] 搜索、高级搜索、以图搜图、标签翻译与自动补全
- [x] 用户登录、30 天登录态管理、账号全资产（GP / Credits / Hath / 管理权重）、三态图片配额与每日登录奖励自动领取
- [x] 生物认证锁定、应用内 Stable / Nightly 双渠道更新检测
- [x] 规则收藏、灵动岛长按菜单、收藏批量移动/移出、平铺备注与收藏内分段检索
- [x] 发表评论、评论赞踩与翻译、论坛头像管理（手动重载与零闪烁缓存）与快速回复
- [x] EH 设置与 My Tags 同步，长按标签快速设置
- [x] 下载、原图下载、归档下载、已下载画廊增量更新与 iOS 后台下载保活
- [x] WebDAV 同步历史、快速搜索、阅读进度与分组配置
- [x] 屏蔽二维码图片，按 pHash 屏蔽相似广告图

## 翻译

欢迎提交翻译，文案位于 `lib/l10n/{lang}.arb`。

## 感谢

UI 主要参考 [E-HentaiViewer](https://github.com/kayanouriko/E-HentaiViewer)，并借鉴以下项目的部分代码与逻辑：

- [E-HentaiViewer](https://github.com/kayanouriko/E-HentaiViewer)
- [EhViewer](https://github.com/seven332/EhViewer)
- [EhTagTranslation/Database](https://github.com/EhTagTranslation/Database)（标签译文数据库）

翻译贡献：

- [KeepSOBP](https://github.com/KeepSOBP)：韩语
- [pursel](https://github.com/pursel)、[Gigas002](https://github.com/Gigas002)：俄语
- [cristal-node](https://github.com/cristal-node)：日语

## 依赖项目（部分）

- 网络：[dio](https://pub.dev/packages/dio)
- 状态管理：[getx](https://pub.dev/packages/get)
- 数据库：[sqflite](https://pub.dev/packages/sqflite)
- 持久化：[shared_preferences](https://pub.dev/packages/shared_preferences)
- 国际化：[intl](https://pub.dev/packages/intl)
- 图片：[cached_network_image](https://pub.dev/packages/cached_network_image)、[extended_image](https://pub.dev/packages/extended_image)
