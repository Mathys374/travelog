# 旅迹 Travelog · 基础版 0.1.0

一本安静、离线、只属于你的旅行手账。原生的 iPhone SwiftUI App：把旅程、旅行记录、每日行程、预订、备忘和照片收在同一个地方。

设计依据：[travelog-ios-design.md](travelog-ios-design.md)（v1.0）。

> **只有 Windows？不用先买 Mac**
>
> 可以使用 GitHub Actions 的云端 macOS 编译 IPA，再在 Windows 上用 Sideloadly 签名安装。详细步骤见 **[WINDOWS-INSTALL.md](WINDOWS-INSTALL.md)**。有 Mac 时也可以按下方步骤用 Xcode 直装。
>
> 当前工作区是 Windows，没有 Xcode、iOS SDK 和真实 iPhone，因此这里完成的是源码、工程文件、工作流、资源与离线校验，**没有实际执行 `xcodebuild`、真机签名或安装**。App 面向 iOS 17.0 及以上；第一次完整 Xcode 编译会在 GitHub 云端或你的 Mac 上发生。

## 已实现的功能

| 模块 | 能做什么 |
| --- | --- |
| **旅程** | 新建、编辑、查看进行中 / 即将出发 / 已结束的旅程；记录目的地、日期、时区、同行人、简介和主题色；进入旅程后分栏查看记录、行程、预订和备忘；删除后可在最近删除中恢复。 |
| **记录** | 写图文旅行记录，设置发生日期、发生时区、地点、关联旅程、心情、标签、收藏；最多添加 9 张照片；列表支持全部 / 已关联旅程 / 未归类 / 收藏筛选。 |
| **行程** | 按天查看旅行安排；支持交通、住宿、餐饮、活动、备注等类型；可设全天或起止时间、地点、备注；同一天按时间排序。 |
| **预订** | 航班、火车、住宿、租车、餐厅、门票等预订；记录确认号、供应商、起止时间与各自时区、地点、备注；支持有效 / 已取消；列表默认隐藏确认号，详情里可查看。 |
| **备忘** | 待办清单和笔记；清单可逐项勾选、查看完成进度；支持置顶、归档，以及查看全部备忘。 |
| **足迹** | 统计目的地、旅行天数、记录数、照片数；汇总去过的地点；按年份筛选旅程档案。 |
| **搜索** | 一个搜索框同时查旅程、记录、行程、预订和备忘，匹配目的地、标签、地点、正文、备忘条目、确认号等字段。 |
| **未归类** | 没选旅程的记录和备忘集中在「未归类」，之后可随时归入某个旅程。 |
| **最近删除** | 软删除的旅程、记录、行程、预订和备忘保留 30 天，可恢复或彻底删除；过期项目会被清理。 |
| **备份与恢复** | 导出一个自包含的 JSON 备份（文字 + 内嵌照片）；从文件 App 选择备份并合并导入；合并只新增或更新较新的数据，不清空本机已有内容。 |
| **个性化与示例** | 跟随系统 / 浅色 / 深色外观、触感反馈开关；一键载入三段随今天日期生成的示例旅程；清空本机全部数据。 |

整个 App **不需要账号、没有第三方依赖、不发起网络请求**。界面为简体中文。

## 在 iPhone 上运行

### 方案一：只用 Windows（GitHub Actions + Sideloadly）

工程已经带有 `.github/workflows/build-unsigned-ipa.yml`：把源码推送到 GitHub 后，云端的 macOS 运行器会用 Xcode 编译并输出未签名 IPA；然后在 Windows 上用 Sideloadly 以免费 Apple ID 签名并通过 USB 安装到 iPhone（签名通常 7 天后续签）。

完整操作、下载地址和常见问题：**[WINDOWS-INSTALL.md](WINDOWS-INSTALL.md)**。Apple ID 只在你自己电脑的 Sideloadly 里输入，不会进入 GitHub 或源码。

### 方案二：有 Mac 时用 Xcode 安装

#### 需要准备

- 一台 Mac，安装 **Xcode 15 或更新版本**（建议使用当前最新的正式版 Xcode；需要包含 iOS 17 或更新 SDK）。
- 你的 iPhone，系统为 **iOS 17.0 或更高版本**。
- 一个 Apple ID（免费个人团队也可以用于本机自用）。
- USB 数据线（首次安装最稳妥），或同一局域网下的无线调试。

#### 步骤

1. **把整个 `Tozxy` 文件夹复制到 Mac**：至少保留 `Travelog/`、`Travelog.xcodeproj/` 和 `README.md` 在同一目录；`.tools/` 是开发辅助脚本，构建时不需要。
2. 在 Mac 上双击 **`Travelog.xcodeproj`**，等待 Xcode 加载工程。不要只单独打开某一个 `.swift` 文件。
3. 在 Xcode 左侧 Project navigator 选择 **Travelog** 工程 → TARGETS 下的 **Travelog** → **Signing & Capabilities**：
   - 勾选 **Automatically manage signing**。
   - **Team** 选择你的个人团队（Personal Team）或已加入的开发者团队；如果没有列出 Apple ID，点 `Add Account…` 登录。
   - 若提示 Bundle Identifier 不可用，把 **Bundle Identifier** 从 `com.tozxy.travelog` 改成你自己唯一的值，例如 `com.yourname.travelog`（无需改源码）。
   - 确认 **iOS Deployment Target** 为 17.0（工程里已设置）。
4. **在 iPhone 打开开发者模式**：连接 Mac 后，在 iPhone 的 **设置 → 隐私与安全性 → 开发者模式** 打开并重启（iOS 16 及以上需要）。首次连接时在 iPhone 上点「信任此电脑」并输入锁屏密码。
5. 在 Xcode 顶部工具栏的 **运行目标** 中选择你的实体 iPhone（不是模拟器），点击 **Run ▶**（`⌘R`）。首次构建和安装可能需要几分钟；完成后手机会自动打开「旅迹」。
6. **首次启动若提示「未受信任的开发者」**：在 iPhone 的 **设置 → 通用 → VPN 与设备管理** 中找到对应的 Developer App 证书并点「信任」。然后再次打开 App。
7. 想快速看看效果：进 App 后点 **更多 → 载入示例旅程**；也可以直接在「旅程」或「记录」右上角点 `+` 新建。

> **免费 Apple ID 的限制**：用个人免费团队安装的 App 通常需要在 7 天后通过 Xcode 重新运行以续期；卸载 App 会清除其中的本机数据，续期或重装前请先在 App 内「导出备份」。加入 Apple Developer Program 的付费团队可获得更长的签名有效期。

#### 如果 Xcode 报错

- 提示 *Signing for "Travelog" requires a development team*：回到第 3 步选择 Team。
- 提示 *Failed to register a bundle identifier*：按第 3 步把 Bundle Identifier 改为自己的唯一值。
- 运行目标里看不到手机：确认手机已解锁、数据线可传数据、已信任电脑、开发者模式已开启；也可以尝试同一 Wi-Fi 下配对，或在 Xcode 的 **Window → Devices and Simulators** 中确认设备在线。
- 如果 Xcode 15 以下或没有 iOS 17 SDK：升级 Xcode；本工程的最低部署目标为 iOS 17.0。
- 源码自身存在只在完整编译器里才能暴露的问题？本环境已做多轮只读审查与 tree-sitter 语法检查，但无法 100% 替代 Xcode 类型检查。若出现红色编译错误，把完整错误信息保留下来即可继续修。

## 数据、隐私与恢复规则

- **保存位置**：`Application Support/Travelog/travelog.json` 与 `Application Support/Travelog/Images/`，都在本机应用沙盒里。没有 iCloud 同步、账号或后端，也不会上传任何内容。
- **照片**：只处理你在系统照片选择器中明确选中的图片。导入时最长边压到 2560 px、转为 JPEG，并移除 EXIF 元数据；每篇记录最多 9 张。照片文件放在应用专属目录中。
- **软删除**：旅程、记录、行程、预订和备忘都支持最近删除，保留 30 天。删除整段旅程时，它下面的内容会一起隐藏；恢复旅程后一并找回。
- **清空数据**：不可撤销，也会清掉最近删除与照片；操作前会再次确认，建议先导出备份。
- **备份**：导出的是可读的 JSON（照片以 Base64 内嵌），**没有加密**，请自己妥善保存。导出时会核对每张被引用的照片；若照片文件缺失或不可读，会中止导出并提示，而不是生成一份缺失照片的备份。
- **导入**：只做加法——新增本机没有的内容，或用备份中较新的版本更新已有内容；不会清空本机较新的内容。遇到同一条记录同时存在于两边且时间相同的情况，以现有内容为准。
- **卸载 App 或将 App 从 iPhone 删除** 会移除它的沙盒数据；保留数据请使用 App 内备份。

## 工程结构

```text
Travelog.xcodeproj/            可直接用 Xcode 打开的工程（含共享 Travelog scheme）
.github/workflows/              GitHub Actions：云端 macOS 编译并上传未签名 IPA
Travelog/
  App/                         TravelogApp.swift、RootView.swift（4 个主标签）
  Models/                      LocalDate.swift、Models.swift（领域模型）
  Store/                       AppStore.swift、ImageStore.swift、Backup.swift、SampleData.swift
  DesignSystem/                Theme.swift、Components.swift
  Features/
    Trips/                     旅程首页、旅程详情、旅程编辑
    Journal/                   记录列表、详情、编辑器、未归类
    Itinerary/                 行程列表与编辑
    Reservations/              预订列表与编辑
    Memos/                     备忘列表、详情、编辑、全部备忘
    Footprints/                足迹统计
    Search/                    全局搜索
    More/                      更多设置、回收站
  Assets.xcassets/             AppIcon（1024×1024 MRI 风格山日步道插画）与 AccentColor
  Info.plist                  不使用手写文件：由 Xcode 的 GENERATE_INFOPLIST_FILE 自动生成
travelog-ios-design.md         设计文档
WINDOWS-INSTALL.md             只用 Windows 的云构建、Sideloadly 签名与续签指南
.gitignore                     不把本地 .tools、dist 和 Xcode 用户状态推到 GitHub
.tools/                        本机辅助脚本（生成工程 / 图标、语法与工程结构检查）
```

技术要点：

- SwiftUI + Foundation + PhotosUI + UIKit（仅用于颜色、图片处理和触感反馈），无 Swift Package、CocoaPods 或其他第三方依赖。
- 单一 App target，`PRODUCT_BUNDLE_IDENTIFIER = com.tozxy.travelog`，`MARKETING_VERSION = 0.1.0`，`IPHONEOS_DEPLOYMENT_TARGET = 17.0`，`TARGETED_DEVICE_FAMILY = 1`（iPhone），`SWIFT_VERSION = 5.0`，仅竖屏。
- 数据保存：`AppData`（`schemaVersion = 1`）编码成 JSON；日期与时间戳使用 ISO 8601；照片存独立文件，模型只保存 UUID。
- 状态管理：单个 `AppStore: ObservableObject` 通过 `.environmentObject` 注入；每次修改立即持久化并清理孤立照片。
- 界面基于 SF Symbols 和系统字体，无网络图片、无外部字体。

## 已做的校验（以及没有做的）

已完成的离线校验位于 `.tools/`：

- `check_swift_syntax.py`：用 tree-sitter-swift 解析全部 Swift 文件，结果为 **21 个 Swift 文件、0 个语法错误 / 缺失节点**。
- `validate_project.py`：解析 `project.pbxproj`，确认 Sources 阶段的 21 个源文件与 `Travelog/` 磁盘文件一致、Assets.xcassets 在 Resources 阶段、Debug/Release 配置齐全、最低版本 17.0、Bundle ID / 产品名 / 支持的平台正确、App 图标为 1024×1024 RGB PNG。
- `validate_workflow.py`：校验 GitHub Actions 工作流的 YAML、触发条件、无签名编译参数、Payload → IPA 打包步骤及 Artifacts 上传配置。
- `make_app_icon.py`、`generate_xcodeproj.py`：资源与工程文件可复现生成。

这些是**结构、语法和静态审查**，不是 iOS 编译或真机测试。当前环境未执行：`xcodebuild`、Xcode 类型检查、模拟器运行、真机安装、UI 自动化或 XCTest。GitHub Actions 工作流同样尚未在云端实际运行；如果首次构建失败，下载其 `xcodebuild-log` 工件里的 `xcodebuild.log` 即可定位。首次跑通后，建议逐步验证：新建旅程 → 添加记录与照片 → 强制退出重开确认数据还在 → 导出再导入备份 → 删除并恢复。

### 给后续开发者

- 在 Mac 的 Xcode 里直接添加/删除源文件即可。`.tools/generate_xcodeproj.py` 是为没有 Xcode 的环境准备的生成器，**重跑它会重写工程文件并覆盖你后来在 Xcode 里设置的 Team、Bundle Identifier 等签名设置**；如在 Mac 上已手工配置签名，不要再运行它。
- `.tools/pydeps` 中的 Python 包是 Windows 环境下安装的辅助依赖；在 Mac 上只需 Xcode，不需要安装这些包。
- 当前版本刻意保持基础：没有 iCloud 同步、多设备协作、真实地图与导航、系统通知/提醒、PDF 导出、小组件、iPad 布局或账号系统。

## 版本

`0.1.0 (1)` · 基础功能版 · 2026-12-21
