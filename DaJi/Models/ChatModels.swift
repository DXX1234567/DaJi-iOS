import Foundation

// MARK: - 消息
enum Role: String, Codable { case system, user, assistant, tool }

struct ChatMessage: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var role: Role
    var content: String?
    var toolCalls: [ToolCall]?
    var toolCallId: String?
    var name: String?
    var reasoning: String?

    init(role: Role, content: String? = nil, toolCalls: [ToolCall]? = nil,
         toolCallId: String? = nil, name: String? = nil, reasoning: String? = nil) {
        self.role = role
        self.content = content
        self.toolCalls = toolCalls
        self.toolCallId = toolCallId
        self.name = name
        self.reasoning = reasoning
    }
}

struct ToolCall: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var arguments: String
}

// MARK: - Provider
enum ProviderID: String, CaseIterable, Codable {
    case openai, deepseek, gemini, anthropic, moonshot, stepfun, minimax, xai, mimo, bailian, openrouter, custom

    var displayName: String {
        switch self {
        case .openai: return "OpenAI"
        case .deepseek: return "DeepSeek"
        case .gemini: return "Gemini"
        case .anthropic: return "Anthropic"
        case .moonshot: return "Moonshot"
        case .stepfun: return "StepFun"
        case .minimax: return "MiniMax"
        case .xai: return "xAI"
        case .mimo: return "Xiaomi MiMo"
        case .bailian: return "Bailian"
        case .openrouter: return "OpenRouter"
        case .custom: return "自定义"
        }
    }

    var baseURL: String {
        switch self {
        case .openai: return "https://api.openai.com/v1"
        case .deepseek: return "https://api.deepseek.com/v1"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta"
        case .anthropic: return "https://api.anthropic.com/v1"
        case .moonshot: return "https://api.moonshot.cn/v1"
        case .stepfun: return "https://api.stepfun.com/v1"
        case .minimax: return "https://api.minimax.cn/v1"
        case .xai: return "https://api.x.ai/v1"
        case .mimo: return "https://api.xiaomimimo.com/v1"
        case .bailian: return "https://dashscope.aliyuncs.com/compatible-mode/v1"
        case .openrouter: return "https://openrouter.ai/api/v1"
        case .custom: return ""
        }
    }

    /// OpenAI 兼容接口（绝大多数走这个）
    var isOpenAICompatible: Bool { self != .anthropic && self != .gemini }
}

struct ProviderConfig: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var provider: ProviderID
    var apiKey: String = ""
    var baseURL: String = ""
    var model: String = ""
    var temperature: Double = 0.7
    var maxTokens: Int = 4096

    var effectiveBaseURL: String {
        baseURL.isEmpty ? provider.baseURL : baseURL
    }
}
