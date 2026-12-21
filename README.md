# 旅迹 Travelog · 基础版 0.3.1

一本安静、只属于你的旅行手账。原生的 iPhone SwiftUI App：把旅程、旅行记录、每日行程、预订、备忘和照片收在同一个地方，也能把想去和去过的地方放到地图上。

设计依据：[travelog-ios-design.md](travelog-ios-design.md)（v1.0）。

> **只有 Windows？不用先买 Mac**
>
> 可以使用 GitHub Actions 的云端 macOS 编译 IPA，再在 Windows 上用 Sideloadly 签名安装。详细步骤见 **[WINDOWS-INSTALL.md](WINDOWS-INSTALL.md)**。有 Mac 时也可以按下方步骤用 Xcode 直装。
>
> 当前工作区是 Windows，没有 Xcode、iOS SDK 和真实 iPhone，因此本机完成的是源码、工程文件、工作流、资源与离线校验，**本机不能执行 `xcodebuild`、真机签名或安装**。App 面向 iOS 17.0 及以上。最新 0.3.1 (4) 的未签名 arm64 IPA 已由 GitHub Actions 的 macOS 15 Intel 运行器 + Xcode 16.4（iPhoneOS 18.5 SDK）编译成功：[run #8](https://github.com/Mathys374/travelog/actions/runs/50866755705)，提交 `f4a7782`。生成的 `dist\Travelog-0.3.1-unsigned.ipa` 已解包核对版本与架构，仍需在 Windows 上用 Sideloadly 签名安装。文字、照片、备份功能仍完全在本机处理；地图相关的在线说明见下方「数据、隐私与恢复规则」。

## 已实现的功能

| 模块 | 能做什么 |
| --- | --- |
| **旅程** | 新建、编辑、查看进行中 / 即将出发 / 已结束的旅程；记录目的地、日期、时区、同行人、简介和主题色，可选填目的地地图位置；进入旅程后分栏查看记录、行程、预订和备忘；删除后可在最近删除中恢复。 |
| **记录** | 写图文旅行记录，设置发生日期、发生时区、地点（可选地图位置）、关联旅程、心情、标签、收藏；最多添加 9 张照片；列表支持全部 / 已关联旅程 / 未归类 / 收藏筛选。 |
| **行程** | 按天查看旅行安排；支持交通、住宿、餐饮、活动、备注等类型；可设全天或起止时间、地点（可选地图位置）、备注；同一天按时间排序。 |
| **预订** | 航班、火车、住宿、租车、餐厅、门票等预订；记录确认号、供应商、起止时间与各自时区、地点（可选地图位置）、备注；支持有效 / 已取消；列表默认隐藏确认号，详情里可查看。 |
| **备忘** | 待办清单和笔记；清单可逐项勾选、查看完成进度；支持置顶、归档，以及查看全部备忘。 |
| **地图选点** | 旅程目的地、记录、行程、预订都可以关联一个可选的 Apple 地图位置：搜索地点、点按地图选点或使用当前位置；点选后可自动识别名称和地址，也可手动编辑，或随时清除。不选地图位置时，仍可只填写手写地点文字。 |
| **旅程地图** | 在旅程详情打开该旅程的地图，把目的地、记录、行程和预订中的有效坐标聚在一起；可按地点类型筛选，点按标记查看详情卡，再跳到对应记录或交给系统「地图」App 打开。 |
| **足迹** | 统计目的地、旅行天数、记录数、照片数；汇总去过的地点；按年份查看旅程档案，并打开足迹地图按年份和地点类型筛选所有旅程及未归类记录中的足迹。 |
| **搜索** | 一个搜索框同时查旅程、记录、行程、预订和备忘，匹配目的地、标签、地点、正文、备忘条目、确认号等字段。 |
| **未归类** | 没选旅程的记录和备忘集中在「未归类」，之后可随时归入某个旅程。 |
| **最近删除** | 软删除的旅程、记录、行程、预订和备忘保留 30 天，可恢复或彻底删除；过期项目会被清理。 |
| **备份与恢复** | 导出一个自包含的 JSON 备份（文字 + 坐标 + 内嵌照片）；从文件 App 选择备份并合并导入；合并只新增或更新较新的数据，不清空本机已有内容。0.2.0 仍可读取 0.1.0 的旧备份。 |
| **本地提醒与通知设置** | 为行程、预订和备忘添加一次性的本地通知；支持固定日期、预订/行程开始前若干分钟、预订/行程开始日前某一当地时刻、旅程开始或结束前后若干天的指定时刻。在「我的 → 通知与提醒」查看系统权限、已安排数量和待安排原因；点通知可跳到对应内容。 |
| **个性化与示例** | 跟随系统 / 浅色 / 深色外观、触感反馈开关；一键载入三段随今天日期生成的示例旅程；清空本机全部数据。 |

整个 App **不需要账号、没有第三方依赖或自建后端**。界面为简体中文。

### 0.3.0 的本地提醒

- **覆盖三类内容**：行程、预订和备忘编辑器与详情页都可以新增、修改、启用/停用、删除提醒；每条提醒显示规则、目标时区的通知时间，以及「已安排 / 待安排 / 已过期 / 通知已关闭 / 规则无效 / 目标失效」等状态。可在旅程详情的「通知与提醒」卡片或「我的 → 通知与提醒」集中查看。
- **时区感知**：固定日期按所选时区保存绝对时刻；「预订开始前」和「行程开始前」按实际开始时刻精确减分钟；日历型规则以预订/行程/旅程的当地开始日期减天数，再用所选时区的时钟时刻触发。修改开始时间、时区或日期后，保存数据会重新计算并同步通知。
- **只在本机安排**：通知由 iOS `UNUserNotificationCenter` 排程，不经过服务器。iOS 限制每个 App 最多保留 64 条待发本地通知；App 使用其中最多 60 条，优先安排更早的已启用且有效的提醒，其余明确显示为待安排，不会静默丢弃规则。先删除已删除/已关闭的旧排程，再添加当前有效项。
- **先说明、再请求权限**：第一次启用提醒时，App 先显示自己的用途说明，只有点按继续才会弹出系统通知权限请求。拒绝授权不妨碍保存旅程数据或提醒草稿；设置页会显示权限状态并提供前往系统设置的方式。App 在前台时仍然显示横幅并播放提示音，点按通知可跳到对应预订、行程、备忘，或回到提醒设置查看说明。
- **不泄露敏感内容**：通知标题仅显示旅程/目标标题，正文只包含经过长度限制的时间、地点摘要。确认号、备忘正文、清单内容、照片文件名等不会写进通知。若目标已删除、归档、完成、取消，或提醒已过期，不会继续安排；陈旧通知会被移除。旅程本地的日期、时区和分钟/天数规则均有范围检查，无效规则会保留并标注，而不是阻塞保存。
- **升级与备份**：数据结构从 v2 升到 v3，只新增可选的 `reminders`；旧数据的提醒数组默认为空。升级前会保留恢复副本，失败时沿用 0.2.0 的数据保护机制。备份会包含提醒，旧版 v1/v2 备份仍可导入；恢复已取消或已归档的目标不会错误地重新安排通知。

### 0.3.1 的提醒弹层修复

- **修复「添加提醒」弹层立即消失**：行程、预订、备忘的编辑页和详情页把提醒编辑弹层的宿主（presenter）从 `Form`/`ScrollView` 内的 Section 提升到页面稳定根视图。修改提醒、切换启用、保存后返回或取消编辑时，不再因为内部视图重算而把正在展示的弹层一起销毁。提醒规则、通知安排和本地数据结构（仍为 v3）没有改变；升级不会清空旅程、手记、预订、备忘或已有提醒。
- **覆盖入口**：新建或编辑行程、预订、备忘时点「添加提醒」/点已有提醒；在详情页的提醒卡点添加、编辑或切换启用。首次开启仍未决定的通知权限仍按原有流程先说明、再请求。

### 0.2.0 的地图与弹窗修复

- **关联地图**：使用 Apple 系统地图（MapKit）和 Core Location，不申请第三方地图 Key。第一次打开地图、搜索或反查地点名称、点「使用当前位置」时才使用网络或请求定位权限；定位权限只在主动点该按钮时请求，直接搜索或点地图不需要定位权限。没有网络时仍然可以手动输入地点文字并保存。
- **旅程地图 / 足迹地图**：见上表。地图只显示仍然有效的记录；已删除或仍在「最近删除」中的项目不会出现在地图上。设有年份筛选时，跨年旅程里的每个地点按它自己的当地日期归年，目的地按旅程开始日归年。
- **成功弹窗按钮**：导入备份、恢复/彻底删除、清空数据等操作的结果弹窗，统一交给 `AlertCenter` 排队显示；前一个弹窗的按钮关闭后，下一个才会出现，避免同一视图连续切换弹窗导致按钮点不动。
- **数据保护模式**：如果启动时数据库读取、旧版本迁移或恢复副本写入失败，App 不再显示正常的可写标签页，而是直接进入「数据保护模式」页。在该页中所有新增、修改、删除和照片清理都会被存储层拒绝，成功弹窗不会误报；只有「导入兼容的已校验备份」这一条恢复写入的路径。导入写入失败时会回滚内存中的合并结果和本次新写的照片，并保留原数据库。
- **普通写入失败也不假成功**：每次写盘前保存上一次成功落盘的快照；原子写入失败时恢复快照。编辑页、恢复/彻底删除、清空和载入示例都会检查写入结果，失败时保留编辑草稿、不关闭页面、不切换已提交的照片，也不会弹出成功提示；编辑页在自身的「还不能保存」弹窗里说明失败原因（取走该错误，避免与全局提示重复），其他操作由全局「保存遇到问题」提示说明。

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

- **保存位置**：`Application Support/Travelog/travelog.json` 与 `Application Support/Travelog/Images/`，都在本机应用沙盒里。没有 iCloud 同步、账号或自建后端；文字、照片和备份不会上传给项目作者（地图请求见下条）。
- **照片**：只处理你在系统照片选择器中明确选中的图片。导入时最长边压到 2560 px、转为 JPEG，并移除 EXIF 元数据；每篇记录最多 9 张。照片文件放在应用专属目录中。
- **地图位置**：关联的地点保存为 `PlaceLocation`（名称、地址、经纬度），跟随所属记录导出到备份。地图、地点搜索与地址反查由 Apple 的 MapKit / Core Location 提供；使用这些功能时，地图瓦片、查询词、坐标或定位会按系统机制发送给 Apple。旅程正文、照片和备份不会因此上传给项目作者。点按「Apple 地图」会把该坐标交给系统「地图」App；App 自身不包含逐向导航，也没有离线地图。
- **旧数据迁移与保护**：当前数据结构版本为 `schemaVersion = 3`。首次读取旧版数据库时，会先在应用数据目录保留对应版本前缀的 `travelog.pre-v<旧版本>-<时间>.json` 恢复副本，再迁移并写回；若副本或写入失败，会进入「数据保护模式」并保留原文件且不清理照片，不会覆盖或清理无法读取、版本不支持的数据库。保护模式下不显示常规标签页，只能在启动时的「数据保护模式」页导入兼容备份（且必须先有一份已校验的原文件恢复副本才会允许覆盖）；也可以先释放存储空间，再完全关闭并重新打开 App 让它重试读取。
- **软删除**：旅程、记录、行程、预订和备忘都支持最近删除，保留 30 天。删除整段旅程时，它下面的内容会一起隐藏；恢复旅程后一并找回。
- **本地通知**：提醒是设备上的一次性本地通知，不是服务器推送，也不提供后台定时同步。当规则因数据修改而改变、通知权限被撤销后又恢复，App 会在下次数据刷新、设置刷新或回到前台时核对排程。iOS 的专注模式、通知摘要、声音设置以及用户手动拒绝权限由系统管理，App 不能绕过；通知实际送达还以设备开启且未完全退出 App 的相关系统行为为准。
- **清空数据**：不可撤销，也会清掉最近删除与照片；操作前会再次确认，建议先导出备份。
- **备份**：导出的是可读的 JSON（照片以 Base64 内嵌），**没有加密**，请自己妥善保存。导出时会核对每张被引用的照片；若照片文件缺失或不可读，会中止导出并提示，而不是生成一份缺失照片的备份。
- **导入**：只做加法——新增本机没有的内容，或用备份中较新的版本更新已有内容；不会清空本机较新的内容。遇到同一条记录同时存在于两边且时间相同的情况，以现有内容为准。导入 0.1.0 的旧备份时，即使旧版本较新，也不会用它缺少坐标的副本擦掉本机已有的地图位置。导入确认后会先规范化并写入数据库；若写入失败，App 会回滚本次合并、删除本次新写且未被引用的照片，并提示导入失败，不会给出成功弹窗。
- **卸载 App 或将 App 从 iPhone 删除** 会移除它的沙盒数据；保留数据请使用 App 内备份。

## 工程结构

```text
Travelog.xcodeproj/            可直接用 Xcode 打开的工程（含共享 Travelog scheme）
.github/workflows/              GitHub Actions：云端 macOS 编译并上传未签名 IPA
Travelog/
  App/                         TravelogApp.swift、RootView.swift（4 个主标签）、AppDelegate.swift（通知前台展示与点按路由）
  Store/                       AppStore.swift、ImageStore.swift、Backup.swift、SampleData.swift、ReminderCoordinator.swift
  DesignSystem/                Theme.swift、Components.swift、AlertCenter.swift（弹窗排队）
  Models/                      LocalDate.swift、Models.swift、PlaceLocation.swift、Reminders.swift、ReminderEngine.swift
  Features/
    Trips/                     旅程首页、旅程详情、旅程编辑
    Journal/                   记录列表、详情、编辑器、未归类
    Itinerary/                 行程列表与编辑
    Reservations/              预订列表与编辑
    Memos/                     备忘列表、详情、编辑、全部备忘
    Footprints/                足迹统计
    Search/                    全局搜索
    More/                      更多设置、回收站、数据保护模式页面
    Reminders/                 提醒规则编辑、详情提醒卡、通知设置与通知深链
    Map/                       地图选点、地点详情卡、旅程地图与足迹地图
  Assets.xcassets/             AppIcon（1024×1024 MRI 风格山日步道插画）与 AccentColor
  Info.plist                  不使用手写文件：由 Xcode 的 GENERATE_INFOPLIST_FILE 自动生成
travelog-ios-design.md         设计文档
WINDOWS-INSTALL.md             只用 Windows 的云构建、Sideloadly 签名与续签指南
.gitignore                     不把本地 .tools、dist 和 Xcode 用户状态推到 GitHub
.tools/                        本机辅助脚本（生成工程 / 图标、语法与工程结构检查）
```

技术要点：

- SwiftUI + Foundation + PhotosUI + UIKit（颜色、图片处理、触感反馈与 `UIApplicationDelegate`）+ UserNotifications + MapKit + Core Location，无 Swift Package、CocoaPods 或其他第三方依赖，也无需地图 API Key。
- 单一 App target，`PRODUCT_BUNDLE_IDENTIFIER = com.tozxy.travelog`，`MARKETING_VERSION = 0.3.1`，`CURRENT_PROJECT_VERSION = 4`，`IPHONEOS_DEPLOYMENT_TARGET = 17.0`，`TARGETED_DEVICE_FAMILY = 1`（iPhone），`SWIFT_VERSION = 5.0`，仅竖屏；Info.plist 自动生成，并带有仅在点「使用当前位置」时使用的 `NSLocationWhenInUseUsageDescription` 文案。通知权限使用系统弹窗，无需额外的 Info.plist 声明。
- 数据保存：`AppData`（`schemaVersion = 3`）编码成 JSON；日期与时间戳使用 ISO 8601；照片存独立文件，模型只保存 UUID。可选的 `placeLocation` 与 `reminders` 缺失时旧 JSON 仍可解码。
- 状态管理：单个 `AppStore: ObservableObject` 通过 `.environmentObject` 注入；每次修改立即持久化，写盘失败会回到上次成功保存的快照，且仅在写入成功后才清理孤立照片。示例数据会先批量修改内存、最后一次写盘；只读保护模式会拒绝所有写入，并由 `RootView` 切换到专用的 `DataRecoveryView`。
- 界面基于 SF Symbols 和系统字体，无外部字体或自建网络图片；地图瓦片由系统 MapKit 加载。

## 已做的校验（以及没有做的）

已完成的离线校验位于 `.tools/`：

- `check_swift_syntax.py`：用 tree-sitter-swift 解析全部 Swift 文件，结果为 **33 个 Swift 文件、0 个语法错误 / 缺失节点**。
- `validate_project.py`：以 UTF-8 解析 `project.pbxproj`，确认 Sources 阶段的 33 个源文件与 `Travelog/` 磁盘文件一致、Assets.xcassets 在 Resources 阶段、Debug/Release 配置齐全、最低版本 17.0、Bundle ID / 产品名 / 支持的平台正确、App 图标为 1024×1024 RGB PNG。
- `validate_workflow.py`：校验 GitHub Actions 工作流的 YAML、触发条件、无签名编译参数、Payload → IPA 打包步骤及 Artifacts 上传配置。
- `make_app_icon.py`、`generate_xcodeproj.py`：资源与工程文件可复现生成。

这些是**结构、语法和静态审查**，不是完整的 iOS 编译或真机测试。0.2.0 的 GitHub Actions 云端编译已在 Xcode 26.6 上解决 3 个 Swift 类型错误（提交 `3a7a7cb`），并在 [run #4](https://github.com/Mathys374/travelog/actions/runs/50851079552) 成功生成未签名 IPA。0.3.0 的云端构建也已完成：在 macOS 15 Intel 运行器、Xcode 16.4 / iPhoneOS 18.5 SDK 下，首次编译指出 [ReminderViews.swift](Travelog/Features/Reminders/ReminderViews.swift) 的 `Section` 标题与底部说明组合写法存在类型错误，改成 `header` / `footer` builder 后在 [run #50862993102](https://github.com/Mathys374/travelog/actions/runs/50862993102) 得到 `** BUILD SUCCEEDED **`。0.3.1 (4) 的弹层宿主修复已在 [run #8](https://github.com/Mathys374/travelog/actions/runs/50866755705)（提交 `f4a7782`）再次通过云端编译，得到 `** BUILD SUCCEEDED **`。已解包检查本次下载的未签名 IPA：ZIP 完整，Mach-O 为 arm64，Bundle ID `com.tozxy.travelog`、版本 `0.3.1 (4)`、最低系统 iOS 17.0，不含内嵌描述文件或代码签名；SHA-256 为 `e74a47ea1abba9884d9fec7119b62f9daba156a3483ae00b42cfbbe29f5d114f`。当前仍未完成：真机签名安装、真实 iPhone 运行、模拟器运行、UI 自动化或 XCTest。建议在真机逐步验证：新建旅程 → 添加记录与照片 → 强制退出重开确认数据还在 → 导出再导入备份 → 删除并恢复；提醒部分再验证：在行程、预订、备忘的新建/编辑页和详情页添加、修改、启用/停用、保存、取消提醒后弹层正常停留与关闭 → 查看预览与设置页状态 → 授权前保存 → 授权/拒绝后的界面 → 修改开始时间后核对提醒时间 → 前台通知与点按跳转 → 重启后查看已安排数量。0.3.1 的弹层修复来自代码定位和云端编译验证；由于没有真机日志，是否完全解决实际点按闪退还以你在 iPhone 上的复测为准。

### 给后续开发者

- 在 Mac 的 Xcode 里直接添加/删除源文件即可。`.tools/generate_xcodeproj.py` 是为没有 Xcode 的环境准备的生成器，**重跑它会重写工程文件并覆盖你后来在 Xcode 里设置的 Team、Bundle Identifier 等签名设置**；如在 Mac 上已手工配置签名，不要再运行它。
- `.tools/pydeps` 中的 Python 包是 Windows 环境下安装的辅助依赖；在 Mac 上只需 Xcode，不需要安装这些包。
- 当前版本刻意保持基础：没有 iCloud 同步、多设备协作、离线地图或逐向导航、重复/云推送提醒、PDF 导出、小组件、iPad 布局或账号系统。

## 版本

`0.3.1 (4)` · 本地提醒版 · 提醒弹层修复 · 2026-12-22
