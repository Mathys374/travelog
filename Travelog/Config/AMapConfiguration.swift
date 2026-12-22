import Foundation

/// 高德开放平台 → 控制台 → 应用管理 → 我的应用 → 添加 Key。
/// Bundle ID 请填写 com.tozxy.travelog，并选择「iOS 平台」。
/// 只把 Key 填在下一行的引号里面，不需要改其他代码。
/// 地图、地点搜索、逆地理编码和公交路线共用这一个 Key。
enum AMapConfiguration {
    static let apiKey: String = ""

    static var trimmedKey: String {
        apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static var isConfigured: Bool { !trimmedKey.isEmpty }
}
