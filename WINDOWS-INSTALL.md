# 只用 Windows，把「旅迹」装到 iPhone

这条路不需要借 Mac，也不需要买 Mac：

```text
你的 Windows 电脑                     GitHub 云端                        你的 iPhone
─────────────────                   ────────────────                   ─────────────
Key 存为 GitHub Secret，推送源码 ─────▶  macOS 运行器注入 Key + pod install + Xcode 编译
                                      生成 Travelog-unsigned.ipa
下载 IPA  ─────────────────────────  上传到 Actions Artifacts
用 Sideloadly 本机签名并安装  ──────────────────────────────────────▶  打开「旅迹」
```

- **GitHub Actions** 用云端 macOS 和 Xcode 编译并打包；它不接触你的 Apple ID。
- **Sideloadly** 在你的 Windows 电脑上使用你的 Apple ID 签名，再通过 USB 安装到 iPhone。免费 Apple ID 可用，但签名通常 **7 天后续签**。
- **高德地图**是 0.6.0 新增的在线地图服务。源码不内置任何 Key；申请后把 iOS Key 存到 GitHub Actions Secret（`AMAP_IOS_API_KEY`），由云端构建在运行器内注入临时源码。公开仓库里的源文件和 Git 历史保持空 Key；本地 Xcode 可在本机临时填写配置文件。当前 0.8.0 的云构建状态以「注意事项 → 状态」为准。

> **版本提示（0.8.0）**：0.6.0 起，旅程地图、足迹地图、地点搜索/选点与地址反查改用高德 iOS SDK。旅程地图右上角可切换并记住**标准 / 卫星 / 路况**底图；选「全部」或「行程」且有符合条件的同日行程时，App 会把有明确开始时间和有效坐标的行程点按时间排序，按所选的**驾车 / 公共交通 / 步行 / 骑行**请求高德路线并在地图上绘制实际折线轨迹。失败路段以橙色虚线直连降级、不计入成功路线段，底部可重试；路线只预览，不是逐向导航；路线只存在当前界面内存，不写回行程或备份。App 的旅程、记录、提醒和备份仍完全保存在本机，数据格式保持 schema v3。
>
> **0.8.0 (12) 补齐起终点、预计到达与路线呈现**：四种出行方式都在地图和路线卡中标出**起点「起」、终点「终」、终点地点名和预计到达时间**；预计到达时间是本地按「规划时刻 + 方案行程时长」估算，不等于高德实时 ETA。路线卡保留并支持切换高德返回的多个方案（驾车 `strategy=10`、步行/骑行 `alternativeRoute=3`、公交请求最多 5 个候选）。公共交通沿用 0.7.0 的分层方案与详情：地图下方的多个方案可横向切换，**步行接续为蓝色箭头，公交、地铁、铁路、出租车等乘车段为带深蓝描边的蓝色实线**，点选方案同步更新折线与时间线。线路与站点详情列出高德返回的途经站名，并分别标出上车站、下车站；没有具体站名时只显示已返回站数或说明未返回，不编造。**驾车路线按高德返回的 TMC 路况快照分段着色**：绿色畅通、黄色缓行、橙色拥堵、红色严重拥堵，无路况数据时用蓝色而不是猜颜色；**步行和骑行路线为带浅色描边的浅蓝色实线**。驾车颜色依赖高德是否返回 TMC，是规划时的快照，不会自动刷新。
>
> **已知数据边界**：高德当前的**公交路径接口不返回公交/地铁车厢拥挤程度、实时车辆位置或实时班次**；因此不能如实给每条公交线路按实时拥堵程度变色，App 的乘车段及线路标签统一显示为蓝色，并在界面注明「高德公交接口未返回实时拥挤度」。行车路况与公交拥挤度是两种不同数据，不能互相替代。若未来接入可验证的实时数据，再按其实际含义设计颜色。仍没有实时到站提醒；若旧版出现 `1012 / 权限不足`，先点「查看诊断」→「复制诊断信息」记录，这不是 Bundle ID 的 1008；0.6.2 的错误说明、路线诊断和橙色虚线降级仍保留。
>
> **历史版本说明**：0.7.0 (11) 重做公共交通的多方案切换、分段线路与站点详情；0.6.3 (10) 把驾车从路线规划 2.0 接口改为 v1 `AMapDrivingRouteSearchRequest` / `aMapDrivingRouteSearch` 并加入第一版公交详情。0.7.0 的灰色步行虚线及无路况颜色区分的路线展示属历史记录，当前以 0.8.0 为准。

> **与旧版本的区别**：0.5.0 及更早版本使用 Apple MapKit（无需 Key），**旧 IPA 不包含高德功能**。0.5.0 (6) 的 [run #10](https://github.com/Mathys374/travelog/actions/runs/50875590733)（提交 `4efc8eb`）曾成功云编译；0.8.0 的构建记录、IPA 校验与下载位置见下方「状态」，0.7.0 及更早版本的包保留作历史验证。

## 开始前：在高德开放平台申请 iOS Key，并配置到 GitHub Actions Secret

1. 打开 [高德开放平台](https://lbs.amap.com/)，注册并登录，进入**控制台 → 应用管理 → 我的应用**，新建一个应用（名称可写 Travelog），在应用下选择**添加 Key**，服务平台选 **iOS 平台**。
2. 按控制台页面要求填写 Key 名称和 **Bundle Identifier**。与当前 Xcode 工程完全一致的是 `com.tozxy.travelog`；若你准备改用别的 Bundle ID 签名，就填那个对应的 Bundle ID，并同步修改 Xcode 的 Bundle Identifier。
3. **云端构建（推荐；本公开仓库已配置）**：打开 GitHub 仓库 **Settings → Secrets and variables → Actions → New repository secret**，Name 填 `AMAP_IOS_API_KEY`，Secret 填刚申请的 32 位 iOS Key。工作流运行到 `Inject AMap iOS key from Actions secret` 时会在临时 macOS 运行器中读取该 Secret，并只替换 `Travelog/Config/AMapConfiguration.swift` 里 `apiKey` 的值；该修改不会提交回仓库，也不会打印 Key 值。不要在源码、工作流、README、Issue 或截图里写真实 Key，也不要把它作为普通提交推送。
4. **仅本机 Xcode / Mac 调试**：打开 `E:\Tozxy\Travelog\Config\AMapConfiguration.swift`，把 `apiKey` 下一行的空字符串临时改成自己的 Key（形式：`static let apiKey: String = "你的 iOS Key"`）。这个文件已被 Git 跟踪，公开仓库提交/推送前必须清空或撤掉本地改动。云端构建的 `AMAP_IOS_API_KEY` 是另一条独立的安全路径，二者不要混用。
5. 高德会按自己的规则校验 Key、平台、Bundle ID、服务权限、网络与配额。新 Key/新账号可能需要按其控制台提示等待配置生效；请确认 Key 是 **iOS 平台**并绑定 `com.tozxy.travelog`。2026-12-22 已为本仓库配置 `AMAP_IOS_API_KEY` Actions Secret；当前 0.8.0 的 [run #21](https://github.com/Mathys374/travelog/actions/runs/51605146340) 带 Key 云端构建状态见下方「状态」（更早的 run #19、#18、#17、#16、#14 也曾在同一 Secret 下成功）；Key 值不写入源码或本文档。如缺少 Secret、Secret 为空或不是 32 位十六进制字符串，工作流会明确报错并停止。**若路线底部仍显示 `INVALID_USER_SCODE`（错误码 1008），说明当前签名 Bundle ID 与高德控制台不一致；若像 0.6.3 一样仅驾车显示 1012，则请看上方「历史版本说明」与下方状态。**
6. 本地没有配置 Key 时仍可编译并打开手账、记录、提醒和备份；进入在线地图/搜索/路线时会出现未配置或请求失败的提示，仍可手动输入地点名称保存。云端工作流现在要求 Secret 非空。安装带 Key 的 IPA 后，请在 App 内确认地图瓦片是否加载，再实际试搜一个地点和一条路线来验证 Key 是否绑定正确、服务权限与配额可用。

## 第 1 步：把工程推送到 GitHub

本目录已经有 Git 仓库和 `origin` 远程。`.tools/`、`dist/` 等本机辅助内容通过 `.gitignore` 排除，不会推送。**在提交前确认 `Travelog/Config/AMapConfiguration.swift` 的 `apiKey` 还是空字符串**，不要把真实 Key、其他 Apple ID 密码、验证码等写进仓库。真实 Key 只保存在 GitHub 的加密 Actions Secret `AMAP_IOS_API_KEY` 中。

1. 如果要新建仓库：登录 GitHub，新建一个空仓库，不要勾选 Add a README、.gitignore 或 license；然后在 PowerShell 进入 `E:\Tozxy`，设置远程并推送（将用户名换成自己的）：

   ```powershell
   git remote add origin https://github.com/你的GitHub用户名/travelog.git
   git push -u origin main
   ```

   本机如果已经配置了远程，直接 `git push origin main`。凭据登录只在你电脑上进行；仓库公开时任何人都能读到源码和其中可能提交的 Key，请慎重。GitHub Actions 不保存你的 Apple ID。
2. 推送成功后刷新仓库，应能看到 `Travelog/`、`Podfile`、`Travelog.xcodeproj/`、`.github/workflows/build-unsigned-ipa.yml`、`README.md` 和本说明。
3. 云端工作流会在 `main` 每次推送时自动运行，也会在 **Actions → Build unsigned IPA → Run workflow** 手动触发。运行期间新推送可能被 `cancel-in-progress` 取消。Secret 更新后不会自动重跑旧提交，需要推送或手动触发一次新运行；它会在运行器内注入 Key，源码无需改动。

> 公开仓库使用 GitHub 托管的标准运行器通常不扣分钟数；私有仓库会消耗 Actions 免费额度（macOS 运行器有计费倍率）。如果 Actions 提示额度或账单限制，按 GitHub 提示处理。

## 第 2 步：运行云构建，下载未签名 IPA

1. 打开仓库的 **Actions** 标签页，左侧选择 **Build unsigned IPA**，查看最新运行。
2. 工作流先从 `AMAP_IOS_API_KEY` Secret 注入高德 Key（日志只显示已脱敏），再运行 `pod install --verbose` 下载 `AMap3DMap-NO-IDFA 11.3.300`、`AMapSearch-NO-IDFA 9.8.1` 及其依赖，然后用 **`Travelog.xcworkspace`** 编译；不要用旧的单独 `.xcodeproj` 去构建这个版本。通常会需要几分钟，首次安装 CocoaPods 依赖可能更久。
3. 绿色 ✓ 才代表编译、打包和上传全部成功。点击该运行页面下方 **Artifacts** 下载：

   | 文件 | 用途 |
   | --- | --- |
   | `Travelog-unsigned-ipa.zip` | 解压后得到 **`Travelog-unsigned.ipa`**，这是要签名的未签名安装包。 |
   | `xcodebuild-log.zip` | Xcode 编译日志；失败时把其中的 `xcodebuild.log` 发回来。 |

4. 如果构建失败，优先确认是 `pod install` 还是 Xcode 编译阶段；下载日志并查看最后一个 `error:`（不要发送你的 Key、Apple ID 或验证码）。云端环境必须能访问 CocoaPods 与高德 SDK 的下载源，这是发行包能离线使用的必要步骤。
5. **未签名的 IPA 不能直接拖进 iPhone 安装**，下一步使用 Windows 上的 Sideloadly 本机签名。GitHub 工作流只编译你仓库里的源码，不持有 Apple 凭据。

## 第 3 步：在 Windows 上准备 Sideloadly

按 [Sideloadly 官网](https://sideloadly.io/) 当前的 Windows 说明准备：

1. 如果电脑里装有 **Microsoft Store 版**的 iTunes 或 iCloud，先卸载它们。
2. 安装 Apple 提供的**桌面版 iTunes**（[Apple 官方 64 位下载](https://www.apple.com/itunes/download/win64)）和官网要求安装的桌面版 iCloud；装完重启。
3. 从 [Sideloadly 官网](https://sideloadly.io/) 下载并安装 Windows 版 Sideloadly。
4. 用能传数据的 USB 线把 iPhone 连到电脑，解锁 iPhone，点 **信任此电脑** 并输入锁屏密码。手机询问访问照片/文件时选允许。

## 第 4 步：在你的 Apple ID 下签名并安装

1. 在 Windows 上打开 Sideloadly，确认窗口顶部设备是你的 iPhone；若没有，拔插数据线、解锁并信任，或重启 Sideloadly。
2. 把第 2 步解压出来的 **`Travelog-unsigned.ipa`** 拖进 Sideloadly 的 IPA 区域（或点浏览按钮选择）。
3. 在 **Apple account** 填入**你自己的 Apple ID**，保持 Apple ID 签名方式，点 **Start**。
4. 在弹出的窗口输入 Apple ID 密码及双重认证验证码。**这些信息只在本机 Sideloadly 中使用，不要发给任何人。**
5. 等待安装完成。如提示需要开发者模式，前往 iPhone **设置 → 隐私与安全性 → 开发者模式**，打开并按提示重启；首次打开若提示「未受信任的开发者」，到 **设置 → 通用 → VPN 与设备管理** 信任对应开发者。
6. 在主屏幕打开 **旅迹**。建议先到 **更多 → 载入示例旅程**，然后进入某个旅程的详情，打开「旅程地图」试一下切换底图、搜索地点和选择路线方式；再打开「通知与提醒」确认提醒功能仍可用。示例旅程的轨迹依赖在线高德服务。

### 常见失败原因

- **Sideloadly 看不到 iPhone**：确认手机解锁并已「信任此电脑」；换数据线/USB 口；确认使用的是 Apple 官方桌面版 iTunes/iCloud，不是 Microsoft Store 版。
- **Apple ID 登录失败 / `HTTP 503` / `Apple's login server refused the request`**：这是 Apple 登录服务器或账号验证的问题，不是源码或 IPA 的问题。确认账号可以正常登录，按 Sideloadly 提示至少等待约 10 分钟再试，不要连续重试。
- **达到免费 App 数量上限 / 未受信任 / 需要开发者模式**：按 Sideloadly 提示清理不用的侧载 App、信任证书或开启开发者模式。
- **地图空白、搜索失败或路线失败**：先核对 `AMapConfiguration.swift` 的 Key 是否已填、是否重新下载并安装最新 IPA、Key 的 Bundle ID 是否与签名后的 App 一致、高德的配额/权限/网络状态是否正常；和本地功能无关的手账内容仍可离线使用。查看构建日志时不要把 Key 贴到聊天里。
- **安装无法覆盖旧版**：先到 App 内 **更多 → 导出备份**（保存到「文件」App），再卸载旧 App 并安装。卸载前未导出会失去本机数据。

## 第 5 步：7 天后续签、以后更新

- 免费 Apple ID 的签名通常有效 **7 天**，到期后 App 可能无法打开。到期前在 App 内 **更多 → 导出备份** 保存到「文件」App，再用同一个 IPA 在 Sideloadly 重签安装（一般不需要重新云构建）。
- Sideloadly 官网列出自动续签功能，可按其说明设置；能否自动成功取决于电脑与工具版本，手动续签通常仍然可靠。
- 以后改了源码，推送到 GitHub `main` 会自动生成新的 IPA；下载并重复第 4 步。备份格式保持 schema v3，导入导出兼容旧提醒与地点；升级建议先导出备份。

## 注意事项

- **数据位置**：旅程、记录、行程、预订、备忘、照片和提醒只存在 iPhone 的 App 沙盒。卸载 App 或恢复前不导出备份会丢失本机内容；GitHub 只是源码。重要操作前先 **更多 → 导出备份**。
- **地图服务与隐私（0.6.0）**：地图瓦片、地点搜索、逆地理/地址反查、定位选点和四种路线规划由高德 iOS SDK（不收集 IDFA 的 `NO-IDFA` 版本）与 Core Location 提供。使用这些功能时会联网向高德发送 Key、查询词、地图瓦片请求、坐标以及必要设备/网络信息；路线规划会把符合条件的同日相邻行程点坐标发送给高德路线服务。请求还受高德服务条款、隐私政策和配额约束，**没有离线地图**。App 作者没有自建后端；除地图请求外不会把你的旅程正文、照片或备份发给高德或作者。高德 Key 在你的 App 包内，可被有包访问权限的人读取，请妥善管理。
- **手动地点与离线**：没有网络或高德无法返回结果时，你仍可以手动输入地点名称、编辑地址并保存；地图瓦片/路线/搜索不可用不影响手账与本地备份。路线只存在当前内存，不插入备份或行程。
- **本地提醒**：0.3.0 起的提醒通过 `UNUserNotificationCenter` 在设备本地安排；第一次启用时先显示说明，再由你点按触发系统权限弹窗；拒绝后不影响其他功能。覆盖安装通常保留权限与数据，重新签名或卸载后可能需重新授权。请在 **我的 → 通知与提醒** 核对权限与安排状态。
- **数据保护模式**：如果启动时无法安全读取、迁移或备份旧数据，App 会进入只读保护页。按页面提示释放存储空间、重启，或选择兼容的 JSON 备份校验导入；失败不会给出成功提示，也不会留下半导入数据。
- **安全**：不要把 Apple ID 密码、双重验证验证码、GitHub 令牌或真实高德 Key 发到聊天里。Sideloadly 是第三方工具，只从 [sideloadly.io](https://sideloadly.io/) 下载。
- **状态**：见下方「状态」。**当前 0.8.0 (12) 的带 Key 构建已在 [run #21](https://github.com/Mathys374/travelog/actions/runs/51605146340) 成功**；0.7.0 (11) run #19、0.6.3 (10) run #18、0.6.2 (9) run #17、0.6.1 (8) run #16、0.6.0 (7) run #14、空 Key 历史验证 run #13 以及更早的 0.5.0 (6)–0.2.0 (2) 构建也都曾成功。**0.5.0 及更早的 IPA 没有高德 SDK**。请用新的带 Key 包自行签名安装，并做真机联网验收。

### 状态

**0.8.0 (12) 已用仓库中同一 `AMAP_IOS_API_KEY` Secret 通过云端编译与打包。** 最新构建记录：[run #21](https://github.com/Mathys374/travelog/actions/runs/51605146340)，提交 `349c359`（job `159503305031`，2026-12-24 22:30–22:34 北京时间）。工作流的 `Inject AMap iOS key from Actions secret` 步骤在运行器中从加密 Secret 临时注入 Key，随后 `pod install`、无签名编译、链接、IPA 打包和 Artifacts 上传全部成功；日志确认 `** BUILD SUCCEEDED **`，没有编译器错误。公开仓库的 Git 跟踪源码与 Git 历史均保持空 Key。本版按上方「版本提示（0.8.0）」补齐四种方式的起终点、终点地点名和预计到达时间，支持切换多方案，驾车优先按高德 TMC 快照着色，步行/骑行为浅蓝色，公交保留蓝色箭头步行接续与时间线详情。**编译成功不等于高德已接受所有路线请求，也不代表新界面已在真机验收；公交实时拥挤度高德未返回，当前不能展示。**

- **请下载并安装本次的带 Key 未签名包 `dist\Travelog-0.8.0-with-key-unsigned.ipa`**。它来自 run #21 的 Actions artifact `Travelog-unsigned-ipa`（artifact id `17776276242`，39,442,099 字节的 ZIP），解包后 **IPA 为 40,087,444 字节，SHA-256：`185fc76003a5f170cd2ffa018363f53d4fdd906c39291b8c809c4c1b038bea8a`**。可用 PowerShell `Get-FileHash -Algorithm SHA256 .\dist\Travelog-0.8.0-with-key-unsigned.ipa` 对照。
- 通过 `.tools/verify_080_ipa.py` 检查 ZIP CRC；主程序为 arm64 Mach-O；Bundle ID `com.tozxy.travelog`，版本 `0.8.0 (12)`，最低系统 iOS 17.0，设备族仅 iPhone，仅竖屏并含定位用途说明；可执行文件已链接 `MAMapView`、`AMapSearchAPI`、`AMapTransit` 等高德类，并存在 0.8.0 的起终点、多方案、路况着色与数据说明文案；包内包含 198 个 `AMap.bundle` 资源条目；不含内嵌描述文件或代码签名。Key 由 run #21 的 Actions Secret 注入步骤写入临时构建源码；下载的 `xcodebuild.log` 确认 `** BUILD SUCCEEDED **`、没有编译器错误，Git 跟踪源码未写入 Key。
- **仍需自行签名**：这个 IPA 是未签名包，不能直接安装。请用上方第 3–4 步的 Sideloadly 签名安装新包；若要覆盖已装的旧包，建议先按 App 说明导出备份。**签名时保持 Bundle ID `com.tozxy.travelog`**，不要只改 App 的标识却不改高德 Key 绑定。客户端 Key 会嵌入 App 包，可被有包访问权限的人读取，请妥善管理，不要把 Key 再贴到截图、日志或 Issue；若需轮换，请到 GitHub 仓库 Settings → Secrets and variables → Actions 更新 `AMAP_IOS_API_KEY` 后重跑工作流。
- **尚未验证**：本工作区没有 Mac、真实 iPhone 或 Apple 签名环境，未进行真机签名安装、真实 iPhone 运行、模拟器运行、UI 自动化或 XCTest；编译成功不代表高德返回的每条路线都能被正确解析，也不代表新界面已在真实 iPhone 上渲染或被点击。安装后：①分别选择「驾车」「步行」「骑行」「公共交通」，核对地图上的起终点标记、「起」「终」徽标、终点地点名、预计到达时间和多个方案切换；②选「驾车」检查高德返回 TMC 的路段是否按绿/黄/橙/红着色，无路况数据是否为蓝色，并注意这是规划时快照；选择公共交通核对蓝色箭头的步行接续、蓝色乘车段、上/下车站、途经站和多方案时间线；选择步行/骑行核对浅蓝色实线；③公交实时拥挤度当前没有数据源，界面统一蓝色并明确提示，不应表现为已按拥堵分级；④若驾车仍显示 `1012`，点「查看诊断」→「复制诊断信息」，把错误码、App 版本 `0.8.0 (12)`、Key 末四位与 SDK 原文发回，不要把这个 1012 当作 Bundle ID 再次改绑或反复重装；⑤若显示 `1008 / INVALID_USER_SCODE`，则是签名 Bundle ID 与高德控制台绑定不一致，应核对后改绑再重开重试；⑥复测地图底图与比例尺、原有本地数据与备份。0.7.0 及更早历史包与构建记录保留在 Git 历史与 README。
- **历史空 Key 验证**：[run #13](https://github.com/Mathys374/travelog/actions/runs/51092783776)（提交 `c7ab7904d9d66028f97ad7ec9f4bf269eb939c86`）曾在云端成功编译空 Key 验证包，保存在 `dist\Travelog-0.6.0-unsigned.ipa`（39,887,303 字节，SHA-256 `c4527b02304a212110f02a5f68f6f973f36949642bf930376368c83a2e3339b4`）。它只证明无 Key 时 SDK 能编译、链接和打包，不能用于验收在线地图/路线，请改用 run #14 的带 Key 包。更早的两次失败先后修掉了 Swift–高德接口名/可空性问题（提交 `a176544`）与 CocoaPods 资源脚本被 Xcode 脚本沙盒拦截的问题（提交 `c7ab790`）。
- 当前 Xcode 构建日志可从 Actions 的 `xcodebuild-log` artifact 或本机 `.tools/tmp/amap-run21/log/xcodebuild.log` 查看。若重新运行失败，请以下载到的最新日志的最后一个编译器错误为准，不要把 Key 或 Apple 凭据贴进日志/聊天。0.8.0 的首次云构建 run #20 曾因 `TravelMapRoadPlanner.swift` 的 fallback 分支缺少显式 `return` 失败，提交 `349c359` 修复后 run #21 全流程通过。

## 官方参考

- [GitHub Docs：GitHub-hosted runners](https://docs.github.com/en/actions/concepts/runners/github-hosted-runners)
- [GitHub Actions：手动运行工作流](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow)
- [高德开放平台：创建应用与 Key](https://console.amap.com/dev/key/app)
- [高德开放平台：iOS 地图 SDK](https://lbs.amap.com/api/ios-sdk/summary/)
- [Sideloadly 官网（要求、下载、FAQ）](https://sideloadly.io/)

最后更新：2026-12-24
