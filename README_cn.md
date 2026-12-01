# Eros-FE
[English](./README.md) | 简体中文

一个使用 Flutter 编写的非官方 E-Hentai 客户端。本仓库是 [erosTeam/eros_fe](https://github.com/erosTeam/eros_fe)
的个人 fork，`custom` 分支重做主要界面并接入液态玻璃导航，修复下载、收藏、分享、历史、头像、触感与 Cloudflare 验证等问题。
最初面向 iOS／iPadOS 与 iPhone Duo，**新版 UI 现已支持 Android 与桌面端（macOS 和 Windows）**。

当前版本 `1.12.0`，iOS Bundle ID 为 `cn.honjow.fehv`。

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

**界面重构**
- 统一配色：浅色、石墨、纯黑三种底色，增强对比度变体，可选强调色开关；石墨背景带细颗粒质感。
- 瀑布流（大）卡片：连续圆角、分类胶囊、评分与日期同行，标签最多 3–4 行，关注标签排在最前并显示 My Tags 颜色。
- 卡片大小：每种列表样式 5 档，列数按实际栏宽计算，设置页直接预览竖屏与横屏列数。
- 画廊详情：模糊封面氛围背景、等面积封面、解析后的标题与「社团 · 作者」、标签与评论分组；宽屏和展开的 iPhone Duo 改为两栏。
- 设置：分组首页（浏览／内容／系统）、原生下拉菜单、统一的子页面外壳。

**iPhone Duo 与原生导航**
- 接入 iOS 27.1 保留区域与铰链几何，按可用空间选择单栏或双栏，详情页可按折痕分栏。
- iOS 27.1+ 使用原生壳（原生顶栏、竖向栏、标签栏），iOS 26–27.0 使用玻璃回退栏；转场、详情闪烁和子页面顶栏已逐页核对。
- 阅读器优化单双页、连续阅读、缩略图条、系统栏与安全区。

**Android 与桌面端**
- 新版 UI 已适配 Android 与桌面端。Android 提供玻璃版与实色（Material 3）两套界面：首页顶部搜索胶囊、大屏左侧导航轨、详情页底部操作栏、玻璃阅读器、Android 16 风格设置首页与预测性返回。
- macOS 26+ 底栏、设置栏与菜单使用 AppKit 原生液态玻璃，标题栏与内容画布同色。
- 桌面端新增侧边栏导航、卡片悬停快捷操作、右键菜单与键盘快捷键、设置双栏，以及桌面阅读器（版式切换、缩略图侧栏、两侧翻页按钮、滚轮翻页、Ctrl+滚轮缩放、F 全屏）。
- 各平台都可在「液态玻璃／毛玻璃」之间切换材质，或关闭玻璃效果。
- Windows：已完成界面适配并提供 x64 便携版安装包。

**功能修复与增强**
- Cloudflare 验证：切换 E-Hentai／ExHentai 不再请求论坛；论坛被拦截时引导到应用内验证，设置 › 站点新增「Cloudflare 验证」；报错不再弹出整页 HTML。
- 收藏：改用 URL 编码表单避免 HTTP 403，保存与删除都以服务端回读结果为准。
- 下载：暂停、继续或移回下载目录后重新检查，先认领已有文件再补下缺失图片。
- 图片保存：保存当前图片／原图，优先复用缓存，iOS 通过 PhotoKit 保留格式、透明度与动画。
- 分享、历史、可见分组索引、头像上传、操作语义标签等模块的稳定性修复。
- 触感：标签切换、原生栏按钮、菜单与返回补齐震动，选择类轻点走预热的原生通道。
- 隐藏栏目入口：底栏隐藏的栏目在 iOS 27.1 原生导航与旧版玻璃顶栏中都按实际设置显示入口（1 项直接打开，多项弹出选择面板）。

## 更新记录

### 2026-12-01：v1.12.0，网络直连、账号全资产与配额、规则与批量收藏、画廊血缘统计、双渠道更新与下载卡死修复

Tag：`v1.12.0`（[Release](https://github.com/boitar/eros_fe/releases/tag/v1.12.0)）。

- **网络直连与凭证隔离（[#13](https://github.com/boitar/eros_fe/pull/13)、[#24](https://github.com/boitar/eros_fe/pull/24)）：** 替代旧版「域名前置」并保留完整 HTTPS 证书校验，在 **设置 › 高级 › 网络直连** 新增标准连接（默认对代理零侵入）、增强连接与兼容模式，附代理冲突检测、DoH 同步测速与 4 节点诊断；GitHub 更新请求改用无 Cookie 独立客户端并加固跨站重定向与缓存凭证边界。
- **账号全资产、图片配额与每日登录奖励（[#22](https://github.com/boitar/eros_fe/pull/22)、[#21](https://github.com/boitar/eros_fe/pull/21)）：** 账号页新增 GP / Credits / Hath 三币余额、管理权重与一键三路刷新并同步点亮图片限额弹层；重设计三态图片配额（准确区分账户额度、IP 不受限与 IP 高清受限）及深色可滚动阅读器 509 重载；新增「Dawn of a New Day」每日登录奖励自动领取、设置页签到状态胶囊与统一顶部横幅队列。
- **规则收藏、批量管理、备注与收藏内检索（[#16](https://github.com/boitar/eros_fe/pull/16)、[#15](https://github.com/boitar/eros_fe/pull/15)）：** 新增按标签与 10 类画廊分类自动分流的「收藏规则」、原位抬起的灵动岛卡片长按菜单、双列收藏夹选择器与详情页分类气泡；新增收藏多选/滑选批量移动（可撤销）与移出、卡片与详情页备注编辑、分段范围检索（全部/标题/标签/备注）高亮与 iPhone Duo 双栏预览。
- **画廊信息页、按需统计与版本血缘重设计（[#14](https://github.com/boitar/eros_fe/pull/14)、[#19](https://github.com/boitar/eros_fe/pull/19)）：** 重构画廊元数据页微光立体卡片并在底部新增按需加载的画廊统计（四周期榜单与交互柱状图）；升级版本血缘总览弹层、已下载新版本角点与差异后缀高亮，优化下载页更新条与增量更新弹层，修复筛选态误删并完善折叠屏竖向/水平折痕避让。
- **下载卡死修复、双渠道更新与交互打磨（[#23](https://github.com/boitar/eros_fe/pull/23)、[#24](https://github.com/boitar/eros_fe/pull/24)、[#25](https://github.com/boitar/eros_fe/pull/25)、[#20](https://github.com/boitar/eros_fe/pull/20)、[#27](https://github.com/boitar/eros_fe/pull/27)）：** 修复 Dio 超时单位放大 1000 倍导致的 0 B/s 卡死，重构 H@H 换节点、单图错误隔离与 3 轮自动补下；重构关于页与 Stable/Nightly 双渠道更新检测；新增手动重载论坛头像（支持 CF 重试）与零闪烁头像固定缓存；修复 iOS 首页顶部签到/登录态/更新浮条的原生分组栏异常遮罩、导航栏穿模与玻璃外阴影问题；提升 Android / macOS / Windows 玻璃弹窗可读性并支持降低透明度/高对比度不透明回退；CI 支持按 Git Tag 动态注入四端版本号（[#17](https://github.com/boitar/eros_fe/pull/17)、[#18](https://github.com/boitar/eros_fe/pull/18)）。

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

- **整个 UI 重构，适配 Android 与桌面端。** 液态玻璃组件接入 Android、macOS、Windows，macOS 26+ 使用 AppKit 原生玻璃，详见上方「Android 与桌面端」。
- **桌面端：** 侧边栏导航、卡片悬停与右键操作、键盘快捷键、设置双栏、桌面阅读器。
- **Android：** 玻璃版首页搜索胶囊、大屏导航轨、实色 Material 3 版本、玻璃阅读器与新版设置。
- **顶栏模糊（[#1](https://github.com/boitar/eros_fe/issues/1)）：** 列表静止时首项不再被液态玻璃模糊遮挡，内容滚入栏下后才出现软边（iOS、iPadOS、Android）；macOS 标题栏不再单独留出一条白色。
- **安装包：** iOS（无签名 IPA）、Android（arm64-v8a、armeabi-v7a、x86_64 分架构包与通用包）、macOS（DMG）；Windows 稍后提供。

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

本 fork 的安装包发布在 [Releases](https://github.com/boitar/eros_fe/releases/latest)。

- **Android：** 按设备架构选择 APK（大多数手机选 `arm64-v8a`），不确定时选通用包（universal）。
- **macOS：** 打开 DMG，把 Eros-FE 拖到「应用程序」。应用为 ad hoc 签名，首次打开可能需要右键 › 打开。
- **Windows：** 尚未发布，预计过几天提供。

### iOS

无签名 IPA：arm64，主应用无签名，Bundle ID `cn.honjow.fehv`，最低 iOS 15.6。

1. 从 [Releases](https://github.com/boitar/eros_fe/releases/latest) 下载最新的 `Eros-FE_*-unsigned_*.ipa`。
2. 使用 [AltStore](https://altstore.io) 等工具自行签名后安装。与已装应用同一 Bundle ID 时会覆盖，切换前请先备份应用数据。

上游构建见 [erosTeam/eros_fe Releases](https://github.com/erosTeam/eros_fe/releases/latest) 或 [AltStore.json](https://config-feh.vercel.app/AltStore.json)，不包含本 fork 的增强。

## 功能

- [x] 热门、关注、主页、收藏
- [x] 自定义分组，组合多种条件，分组独立样式
- [x] 列表、瀑布流、网格等视图切换
- [x] 浅色／深色模式
- [x] 画廊信息查看与图片浏览，自动翻页
- [x] 里站表站切换
- [x] 搜索、高级搜索、以图搜图
- [x] 标签翻译，自动匹配标签搜索
- [x] 用户登录，生物认证锁定
- [x] 发表评论，评论赞踩与翻译，论坛头像与快速回复
- [x] EH 设置与 My Tags 同步，长按标签快速设置
- [x] 下载、原图下载、归档下载，直接阅读已下载内容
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
