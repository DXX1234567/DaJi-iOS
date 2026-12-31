import SwiftUI
import Combine

/// 会话状态：消息列表 + 流式 + 工具循环
@MainActor
final class ChatStore: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var isRunning = false
    @Published var streamingText = ""
    @Published var streamingReasoning = ""
    @Published var statusText = ""
    @Published var errorText: String?

    private let client = LLMClient()
    private var task: Task<Void, Never>?

    var config: ProviderConfig { AppSettings.shared.config }

    let systemPrompt = """
    你是妲己(DaJi)，一个运行在 iOS 上的 AI 助手。你可以调用工具来完成任务：
    执行 shell 命令、读写文件、搜索、截图、点击等。回答简洁直接，中文为主。
    """

    func send(_ text: String) {
        let userMsg = ChatMessage(role: .user, content: text)
        messages.append(userMsg)
        errorText = nil
        runLoop()
    }

    func fullSystemPrompt() -> String {
        systemPrompt + SkillManager.shared.catalogPrompt()
    }

    func runLoop() {
        guard !isRunning else { return }
        isRunning = true
        streamingText = ""

        streamingReasoning = ""
        statusText = "请求中…"

        let cfg = config
        var history = [ChatMessage(role: .system, content: fullSystemPrompt())] + messages
        let tools = ToolRunner.shared.toolSchemas()

        task = client.chatStream(config: cfg, messages: history, tools: tools, onEvent: { ev in
            Task { @MainActor in
                if !ev.delta.isEmpty {
                    self.streamingText += ev.delta
                    self.statusText = "回复中…"
                }
                if !ev.reasoning.isEmpty { self.streamingReasoning += ev.reasoning }

                if ev.done || (ev.finish != nil && !ev.toolCalls.isEmpty) {
                    let calls = ev.toolCalls
                    if !calls.isEmpty {
                        self.messages.append(ChatMessage(role: .assistant,
                                                         content: self.streamingText.isEmpty ? nil : self.streamingText,
                                                         toolCalls: calls,
                                                         reasoning: self.streamingReasoning.isEmpty ? nil : self.streamingReasoning))
                        self.streamingText = ""; self.streamingReasoning = ""
                        self.executeTools(calls)
                    } else if ev.done {
                        self.finishReply()
                    }
                } else if ev.finish != nil && ev.toolCalls.isEmpty && !ev.done {
                    // 有些后端只给 finish 不给 [DONE]
                }
            }
        }, onError: { err in
            Task { @MainActor in
                self.errorText = err
                self.isRunning = false
                self.statusText = ""
            }
        })
    }

    private func finishReply() {
        if !streamingText.isEmpty || !streamingReasoning.isEmpty {
            messages.append(ChatMessage(role: .assistant,
                                        content: streamingText.isEmpty ? nil : streamingText,
                                        reasoning: streamingReasoning.isEmpty ? nil : streamingReasoning))
        }
        streamingText = ""; streamingReasoning = ""
        isRunning = false
        statusText = ""
        task = nil
    }

    private func executeTools(_ calls: [ToolCall]) {
        Task {
            for call in calls {
                await MainActor.run { self.statusText = "执行工具: \(call.name)" }
                let result = await ToolRunner.shared.execute(name: call.name, arguments: call.arguments)
                await MainActor.run {
                    self.messages.append(ChatMessage(role: .tool, content: result,
                                                     toolCallId: call.id, name: call.name))
                }
            }
            await MainActor.run {
                self.statusText = "继续请求…"
                self.runLoop()
            }
        }
    }

    func stop() {
        task?.cancel()
        isRunning = false
        statusText = ""
    }

    func clear() {
        messages.removeAll()
    }
}
