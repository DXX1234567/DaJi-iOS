import Foundation
import Combine

/// 设置：provider 配置 + 持久化
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var config: ProviderConfig = ProviderConfig(
        provider: .deepseek,
        apiKey: "",
        baseURL: "http://127.0.0.1:3425/v1",
        model: "workbuddy/deepseek-v4.1-flash"
    ) {
        didSet { save() }
    }

    private let key = "daji.settings.config"

    init() { load() }

    private func save() {
        if let d = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(d, forKey: key)
        }
    }

    private func load() {
        if let d = UserDefaults.standard.data(forKey: key),
           let c = try? JSONDecoder().decode(ProviderConfig.self, from: d) {
            config = c
        }
    }
}
