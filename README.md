# 旅迹 Travelog · 基础版 0.6.3

一本安静、只属于你的旅行手账。原生的 iPhone SwiftUI App：把旅程、旅行记录、每日行程、预订、备忘和照片收在同一个地方，也能把想去和去过的地方放到地图上。0.6.3 继续使用**高德地图 iOS SDK**：旅程地图支持标准、卫星与路况底图，选「全部」或「行程」时，同一天有明确开始时间和有效坐标的行程点会按时间排序，并按所选的驾车、步行、骑行或公共交通方式生成路线轨迹。**0.6.3 (10) 针对真机反馈修复两处：驾车请求改用官方 iOS 驾车指南仍示例的 v1 路线搜索（`AMapDrivingRouteSearchRequest`），公共交通则在底部摘要和「公交线路详情」中展示具体的线路、上下车站、途经站数与步行接续**。0.6.2 的错误说明、诊断和失败降级全部保留，详见下方「0.6.3 的修复与公交线路详情」。

### 0.6.3 的修复与公交线路详情

针对 0.6.2 (9) 的真机反馈：**「现在只有驾车报这个错误，公共交通不显示具体交通线路情况。」** 此时高德底图已经加载，Key 的 1008 鉴权问题也已消失；问题范围缩小到驾车接口与公交结果展示。

- **驾车改走高德 iOS 路线搜索 v1。** 0.6.1/0.6.2 的驾车使用路线规划 2.0 的 `AMapDrivingCalRouteSearchRequest`，经 `aMapDrivingV2RouteSearch` 请求；同一把 Key、同一个真机页面上，步行、骑行和公交的 v1 请求已能返回方案，唯独驾车返回 `1012 / INSUFFICIENT_PRIVILEGES`。0.6.3 参照高德 iOS 驾车官方示例，改为 `AMapDrivingRouteSearchRequest` + `requireExtension = true` + `aMapDrivingRouteSearch`，保留请求超时、旧请求隔离、错误说明和橙虚线降级。这个判断来自真机对照与官方接口示例，仍须安装新包在真机上验证；若仍返回 1012，请照旧点「查看诊断」→「复制诊断信息」，不要用改 Bundle ID 的方式反复重装（它与这次 1012 不同）。
- **公共交通从「只有一条线」升级为可读的方案。** 现在读取高德返回的结构化 `AMapTransit.segments`，而不再只抽取坐标。规划结束后，地图下方先显示高德路线的预计时间与距离，以及最多两段方案摘要（如 `地铁 1 号线 → 地铁 2 号线`、步行方案 / 直达 / 换乘次数，还有返回的步行距离、票价）；点「查看公交线路详情」可展开每一段方案：公交或地铁线路名称、上车站 → 下车站、途经站数、该段距离和用时、步行时长或米数及高德返回的步行指引，出租车或铁路段也会有对应说明。详情不会显示具体列车开行方向、实时到站或发车时刻。若部分路段失败但已有一些成功公交方案，按钮仍可查看已规划部分。
- **范围不变。** 公交详情来自高德返回的方案快照，不是实时到站、实时车辆位置、发车表或导航；耗时、距离、票价以高德返回为准，网络或配额失败时仍显示具体错误并可重试。版本提升到 `0.6.3 (10)`，数据仍为 schema v3，不改你的已存旅程、照片、提醒或备份。构建、IPA 校验与安装方式见下方「已做的校验」和「WINDOWS-INSTALL.md」。

设计依据：[travelog-ios-design.md](travelog-ios-design.md)（v1.0）。

> **只有 Windows？不用先买 Mac**
>
> 可以使用 GitHub Actions 的云端 macOS 编译 IPA，再在 Windows 上用 Sideloadly 签名安装。详细步骤见 **[WINDOWS-INSTALL.md](WINDOWS-INSTALL.md)**。有 Mac 时也可以按下方步骤用 Xcode 直装。
>
> 当前工作区是 Windows，没有 Xcode、iOS SDK 和真实 iPhone，因此本机完成的是源码、工程文件、工作流、资源与离线校验，**本机不能执行 `xcodebuild`、真机签名或安装**。App 面向 iOS 17.0 及以上。0.6.3 (10) 的源码已在云端 [run #18](https://github.com/Mathys374/travelog/actions/runs/51360546437)（提交 `82eeb6f`，job `158679370358`，2026-12-23 22:49–22:58 北京时间）成功完成 CocoaPods 安装、无签名编译、IPA 打包与上传；高德 iOS Key 已存入本仓库的加密 Actions Secret `AMAP_IOS_API_KEY`（不写入源码或 Git 历史），云端运行器在构建时临时注入。请使用本次下载并核验的 **`dist\Travelog-0.6.3-with-key-unsigned.ipa`**；0.6.2 及更早的带 Key / 空 Key 包只保留作历史验证，不再推荐。历史 0.5.0 (6) 的 [run #10](https://github.com/Mathys374/travelog/actions/runs/50875590733)（提交 `4efc8eb`）曾成功，**0.5.0 及更早的旧包不包含高德功能**。新 IPA 仍需在 Windows 上用 Sideloadly 签名安装。文字、照片、备份功能仍完全在本机处理；地图相关的在线说明见下方「数据、隐私与恢复规则」。

## 已实现的功能

| 模块 | 能做什么 |
| --- | --- |
| **旅程** | 新建、编辑、查看进行中 / 即将出发 / 已结束的旅程；记录目的地、日期、时区、同行人、简介和主题色，可选填目的地地图位置；进入旅程后分栏查看记录、行程、预订和备忘；删除后可在最近删除中恢复。 |
| **记录** | 写图文旅行记录，设置发生日期、发生时区、地点（可选地图位置）、关联旅程、心情、标签、收藏；最多添加 9 张照片；列表支持全部 / 已关联旅程 / 未归类 / 收藏筛选。 |
| **行程** | 按天查看旅行安排；支持交通、住宿、餐饮、活动、备注等类型；可设全天或起止时间、地点（可选地图位置）、备注；同一天按时间排序。 |
| **预订** | 航班、火车、住宿、租车、餐厅、门票等预订；记录确认号、供应商、起止时间与各自时区、地点（可选地图位置）、备注；支持有效 / 已取消；列表默认隐藏确认号，详情里可查看。 |
| **备忘** | 待办清单和笔记；清单可逐项勾选、查看完成进度；支持置顶、归档，以及查看全部备忘。 |
| **地图选点** | 旅程目的地、记录、行程、预订都可以关联一个可选的高德地图位置：搜索地点、点按地图选点或使用当前位置；点选后可自动识别名称和地址，也可手动编辑，或随时清除。不选地图位置时，仍可只填写手写地点文字。 |
| **旅程地图** | 在旅程详情打开该旅程的地图，把目的地、记录、行程和预订中的有效坐标聚在一起；可切换并记住标准 / 卫星 / 路况底图，按地点类型筛选，点按标记查看详情卡，再跳到对应记录或在高德地图中打开。选「全部」或「行程」时，同一天有明确开始时间和有效坐标的行程点会按开始时间由早到晚连接，并可按驾车、公共交通、步行或骑行生成高德路线轨迹、合计里程与预计时间；切入其他地点类型时隐藏路线。 |
| **足迹** | 统计目的地、旅行天数、记录数、照片数；汇总去过的地点；按年份查看旅程档案，并打开足迹地图按年份和地点类型筛选所有旅程及未归类记录中的足迹。 |
| **搜索** | 一个搜索框同时查旅程、记录、行程、预订和备忘，匹配目的地、标签、地点、正文、备忘条目、确认号等字段。 |
| **未归类** | 没选旅程的记录和备忘集中在「未归类」，之后可随时归入某个旅程。 |
| **最近删除** | 软删除的旅程、记录、行程、预订和备忘保留 30 天，可恢复或彻底删除；过期项目会被清理。 |
| **备份与恢复** | 导出一个自包含的 JSON 备份（文字 + 坐标 + 内嵌照片）；从文件 App 选择备份并合并导入；合并只新增或更新较新的数据，不清空本机已有内容。0.2.0 仍可读取 0.1.0 的旧备份。 |
| **本地提醒与通知设置** | 为行程、预订和备忘添加一次性的本地通知；支持固定日期、预订/行程开始前若干分钟、预订/行程开始日前某一当地时刻、旅程开始或结束前后若干天的指定时刻。在「我的 → 通知与提醒」查看系统权限、已安排数量和待安排原因；点通知可跳到对应内容。 |
| **个性化与示例** | 跟随系统 / 浅色 / 深色外观、触感反馈开关；一键载入三段随今天日期生成的示例旅程；清空本机全部数据。 |

App 本身**不需要账号、没有自建后端**；文字、照片、备份仍只在本机。0.6.3 的在线地图由高德地图 iOS SDK 提供，构建时通过 CocoaPods 引入 `AMap3DMap-NO-IDFA` 与 `AMapSearch-NO-IDFA`，需要你自己的高德开放平台 Key。界面为简体中文。

### 0.6.2 的路线诊断（历史：0.6.3 已针对驾车与公交反馈继续修复）

从你的真机截图看到，地图本身正常，选择步行后底部返回了 **`INVALID_USER_SCODE`**。高德搜索错误码 `1008`（`INVALID_USER_SCODE`）表示 **Key 与当前 App 的 Bundle ID 绑定不匹配或鉴权未通过**；这属于高德账号侧的 Key 配置问题，不是同一天有多个行程点、时间没有设置或路线解析导致的。仅改 App 代码不能代替控制台中的绑定。请按以下顺序处理：

1. 登录[高德开放平台控制台](https://console.amap.com/dev/key/app)，进入 **应用管理 → 我的应用 → 对应的 Key**。服务平台必须是 **iOS**，Bundle ID 必须与安装包一致：**`com.tozxy.travelog`**。若原本创建的是 Web 服务 / Android / JavaScript Key，请新建正确的 iOS Key；若只是绑定写错，直接改绑该 Key 即可，改绑完成后通常重新打开 App 再试，不需要重新下载 IPA。也可用「路线诊断」页显示的 Key 末四位核对正在使用的是不是控制台里改绑的那个 Key。
2. 用 Sideloadly 签名时保持 Bundle ID 为 `com.tozxy.travelog`（或在 Xcode 中修改工程的 Bundle ID 后，同步在高德为新的 Bundle ID 创建 / 绑定 Key 并重新构建）。不要只改安装包的标识而不改 Key 绑定。
3. 历史版 **0.6.2 (9)** 起会进入旅程 → 地图 → 选「行程」及一种出行方式。若仍失败，底部会显示高德返回的具体错误说明与建议；点「查看诊断」或「查看诊断信息」，再点「复制诊断信息」。诊断包含 App 版本、Bundle ID、高德 Key 末四位、错误码及 SDK 原始信息，不包含完整 Key。若仍显示 `INVALID_USER_SCODE`，请再核对控制台中的 Bundle ID 是否与诊断页显示的 Bundle ID 完全一致。请优先安装上方的 **0.6.3 (10)**。
4. 新版本还把错误分类到更易读的说明：Key 无效 / 过期、无路线权限、配额、超时、网络、无可行路线等。遇到鉴权、权限或配额类错误后，剩余路段直接沿用橙色虚线示意，**不继续对下一段重复发送注定被拒绝的请求**；这与「所有失败都重试」不同，也会减少配额浪费。网络类问题仍可点「重试」。橙虚线只是降级示意，不代表已经成功算出道路轨迹。

界面限制仍然存在：路线只存在当前会话的内存里，不写回行程或备份；路线预览不是逐向导航或实时到站提醒。地图瓦片能加载仅说明地图 Key 至少可用，**并不代表路线 Search 服务也通过鉴权**。没有高德账号或真实设备的环境无法替你验证控制台的 Key 绑定状态。

### 0.6.1 的修复（0.6.0 的高德特性保留）

- **路线规划实际启动并绘制轨迹**：驾车段使用当前搜索 SDK 的 `AMapDrivingCalRouteSearchRequest`，并请求全部路线字段，取回道路/路径折线后按所选出行方式绘制。路线请求增加了独立超时和过期回调保护，避免旧请求覆盖新筛选的结果；路线解析同时兼容 `route` / `path` 等返回形状。公共交通的步行接续、公交/地铁、出租车等路径同样按返回的坐标序列绘制。
- **地点地图按单个地点聚焦**：从旅程目的地、旅行记录、行程、预订或备忘的地点进入地图时，以该地点为中心以适合单点的比例尺显示，不再被一个很大的默认范围缩小。旅程总览/足迹地图仍按多个地点自动取景；没有有效坐标时不强行定位。
- **兼容性**：版本号提升为 `0.6.1 (8)`，数据仍是 schema v3，备份、提醒、照片和旧手账数据无需迁移。修复只涉及地图显示与路线请求，不改变你已保存的行程坐标或笔记。
- **验证范围**：run #16 在 macOS 上通过 CocoaPods 安装、Swift 编译、链接、打包和 Actions Artifacts 上传。由于没有真机环境，以上修复的界面效果及高德实际路线/瓦片返回仍请在你的 iPhone 上联网复测。

### 0.6.0 的高德地图、公共交通与轨迹生成

- **配置 Key（推荐用 GitHub Actions Secret，不要提交真实 Key）**：先在高德开放平台 → 控制台 → 应用管理 → 我的应用 → 添加 Key，选择 iOS 平台并把 Bundle Identifier 设为 `com.tozxy.travelog`。然后在 GitHub 仓库的 **Settings → Secrets and variables → Actions → Repository secrets** 新建名为 `AMAP_IOS_API_KEY` 的 Secret，值填你的 32 位 iOS Key（本公开仓库已配置这个 Secret）。云端工作流的 `Inject AMap iOS key from Actions secret` 步骤只会在临时 macOS 运行器中把它写入 [Travelog/Config/AMapConfiguration.swift](Travelog/Config/AMapConfiguration.swift) 的 `static let apiKey`，该文件在 Git 中始终保持空字符串，工作流日志也不打印 Key 值；缺少 Secret 或格式不符时工作流会明确失败。**不要把 Key 写进工作流、提交到公开仓库或贴到截图/Issue。** 本机 Xcode 临时开发可手动填这个文件，但提交或推送前请清空。如果改了签名 Bundle ID，需要在控制台为对应 Bundle ID 另配 Key。不要填写示例 Key；没有 Key 时本地手账、提醒、备份照常可用，本地构建的地图页会提示尚未配置。
- **底图与地点**：旅程地图、足迹地图、地图选点与地点详情改用 `MAMapView`。可切换并记住标准、卫星和路况底图；地点搜索、逆地理编码/地址反查与定位选点由高德搜索服务提供。没有网络或请求失败时仍可手动输入地点文字保存；高德地图链接用于从地点卡跳到外部地图 App。
- **四种出行方式**：当筛选为「全部」或「行程」，且存在同日至少两个非全天、有明确开始时间和有效坐标的行程点时，按开始时间排序。路线模式可在驾车、公共交通、步行、骑行间切换；各段向高德路线服务请求实际道路/线路几何，再在地图上绘制。公共交通会把起终点城市交给高德公交规划，并组合步行、公交/地铁、出租车等分段坐标。结果只是路线预览，不是逐向导航，也没有实时到站提醒；**没有网络、超出配额、未配置 Key、海外无覆盖或高德无方案的路段会失败**，失败段以橙色虚线直连示降级，不计入道路段数，底部可重试。路线只保留在本次界面的内存中，不写回行程、也不进入备份。
- **隐私与联网**：打开地图、搜索、反查地址、使用当前位置或规划路线时才访问高德服务；使用这些功能会把 Key、查询词或坐标及必要设备/网络信息发送给高德（并受其服务条款、配额和隐私规则约束）。不要在地图查询里填写确认号等敏感信息。App 作者没有自建后端；地图和路线不会上传你的旅程正文、照片或备份。
- **构建与兼容**：`Podfile` 固定高德地图 `AMap3DMap-NO-IDFA 11.3.300` 和搜索 `AMapSearch-NO-IDFA 9.8.1`，云端工作流先执行 `pod install` 再用 `Travelog.xcworkspace` 编译。旧版 Apple MapKit 提供的底图胶囊、道路规划与搜索被高德实现替代；本地数据仍为 `schemaVersion = 3`，不需要迁移或重录，原有提醒、备份和 0.5.0 手账功能保持。0.6.0 的云端验证状态与真机待测项以本文末尾「已做的校验」为准。

> 以下 0.5.0–0.2.0 小节保留各版本的功能与修复记录。其中的 Apple 地图、MapKit、混合底图等是当时版本的实现，0.6.1 起使用高德地图 SDK；当前使用方式、配置和限制以本节上方的「0.6.3 的修复与公交线路详情」「0.6.1 的修复」「0.6.0 的高德地图、公共交通与轨迹生成」、当前功能表以及安装指南为准。

### 0.5.0 的每日道路路线规划（历史记录；已被 0.6.0 高德实现替代）

- **哪些行程点会连线**：只用当前旅程未删除、非全天、有明确开始时间且有有效坐标的行程点。按项目本地日期 `localDay` 分组，组内按开始时刻从早到晚排序（同一时刻按创建时间、ID 稳定排序）；同一天至少要有两个符合条件的地点才请求路线。全天事项、没有具体开始时间、没有坐标、已删除或其他旅程的条目不会连线，单点或跨日不会连线。规则与 0.4.0 一致。
- **按实际道路连接相邻两站**：选「全部」或「行程」且存在符合条件的行程时，App 请求**路线几何**，再按道路的实际折线绘制相邻行程点之间的每一段。线路不再是用直线连接各站的顺序示意；它是道路几何，但**不是逐向导航**，仍请以实时路况、道路标志和地图服务为准。请求只使用当前显示的同日行程点，不把不同日期或不同旅程的点连起来；在「足迹地图」不显示这些连线。0.6.0 已把这里的 Apple MapKit 驾车路线换成高德四种方式。
- **规划状态与行程摘要**：规划期间底部显示进度；全部成功后，路线为带深色描边的亮黄色实线，并显示高德路线耗时与规划段数、里程。里程和预计时间取自各段地图路线结果，只合计成功规划的路线段，不代表实时导航或通行保证。
- **单段失败不会拖垮整天**：任一段无法取得道路路线（例如无网络、服务不可用、坐标无法到达或没有路线结果）时，该段用橙色虚线在两个原始端点之间作直线降级，其他成功的路段仍显示真实道路。底部会说明已规划几段、剩余多少段为降级示意，并提供「重试」；全部失败时也显示原因提示和重试按钮。降级虚线不是道路，不应导航使用。
- **何时重新规划**：行程点坐标、顺序、所属日期或符合条件的点的集合发生变化后，旧路线会立即不再显示，并重新请求路线；切到其他地点类型时隐藏并取消正在进行的规划。在本次打开地图期间，返回相同筛选或重新显示同一条路线可复用已取得的规划结果；重新进入地图后会重新规划。筛选 `全部` 或 `行程`、以及标准 / 卫星 / 混合底图的切换与记忆都保留。
- **联网、隐私与数据兼容**：仅在存在可连线行程且该筛选显示路线时联网；相邻行程点的起终点坐标会交给地图路线服务，需要网络并受其可用性与配额约束。0.6.0 使用高德，需要配置 Key（0.5.0 曾经不需要 Key）。路线、距离和预计时间只在本次界面内存中保存，不写回行程，也不进入备份；不会上传旅程正文、照片或备份给项目作者。数据结构仍为 schema v3，备份格式兼容，升级不会清空原数据。

### 0.4.0 的地图底图与底图记忆

- **底图切换**：旅程地图工具栏的地图菜单可选标准、卫星或混合，当前项带 ✓。选择保存在本机偏好 `travelMapDisplayMode`，切换旅程或重新打开 App 后仍保留；三种底图使用平面 elevation，不改变现有标记、筛选或相机。0.4.0 原有的同日顺序线已在 0.5.0 升级为上述驾车道路规划。
- **筛选联动**：筛选 `全部` 或 `行程` 时显示行程路线，选择其他地点类型时隐藏；路线与底图选择不会改动旅程或行程，也不会新增数据字段。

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

### 0.2.0 的地图与弹窗修复（历史记录）

- **关联地图（0.5.0 及更早的实现）**：当时使用 Apple 系统地图（MapKit）和 Core Location，不申请第三方地图 Key。第一次打开地图、搜索或反查地点名称、点「使用当前位置」时才使用网络或请求定位权限；定位权限只在主动点该按钮时请求，直接搜索或点地图不需要定位权限。没有网络时仍然可以手动输入地点文字并保存。0.6.0 起改用高德并需要填写 Key，详见上方。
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

- 一台 Mac，安装 **Xcode 15 或更新版本**（建议使用当前最新的正式版 Xcode；需要包含 iOS 17 或更新 SDK），以及 **CocoaPods**（安装高德地图 SDK 依赖）。
- 你的 iPhone，系统为 **iOS 17.0 或更高版本**。
- 一个 Apple ID（免费个人团队也可以用于本机自用）。
- USB 数据线（首次安装最稳妥），或同一局域网下的无线调试。

#### 步骤

1. **把整个 `Tozxy` 文件夹复制到 Mac**：至少保留 `Travelog/`、`Podfile`、`Travelog.xcodeproj/` 和 `README.md` 在同一目录；`.tools/` 是 Windows 开发辅助脚本，构建时不需要。为了本机 Xcode 运行，将 `Travelog/Config/AMapConfiguration.swift` 中的 `apiKey` 临时填成你在高德开放平台申请、Bundle ID 为 `com.tozxy.travelog` 的 iOS Key；**该 Key 只留在本机，不要提交或推送**。云端构建则使用上面的 `AMAP_IOS_API_KEY` Secret 自动注入。
2. 在终端中进入工程目录运行 `pod install`（需要联网下载高德地图和搜索 SDK；首次会生成 `Travelog.xcworkspace`）。然后打开 **`Travelog.xcworkspace`**（不是单独的 `.xcodeproj`），等待 Xcode 加载工程。不要只单独打开某一个 `.swift` 文件。
3. 在 Xcode 左侧 Project navigator 选择 **Travelog** 工程 → TARGETS 下的 **Travelog** → **Signing & Capabilities**：
   - 勾选 **Automatically manage signing**。
   - **Team** 选择你的个人团队（Personal Team）或已加入的开发者团队；如果没有列出 Apple ID，点 `Add Account…` 登录。
   - 若提示 Bundle Identifier 不可用，把 **Bundle Identifier** 从 `com.tozxy.travelog` 改成你自己唯一的值，例如 `com.yourname.travelog`（在 Xcode 中修改即可，无需改源码）；同时必须在高德控制台为这个新 Bundle ID 申请或绑定 iOS Key，并更新 `AMapConfiguration.swift`，否则地图请求会被拒绝。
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
- **地图位置**：关联的地点保存为 `PlaceLocation`（名称、地址、经纬度），跟随所属记录导出到备份。0.6.0 的地图瓦片、地点搜索、地址反查和路线/公交规划由高德地图 iOS SDK（`AMap3DMap-NO-IDFA`、`AMapSearch-NO-IDFA`、`AMapFoundation-NO-IDFA`）和 Core Location 提供；使用这些功能时，Key、查询词、地图瓦片请求、坐标或定位会发送给高德及必要设备/网络信息，并受其服务条款和配额约束。路线规划还会把符合条件行程的相邻起终点坐标交给高德路线服务。旅程正文、照片和备份不会因此上传给项目作者。点按地点卡的「高德地图」会把坐标交给外部高德 App；App 自身不包含逐向导航、实时到站提醒或离线地图。`travelog-ios-design.md` 里“无第三方 SDK / MapKit”的旧架构说明仅代表截至 0.5.0 的历史设计，以本节与 0.6.0 变更说明为准。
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
    Map/                       AMapServices（搜索/逆地理/四种路线）、AMapMapView（地图包装）、地图选点、地点详情卡、路线规划与旅程/足迹地图
  Config/                      AMapConfiguration.swift（apiKey 源码留空；云端从 AMAP_IOS_API_KEY Secret 注入）
  Assets.xcassets/             AppIcon（1024×1024 MRI 风格山日步道插画）与 AccentColor
  Info.plist                  不使用手写文件：由 Xcode 的 GENERATE_INFOPLIST_FILE 自动生成
travelog-ios-design.md         设计文档
Podfile                         高德地图与高德搜索的 CocoaPods 依赖（云端或 Mac 上执行 pod install）
WINDOWS-INSTALL.md             只用 Windows 的云构建、高德 Key 配置、Sideloadly 签名与续签指南
.gitignore                     不把本地 .tools、dist 和 Xcode 用户状态推到 GitHub
.tools/                        本机辅助脚本（生成工程 / 图标、语法与工程结构检查）
```

技术要点：

- SwiftUI + Foundation + PhotosUI + UIKit + UserNotifications + CoreLocation，地图/地点搜索/路线通过 CocoaPods 引入高德 iOS SDK（`AMap3DMap-NO-IDFA 11.3.300`、`AMapSearch-NO-IDFA 9.8.1` 及传递依赖 `AMapFoundation-NO-IDFA`）；没有 Swift Package，也没有自建后端。0.6.0 起需要配置 `AMapConfiguration.apiKey`：本机手动填写，或由云端工作流从仓库 Secret `AMAP_IOS_API_KEY` 注入；不要提交或分享真实 Key。
- 单一 App target，`PRODUCT_BUNDLE_IDENTIFIER = com.tozxy.travelog`，`MARKETING_VERSION = 0.6.3`，`CURRENT_PROJECT_VERSION = 10`，`IPHONEOS_DEPLOYMENT_TARGET = 17.0`，`TARGETED_DEVICE_FAMILY = 1`（iPhone），`SWIFT_VERSION = 5.0`，仅竖屏；Info.plist 自动生成，并带有仅在点「使用当前位置」时使用的 `NSLocationWhenInUseUsageDescription` 文案。通知权限使用系统弹窗；高德 SDK 的隐私同意接口在启动地图/搜索功能时调用，地图功能需要网络与你自己的高德 Key。
- 数据保存：`AppData`（`schemaVersion = 3`）编码成 JSON；日期与时间戳使用 ISO 8601；照片存独立文件，模型只保存 UUID。可选的 `placeLocation` 与 `reminders` 缺失时旧 JSON 仍可解码。
- 状态管理：单个 `AppStore: ObservableObject` 通过 `.environmentObject` 注入；每次修改立即持久化，写盘失败会回到上次成功保存的快照，且仅在写入成功后才清理孤立照片。示例数据会先批量修改内存、最后一次写盘；只读保护模式会拒绝所有写入，并由 `RootView` 切换到专用的 `DataRecoveryView`。
- 界面基于 SF Symbols 和系统字体，无外部字体或自建网络图片；0.6.3 地图瓦片和搜索/路线结果由高德 SDK 加载。第三方 SDK 只用于地图相关功能，文字、照片、备份、提醒数据仍由 App 本机的 `AppStore` 管理。

## 已做的校验（以及没有做的）

已完成的离线校验位于 `.tools/`：

- `check_swift_syntax.py`：用 tree-sitter-swift 解析全部 Swift 文件，0.6.3 当前为 **39 个 Swift 文件、0 个语法错误 / 缺失节点**（语法检查不等于完整 Swift 类型检查）。
- `validate_project.py`：以 UTF-8 解析 `project.pbxproj`，确认 Sources 阶段的 39 个源文件（含 `AMapMapView.swift`、`AMapServices.swift`、`AMapTransitPlan.swift`、`AMapConfiguration.swift`）与 `Travelog/` 磁盘文件一致、Assets.xcassets 在 Resources 阶段、Debug/Release 配置齐全、最低版本 17.0、Bundle ID / 产品名 / 支持的平台正确、App 图标为 1024×1024 RGB PNG。
- `validate_workflow.py`：校验 GitHub Actions 工作流的 YAML、触发条件、先 `pod install` 再用 `.xcworkspace` 无签名编译、Payload → IPA 打包步骤及 Artifacts 上传配置；同时验证高德 Key 仅从加密的 Actions Secret `AMAP_IOS_API_KEY` 传入、运行器内注入 `AMapConfiguration.swift`，且源码配置必须保持空字符串。
- `make_app_icon.py`、`generate_xcodeproj.py`：资源与工程文件可复现生成。

这些是**结构、语法和静态审查**，不是完整的 iOS 编译或真机测试。0.2.0 的 GitHub Actions 云端编译已在 Xcode 26.6 上解决 3 个 Swift 类型错误（提交 `3a7a7cb`），并在 [run #4](https://github.com/Mathys374/travelog/actions/runs/50851079552) 成功生成未签名 IPA。0.3.0 的云端构建也已完成：在 macOS 15 Intel 运行器、Xcode 16.4 / iPhoneOS 18.5 SDK 下，首次编译指出 [ReminderViews.swift](Travelog/Features/Reminders/ReminderViews.swift) 的 `Section` 标题与底部说明组合写法存在类型错误，改成 `header` / `footer` builder 后在 [run #50862993102](https://github.com/Mathys374/travelog/actions/runs/50862993102) 得到 `** BUILD SUCCEEDED **`。0.3.1 (4) 的弹层宿主修复已在 [run #8](https://github.com/Mathys374/travelog/actions/runs/50866755705)（提交 `f4a7782`）再次通过云端编译，得到 `** BUILD SUCCEEDED **`。已解包检查本次下载的未签名 IPA：ZIP 完整，Mach-O 为 arm64，Bundle ID `com.tozxy.travelog`、版本 `0.3.1 (4)`、最低系统 iOS 17.0，不含内嵌描述文件或代码签名；SHA-256 为 `e74a47ea1abba9884d9fec7119b62f9daba156a3483ae00b42cfbbe29f5d114f`。当前仍未完成：真机签名安装、真实 iPhone 运行、模拟器运行、UI 自动化或 XCTest。建议在真机逐步验证：新建旅程 → 添加记录与照片 → 强制退出重开确认数据还在 → 导出再导入备份 → 删除并恢复；提醒部分再验证：在行程、预订、备忘的新建/编辑页和详情页添加、修改、启用/停用、保存、取消提醒后弹层正常停留与关闭 → 查看预览与设置页状态 → 授权前保存 → 授权/拒绝后的界面 → 修改开始时间后核对提醒时间 → 前台通知与点按跳转 → 重启后查看已安排数量。0.3.1 的弹层修复来自代码定位和云端编译验证；由于没有真机日志，是否完全解决实际点按闪退还以你在 iPhone 上的复测为准。

0.4.0 (5) 的底图与行程示意线功能在 [run #9](https://github.com/Mathys374/travelog/actions/runs/50871365099)（提交 `d856773`）通过 macOS 15 Intel 运行器 + Xcode 16.4 云端编译，日志确认 `** BUILD SUCCEEDED **`，全部编译、打包和上传步骤成功。下载的 `dist\Travelog-0.4.0-unsigned.ipa` 已解包检查：ZIP 完整，Mach-O 为 arm64，Bundle ID `com.tozxy.travelog`、版本 `0.4.0 (5)`、最低系统 iOS 17.0，不含内嵌描述文件或代码签名；SHA-256 为 `7d7cf6a1f03b104f8d752de31d36ebf0e74082a1e38272ea00b65955530d3213`。本次编译有一条不影响产出的未使用变量提示（[ReminderEngine.swift](Travelog/Models/ReminderEngine.swift) 的 `ownerTripID`）。建议在真机新功能复测：旅程地图右上角依次切换标准 / 卫星 / 混合 → 重开与切换旅程后确认保留 → 筛选到「全部」/「行程」核对同日多点连线及顺序 → 切到预订 / 记录 / 目的地筛选确认隐藏 → 新建全天或无开始时间或单点的一天确认不连线 → 修改开始时间、坐标或删除行程点后回地图核对变化。底图瓦片是否加载仍取决于网络与 Apple 地图服务；没有真机日志，底图和示意线的实际观感需以你在 iPhone 上的测试为准。

0.5.0 (6) 的每日驾车道路规划在 [run #10](https://github.com/Mathys374/travelog/actions/runs/50875590733)（提交 `4efc8eb`）通过 macOS 运行器和 Xcode 16.4 云端编译，日志确认 `** BUILD SUCCEEDED **`，全部编译、打包和上传步骤成功。下载的 `dist\Travelog-0.5.0-unsigned.ipa` 已解包核对：ZIP 完整，Mach-O 为 arm64，Bundle ID `com.tozxy.travelog`、版本 `0.5.0 (6)`、最低系统 iOS 17.0，不含内嵌描述文件或代码签名；SHA-256 为 `e8737d849929c12a5a9c02f2934876d3a709fbe571426e70b5c11eda54998cb7`。本次日志仍有不影响产出的既有 `ownerTripID` 未使用变量提示，以及系统 AppIntents 元数据跳过提示。工程中的 35 个 Swift 源文件先通过离线语法、工程结构与工作流校验，再由本次云端编译验证类型和链接。**仍未进行**真机签名安装、真实 iPhone 运行、模拟器运行、UI 自动化或 XCTest。建议真机复测新功能：同一天安排两站以上均有开始时间且选过有效坐标的行程 → 在「全部」或「行程」筛选等待规划完成，核对路线沿实际道路走、颜色为亮黄色实线、下方有里程与预计时间 → 依次切到标准 / 卫星 / 混合底图核对路线保持 → 切到预订 / 记录 / 目的地核对路线隐藏 → 把某一站改为全天、清掉坐标、移走或删除，核对不再连线 → 调整时间或坐标核对重新规划；还可在无网络时打开地图，核对不可用路段显示橙色虚线、其他已成功路段保留并出现「重试」。路线结果来自 Apple 地图服务，实际规划质量、路况提示及是否可以到达需以真机联网结果为准，不能从构建成功推断。

0.6.0 (7) 的高德地图改造在 macOS 运行器、Xcode 16.4 / iPhoneOS 18.5 SDK 下通过 [run #13](https://github.com/Mathys374/travelog/actions/runs/51092783776)（提交 `c7ab790`，[job 157766921290](https://github.com/Mathys374/travelog/actions/runs/51092783776/job/157766921290)）完成：CocoaPods 安装、无签名编译、IPA 打包、上传全部成功，日志确认 `** BUILD SUCCEEDED **`。此前 [run #11](https://github.com/Mathys374/travelog/actions/runs/51089355099) 暴露的 Swift 接口名/可空性问题由 `a176544` 修复；[run #12](https://github.com/Mathys374/travelog/actions/runs/51090283331) 已成功编译、链接，但 CocoaPods 的资源拷贝脚本被 Xcode 脚本沙盒拦截，`c7ab790` 关闭本工程用户脚本沙盒后 run #13 通过。工程 38 个 Swift 文件在三轮修复后继续通过离线语法、工程结构和工作流校验。

本次已下载 `Travelog-unsigned-ipa`（39,246,554 字节的 artifact ZIP）到 `.tools/tmp/amap-run13/`，解包保存为 `dist\Travelog-0.6.0-unsigned.ipa`（39,887,303 字节），用 `.tools/verify_060_ipa.py` 核对：外层及 IPA 的 ZIP CRC 完整；单架构 arm64 Mach-O；Bundle ID `com.tozxy.travelog`、Bundle 名「旅迹」、版本 `0.6.0 (7)`、最低系统 iOS 17.0、设备族仅 iPhone、仅竖屏并含定位用途说明；可执行文件确已链接高德地图/搜索/基础库（含 `MAMapView`、`AMapSearchAPI`、`AMapTransit` 等符号），包内包含 198 个 `AMap.bundle` 资源条目；不含内嵌描述文件或 `_CodeSignature`。**历史空 Key 包 IPA SHA-256：`c4527b02304a212110f02a5f68f6f973f36949642bf930376368c83a2e3339b4`**。同样保存了 run #13 的 Xcode 日志到 `.tools/tmp/amap-run13/log/xcodebuild.log`，其中仅剩不影响编译的警告（包括既有 `ownerTripID` 未使用、Swift 6 模式下的 delegate actor 提示和高德静态库调试符号映射提示）。

0.6.0 (7) 的带 Key 云构建在 [run #14](https://github.com/Mathys374/travelog/actions/runs/51098960443)（提交 `478750277c7f4d46e4749e388dac5a6823986dea`，job `157788650016`）完成：工作流先从加密 Secret `AMAP_IOS_API_KEY` 注入 Key（日志仅显示值已脱敏），随后 CocoaPods 安装、编译、IPA 打包和上传全部成功，日志确认 `** BUILD SUCCEEDED **`。下载的 `Travelog-unsigned-ipa`（39,242,543 字节的 artifact ZIP）已解包保存为 **`dist\Travelog-0.6.0-with-key-unsigned.ipa`**（39,886,346 字节）。除了上述 ZIP、arm64、Bundle ID、版本 `0.6.0 (7)`、最低 iOS 17.0、高德类与 198 个资源条目、不含签名等检查，还直接确认了 App 可执行文件中嵌入了本次提交的 Key 恰好一次；下载的 Actions 日志和 `xcodebuild.log` 均未出现 Key 原值，当前 Git 跟踪的源码中也没有 Key。**带 Key IPA SHA-256：`cfeca687af906692919de141f871714b4b150371d25e2771c7707933d5e6be9c`**。旧空 Key 包仍保留作历史验证；在线验收请安装新带 Key 包。

0.6.1 (8) 的带 Key 云构建在 [run #16](https://github.com/Mathys374/travelog/actions/runs/51106833256)（提交 `2134f5473e6efe4ef25cdd964e46b5e6a62dbe07`，job `157816359771`）完成：工作流从加密 Secret `AMAP_IOS_API_KEY` 注入 Key，CocoaPods 安装、编译、IPA 打包和上传全部成功，日志确认 `** BUILD SUCCEEDED **` 且没有编译错误。首次 0.6.1 云构建 [run #15](https://github.com/Mathys374/travelog/actions/runs/51104467941) 指出 `setCenterCoordinate(_:animated:)` 已改名，提交 `2134f54` 改用 `setCenter(_:animated:)` 后通过。下载的 `Travelog-unsigned-ipa`（39,250,114 字节的 artifact ZIP）解包保存为 **`dist\Travelog-0.6.1-with-key-unsigned.ipa`**（39,895,945 字节），用 `.tools/verify_061_ipa.py` 通过 ZIP CRC、arm64 Mach-O、Bundle ID `com.tozxy.travelog`、版本 **0.6.1 (8)**、最低 iOS 17.0、仅 iPhone、198 个高德 `AMap.bundle` 资源条目和高德符号链接等检查，不含描述文件或代码签名。**0.6.1 带 Key IPA SHA-256：`507afebca2f5a51653d6830c2693be21591d1fcff819201963f0f69867ab918c`**。它的构建日志保存在 `.tools/tmp/amap-run16/log/xcodebuild.log`，`error:` 行数为 0。

**0.6.1 批次仍未进行**真机签名安装、真实 iPhone 运行、模拟器运行、UI 自动化或 XCTest，后续真机截图已确认该批次的路线请求仍返回**高德鉴权错误 `INVALID_USER_SCODE`**（见上方「0.6.2 的路线诊断」）。0.6.1 的云端编译成功只证明源码可编译、打包，不代表高德后台接受该 Key；该账号的绑定、服务权限与配额仍需在高德控制台确认。

0.6.2 (9) 的带 Key 云构建在 [run #17](https://github.com/Mathys374/travelog/actions/runs/51263228956)（提交 `0e3c9f09a47e9d3d8795f51f2a4a22f1352beeed`，job `158350041948`）完成：工作流从加密 Secret `AMAP_IOS_API_KEY` 注入 Key，CocoaPods 安装、Swift 编译、IPA 打包和 Artifacts 上传全部成功，日志确认 **`** BUILD SUCCEEDED **`** 且没有编译器错误。下载的 `Travelog-unsigned-ipa`（39,274,092 字节的 artifact ZIP）已解包保存为 **`dist\Travelog-0.6.2-with-key-unsigned.ipa`**（39,917,138 字节，SHA-256：`46b641a4d2de994e7aec96da5c8e95cd6cdde8495ba5aa2525a4c4000ec0a205`）；通过 `.tools/verify_062_ipa.py` 的 ZIP CRC、arm64 Mach-O、Bundle ID `com.tozxy.travelog`、版本 **0.6.2 (9)**、最低 iOS 17.0、仅 iPhone、198 个高德资源条目、无签名及诊断文案存在性检查。云端日志保存在 `.tools/tmp/amap-run17/xcodebuild.log`。

0.6.3 (10) 的带 Key 云构建在 [run #18](https://github.com/Mathys374/travelog/actions/runs/51360546437)（提交 `82eeb6fcf7a6eeba4c3e12bbce82eeafbe6c6b1b`，job `158679370358`，2026-12-23 22:54–22:58 北京时间实际运行，22:49 触发）完成：工作流从加密 Secret `AMAP_IOS_API_KEY` 注入 Key，CocoaPods 安装、Swift 编译、链接、IPA 打包和 Artifacts 上传全部成功，日志末行确认 **`** BUILD SUCCEEDED **`**，没有编译器错误（剩余的是未使用变量、Swift 6 模式下既有 delegate actor 隔离以及高德头文件/调试符号等提示）。下载的 `Travelog-unsigned-ipa`（39,315,388 字节的 artifact ZIP）已解包保存为 **`dist\Travelog-0.6.3-with-key-unsigned.ipa`**（39,959,114 字节，SHA-256：`07a413767f3d016dc49c76a6f9eb55443f74dc25525a47cb8ca5d45d2e7eb83e`）；通过 `.tools/verify_063_ipa.py` 的 ZIP CRC、arm64 Mach-O、Bundle ID `com.tozxy.travelog`、版本 **0.6.3 (10)**、最低 iOS 17.0、仅 iPhone、198 个 `AMap.bundle` 资源条目、无内嵌描述文件/代码签名、高德类链接及「查看公交线路详情」等新界面文案检查。日志保存在 `.tools/tmp/amap-run18/log/xcodebuild.log`。

**0.6.3 仍未进行**真机签名安装、真实 iPhone 运行、模拟器运行、UI 自动化或 XCTest。云端编译与静态包检查只证明驾车 V1 请求与公交详情代码能编译、打包；**没有验证高德服务端是否接受该 Key 的驾车 V1 请求，也没有看到这次新增的公交详情在真实手机上的渲染**。请在 Sideloadly 保持 Bundle ID 与高德控制台一致，覆盖安装新包后打开旅程地图 → 选「全部」或「行程」，先测驾车是否不再报 1012 并出现实际折线；再切公共交通，核对地图折线、底部线路组合摘要及「查看公交线路详情」里的线路、上/下车站、途经站数、步行接续。若驾车仍报 1012，点「查看诊断」→「复制诊断信息」发回错误码、Key 末四位与 SDK 原文，**不要再次将这个 1012 当作 Bundle ID 问题改绑或反复重装**；若公交仍没有内容，请说明具体出行日期、起终点城市、底部错误文字/是否有「查看公交线路详情」按钮并附截图。**这个 IPA 是未签名包，仍须自行用 Sideloadly 签名安装；不要把它当作已签名安装包。**

### 给后续开发者

- 在 Mac 的 Xcode 里直接添加/删除源文件即可。`.tools/generate_xcodeproj.py` 是为没有 Xcode 的环境准备的生成器，**重跑它会重写工程文件并覆盖你后来在 Xcode 里设置的 Team、Bundle Identifier 等签名设置**；如在 Mac 上已手工配置签名，不要再运行它。
- `.tools/pydeps` 中的 Python 包是 Windows 环境下安装的辅助依赖；在 Mac 上只需 Xcode，不需要安装这些包。
- 当前版本刻意保持基础：没有 iCloud 同步、多设备协作、离线地图或逐向导航、重复/云推送提醒、PDF 导出、小组件、iPad 布局或账号系统。

## 版本

`0.6.3 (10)` · 高德地图 · 标准 / 卫星 / 路况底图 · 四种出行方式路线轨迹 · 公交线路与步行接续详情 · 驾车 v1 路线搜索 · 2026-12-23
