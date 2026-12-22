import Foundation

/// 高德开放平台 → 控制台 → 应用管理 → 我的应用 → 添加 Key。
/// Bundle ID 请填写 com.tozxy.travelog，并选择「iOS 平台」。
/// 云端构建：仓库 Actions Secret `AMAP_IOS_API_KEY` 会在运行器中自动替换下一行；
/// 这个公开仓库里的源码必须保持空字符串，不要把真实 Key 提交到 Git。
/// 本机 Xcode 临时开发可直接把 Key 填在下一行，但提交或推送前必须清空。
/// 地图、地点搜索、逆地理编码和公交路线共用这一个 Key。
enum AMapConfiguration {
    static let apiKey: String = ""

    static var trimmedKey: String {
        apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static var isConfigured: Bool { !trimmedKey.isEmpty }
}
