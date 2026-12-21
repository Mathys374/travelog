# 只用 Windows，把「旅迹」装到 iPhone

这条路不需要借 Mac，也不需要买 Mac：

```text
你的 Windows 电脑                     GitHub 云端                        你的 iPhone
─────────────────                   ────────────────                   ─────────────
推送源码到 GitHub  ──────────────▶  macOS 运行器编译 SwiftUI
                                     生成 Travelog-unsigned.ipa
下载 IPA  ────────────────────────  上传到 Actions Artifacts
用 Sideloadly 本机签名并安装  ──────────────────────────────────────▶  打开「旅迹」
```

- **GitHub Actions** 用云端 macOS 和 Xcode 编译；它不接触你的 Apple ID。
- **Sideloadly** 在你的 Windows 电脑上使用你的 Apple ID 签名，再通过 USB 安装到 iPhone。免费 Apple ID 可用，但签名通常 **7 天后续签**。
- GitHub Actions 云端构建已经成功跑通。最新 0.5.0 (6) 的 [run #10](https://github.com/Mathys374/travelog/actions/runs/50875590733)（提交 `4efc8eb`）在 macOS 运行器和 Xcode 16.4 上得到 `** BUILD SUCCEEDED **`；此前 0.4.0 (5) 的 [run #9](https://github.com/Mathys374/travelog/actions/runs/50871365099)、0.3.1 (4) 的 [run #8](https://github.com/Mathys374/travelog/actions/runs/50866755705)、0.3.0 (3) 的 [run #50862993102](https://github.com/Mathys374/travelog/actions/runs/50862993102) 以及 0.2.0 (2) 的 [run #4](https://github.com/Mathys374/travelog/actions/runs/50851079552) 也成功。本地静态检查发现不了的 Swift 类型错误曾由首次云编译定位并修复；如果后续改动导致失败，把新的构建日志发回来继续修即可。

> **版本提示（0.5.0）**：旅程地图右上角可切换并记住标准 / 卫星 / 混合底图；选「全部」或「行程」且有符合条件、可连线的行程时，App 会通过 Apple 地图请求**驾车道路路线**（`MKDirections` / `.automobile`），在同一项目本地日期的有明确开始时间和有效坐标的行程点中，把按时间排序的相邻两站连成亮黄色实线，下方显示已规划段数、合计里程和预计行车时间。全天、没有具体开始时间、没有坐标、已删除或其他旅程的行程点不会连线，单点或跨日也不连线；线路沿道路几何，但**不是逐向导航**，也不会出现在「足迹地图」。请求使用 Apple 地图服务时需要网络，相邻起终点坐标会发送给 Apple；路线只在本次显示期间缓存，不写回行程或备份。无法规划的路段显示橙色虚线直线降级，其余成功路段仍保留，底部可点「重试」；失败虚线不可当道路使用。路线规划不新增权限，数据格式仍为 v3，0.4.0 的底图记忆以及 0.3.x 的提醒、通知设置、地图、弹窗和数据保护功能都保留，升级不会清空原数据。最新未签名包是 `dist\Travelog-0.5.0-unsigned.ipa`（SHA-256 `e8737d849929c12a5a9c02f2934876d3a709fbe571426e70b5c11eda54998cb7`），源码包是 `dist\Travelog-0.5.0-source.zip`。也可以从 [run #10](https://github.com/Mathys374/travelog/actions/runs/50875590733) 下载 `Travelog-unsigned-ipa` 工件；之前下载的旧 IPA 不包含这次功能。

> 需要准备：Windows 10/11 电脑、可登录的 GitHub 账号、可正常登录的 Apple ID（免费即可）、能传数据的 USB 线、运行 iOS 17.0 或更新系统的 iPhone。以下操作只需做一次。

## 第 1 步：把工程推送到 GitHub

本目录已经初始化 Git 仓库，并把源码提交到 `main` 分支；`.tools/`、`dist/` 等本机辅助内容已通过 `.gitignore` 排除，不会被推送。

1. 登录 [GitHub](https://github.com/)，点右上角 `+` → **New repository**，新建一个**空仓库**，例如名为 `travelog`。不要勾选 Add a README、.gitignore 或 license（本地已经有了，勾选会让第一次推送产生冲突）。仓库设为 Private 或 Public 都可以。
2. 在 Windows 打开「终端」或 PowerShell，执行下面两条命令（把 `你的GitHub用户名` 换成自己的）：

   ```powershell
   cd E:\Tozxy
   git remote add origin https://github.com/你的GitHub用户名/travelog.git
   git push -u origin main
   ```

   第一次 `git push` 会弹出浏览器要求登录 GitHub；登录并授权即可。如果本机 Git 没装凭据管理器，也可以安装 [GitHub Desktop](https://desktop.github.com/)，用 `File → Add local repository` 选择 `E:\Tozxy`，再点 `Publish repository`。
3. 推送成功后刷新 GitHub 仓库页面，应能看到 `Travelog/`、`Travelog.xcodeproj/`、`.github/workflows/build-unsigned-ipa.yml`、`README.md` 和本说明。**不要把 Apple ID、密码、验证码写进仓库的任何文件。** 本 App 的备份数据也不会上传。

> 公开仓库使用 GitHub 托管的标准运行器通常不扣分钟数；私有仓库会消耗账户的 Actions 免费额度（macOS 运行器有计费倍率）。如果 Actions 页面提示额度或账单限制，把仓库改为 Public 或按 GitHub 提示处理。

## 第 2 步：运行云构建，下载未签名 IPA

1. 打开仓库的 **Actions** 标签页。若提示需要启用 Actions，点启用。
2. 左侧选择 **Build unsigned IPA** → 右侧 **Run workflow** → 分支选 `main` → 点绿色 **Run workflow**。（推送到 `main` 时也会自动触发；如果是推送自动触发的，直接点最新一次运行即可。）
3. 等待运行结束：绿色 ✓ 表示编译和打包成功；红色 ✗ 表示某一步失败。通常需要几分钟。
4. 成功时，在该次运行的页面底部 **Artifacts** 区域下载：

   | 文件 | 用途 |
   | --- | --- |
   | `Travelog-unsigned-ipa.zip` | 解压后得到 **`Travelog-unsigned.ipa`**，这是要装到手机上的未签名安装包。 |
   | `xcodebuild-log.zip` | Xcode 编译日志。成功时也可以不看；失败时请把这个压缩包里的 `xcodebuild.log` 发给我。 |

5. **如果构建失败**：下载 `xcodebuild-log.zip` 并解压，将 `xcodebuild.log` 发给我。日志主要是 Xcode 的编译信息，不包含你的 Apple ID 或 Sideloadly 登录信息。修好源码后重新推送到 `main`，Actions 会重新构建。

> 未签名的 IPA 不能直接拖进 iPhone 安装，下一步用 Windows 上的 Sideloadly 完成本机签名。GitHub 工作流不保存任何 Apple 凭据。

## 第 3 步：在 Windows 上准备 Sideloadly

按 [Sideloadly 官网](https://sideloadly.io/) 当前的 Windows 说明准备（本说明编写时官网版本为 v0.80.0，支持免费和付费 Apple ID）：

1. 如果电脑里装有 **Microsoft Store 版**的 iTunes 或 iCloud，先卸载它们。
2. 安装 Apple 提供的**桌面版 iTunes**（[Apple 官方 64 位下载](https://www.apple.com/itunes/download/win64)）和官网要求安装的桌面版 iCloud。Sideloadly 官网的 **Before you install** 区域有对应的官方入口；安装后按提示重启电脑。
3. 从 [Sideloadly 官网](https://sideloadly.io/) 下载并安装 Windows 版 Sideloadly。
4. 用能传数据的 USB 线把 iPhone 连到电脑，解锁 iPhone，在手机上点 **信任此电脑** 并输入锁屏密码。如果手机问是否允许访问照片/文件，选择允许。

## 第 4 步：在你的 Apple ID 下签名并安装

1. 在 Windows 上打开 **Sideloadly**，确认窗口顶部的设备已显示为你的 iPhone；若没有，拔插数据线、重新解锁并点信任，或重启 Sideloadly。
2. 把第 2 步解压出来的 **`Travelog-unsigned.ipa`** 拖进 Sideloadly 窗口的 IPA 区域（或点 IPA 图标旁的浏览按钮选择它）。
3. 在 **Apple account** 一栏填入**你自己的 Apple ID**，确认签名方式使用 Apple ID 签名（Sideloadly 默认方式），点击 **Start**。
4. 按弹窗输入 Apple ID 密码，以及手机/邮箱收到的双重认证验证码。**这些信息只在本机 Sideloadly 中使用，不要发给任何人，包括我。**
5. 等待安装完成。若 Sideloadly 或手机提示需要开发者模式：
   - 在 iPhone 打开 **设置 → 隐私与安全性 → 开发者模式**，打开开关并按提示重启（iOS 16 及以上需要；如果刚连电脑时看不到这个入口，先发起一次安装再回来查看）。
   - 首次打开「旅迹」若提示「未受信任的开发者」：打开 **设置 → 通用 → VPN 与设备管理**，找到对应你的 Apple ID 的 Developer App 条目，点 **信任**。
6. 在 iPhone 主屏幕找到 **旅迹** 并打开。建议先去 **更多 → 载入示例旅程** 看效果。

### 签名失败时常见原因

- **Sideloadly 看不到 iPhone**：先确认手机解锁并已「信任此电脑」；换一根能传数据的线或换一个 USB 口；确认装的是 Apple 官方桌面版 iTunes/iCloud，而不是 Microsoft Store 版。
- **Apple ID 登录失败**：先在 iPhone 的「设置」确认这个 Apple ID 可正常登录；密码和双重认证验证码只填在 Sideloadly 的弹窗里。
- **提示 `HTTP 503` / `Apple's login server refused the request`**：这是 Apple 登录服务器暂时拒绝请求，不是源码或 IPA 的问题。按 Sideloadly 的提示先等待至少约 10 分钟再试，期间不要连续重试；之后再确认 Apple ID 能正常登录并重新签名。
- **提示达到免费 App 数量上限**：免费 Apple ID 在同一设备上能同时保留的侧载 App 数量有限，删除不用的侧载 App 或等待后再试。
- **安装后打不开、提示未受信任 / 需要开发者模式**：按上面第 5 条开启开发者模式并信任证书。
- **还是失败**：保存 Sideloadly 的报错截图或日志（注意遮盖 Apple ID 和验证码）再发给我一起看。

## 第 5 步：7 天后续签、以后更新

- 免费 Apple ID 的签名通常有效 **7 天**，到期后 App 会无法打开。请设个提醒：到期前在 App 内点 **更多 → 导出备份**，保存到「文件」App，然后再次用同一个 IPA 在 Sideloadly 中签名安装（重新签名安装通常不需要重新云构建，直接复用已下载的 `Travelog-unsigned.ipa` 即可）。
- Sideloadly 新版官网列出了自动续签守护功能，可按其设置启用；但能否自动成功取决于电脑和工具版本，**手动续签仍然可靠**。若重新签名时提示版本冲突/无法覆盖，可先导出备份再卸载重装。
- 以后改了源码，只需推送到 GitHub `main` 分支，Actions 会自动生成新的 IPA；下载并重复第 4 步即可。版本更新若无法覆盖安装，先导出备份再卸载重装。
- 如果以后加入了 Apple Developer Program（官方标价 99 美元/年），可改走付费证书，签名有效期通常延长到约 1 年；免费路线无需付费。

## 注意事项

- **数据位置**：数据只存在 iPhone 上的 App 沙盒里。卸载 App、从备份恢复前不导出，都会失去本机内容；GitHub 推送的只是源码。请在重要操作前使用 App 内「更多 → 导出备份」。
- **数据保护模式**：若 App 启动时无法安全读取、迁移或备份原数据库，会直接进入「数据保护模式」页并拒绝一切写入。此时按页面说明先释放存储空间后完全重启 App，或选择兼容的 `.json` 备份校验并确认导入；导入写入失败时不会给出成功弹窗，也不会留下半导入的数据。
- **地图与网络**：地图使用 Apple MapKit / Core Location，不需要账号或 API Key。打开地图、搜索或反查地点名称、加载卫星或混合底图时，系统会联网向 Apple 请求地图和地点信息；只有你点「使用当前位置」时才会请求定位权限。没有网络时仍可手动输入地点文字并保存，但底图可能无法加载。0.5.0 起，旅程地图选「全部」或「行程」且有符合条件、能连线的行程时，App 通过 Apple 的 `MKDirections` 请求**驾车道路路线**，相邻行程点的起终点坐标会发送给 Apple 的路线服务；路线为道路折线，不是逐向导航，请以实时路况和道路标志为准。规划失败或部分失败会显示橙色虚线直线降级与重试；道路几何只用于本次显示，不写回行程或备份。地图相关的请求不会把旅程正文、照片或备份发给项目作者，App 没有自建后端。
- **本地提醒**：0.3.0 起的提醒完全由 iPhone 上的本地通知安排，不上传服务器。第一次启用提醒时 App 会先解释用途，只有点按继续才会触发系统权限弹窗；拒绝后仍可使用 App 其他功能。签名的同一 App 覆盖安装通常保留权限与数据，但重新签名、换签名身份或卸载重装后，iOS 可能要求再次授权、也可能不再投递旧通知；请在「我的 → 通知与提醒」核对权限与已安排数量。系统专注模式、通知摘要及用户手动拒绝权限由 iOS 管理。
- **工作流触发条件**：当前配置为推送到 `main` 自动运行，以及 Actions 页面手动 **Run workflow**。如果使用其他分支名，请在 Actions 里手动运行。
- **安全**：不要把 Apple ID 密码、双重认证验证码、GitHub 令牌写进工程文件或聊天；Sideloadly 是第三方工具，请仅从 [sideloadly.io](https://sideloadly.io/) 下载，所有凭据只在你自己电脑上输入。
- **状态**：最新 0.5.0 (6) 的 [run #10](https://github.com/Mathys374/travelog/actions/runs/50875590733)（提交 `4efc8eb`）已通过 macOS 运行器 + Xcode 16.4 云端编译，日志确认 `** BUILD SUCCEEDED **`，编译、打包、上传步骤全部成功。已解包核对 `dist\Travelog-0.5.0-unsigned.ipa`：ZIP 完整、arm64、Bundle ID `com.tozxy.travelog`、版本 `0.5.0 (6)`、最低系统 iOS 17.0，且不含内嵌描述文件或代码签名；SHA-256 `e8737d849929c12a5a9c02f2934876d3a709fbe571426e70b5c11eda54998cb7`。此前 0.4.0 (5)（[run #9](https://github.com/Mathys374/travelog/actions/runs/50871365099)）、0.3.1 (4)（[run #8](https://github.com/Mathys374/travelog/actions/runs/50866755705)）、0.3.0 (3)（[run #50862993102](https://github.com/Mathys374/travelog/actions/runs/50862993102)）与 0.2.0 (2)（[run #4](https://github.com/Mathys374/travelog/actions/runs/50851079552)）也都已通过云端编译。详细校验见仓库 [README](https://github.com/Mathys374/travelog#readme)。尚未完成的是 Windows 上的 Sideloadly 签名、真机安装和真机运行测试；本次结论来自云端编译与离线静态检查，实际道路规划效果仍需你在 iPhone 上联网实际点按确认。如果下载的是旧包，请使用本次的 `dist\Travelog-0.5.0-unsigned.ipa` 或最新运行的 Artifacts。

## 官方参考

- [GitHub Docs：GitHub-hosted runners](https://docs.github.com/en/actions/concepts/runners/github-hosted-runners)
- [GitHub Actions：手动运行工作流](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow)
- [Sideloadly 官网（要求、下载、FAQ）](https://sideloadly.io/)
- [Sideloadly 官方仓库说明](https://github.com/SideloadlyiOS/Sideloadly-Download)

最后更新：2026-12-22
