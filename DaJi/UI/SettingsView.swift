import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.dismiss) var dismiss
    @State private var apiKey = ""
    @State private var baseURL = ""
    @State private var model = ""
    @State private var provider: ProviderID = .deepseek

    var body: some View {
        NavigationStack {
            Form {
                Section("模型服务商") {
                    Picker("Provider", selection: $provider) {
                        ForEach(ProviderID.allCases, id: \.self) { p in
                            Text(p.displayName).tag(p)
                        }
                    }
                    TextField("Base URL", text: $baseURL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    TextField("Model", text: $model)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    SecureField("API Key", text: $apiKey)
                }
                Section("说明") {
                    Text("Base URL 留空则用默认。可填本机反代 http://127.0.0.1:3425/v1")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        settings.config.provider = provider
                        settings.config.apiKey = apiKey
                        settings.config.baseURL = baseURL
                        settings.config.model = model
                        dismiss()
                    }
                }
            }
            .onAppear {
                provider = settings.config.provider
                apiKey = settings.config.apiKey
                baseURL = settings.config.baseURL
                model = settings.config.model
            }
        }
    }
}
