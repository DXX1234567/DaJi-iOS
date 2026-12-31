import Foundation

/// OpenAI 兼容 chat/completions 客户端，支持 SSE 流式
final class LLMClient {
    private let session: URLSession

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 120
        cfg.timeoutIntervalForResource = 600
        self.session = URLSession(configuration: cfg)
    }

    struct StreamEvent {
        var delta: String = ""
        var reasoning: String = ""
        var toolCalls: [ToolCall] = []
        var finish: String?
        var done = false
    }

    func chatStream(
        config: ProviderConfig,
        messages: [ChatMessage],
        tools: [[String: Any]]?,
        onEvent: @escaping (StreamEvent) -> Void,
        onError: @escaping (String) -> Void
    ) -> Task<Void, Never> {
        Task {
            do {
                try await streamRequest(config: config, messages: messages, tools: tools,
                                        onEvent: onEvent)
            } catch {
                onError(error.localizedDescription)
            }
        }
    }

    private func streamRequest(
        config: ProviderConfig,
        messages: [ChatMessage],
        tools: [[String: Any]]?,
        onEvent: @escaping (StreamEvent) -> Void
    ) async throws {
        var body: [String: Any] = [
            "model": config.model,
            "messages": messages.map { encode($0) },
            "stream": true,
            "temperature": config.temperature,
            "max_tokens": config.maxTokens
        ]
        if let tools, !tools.isEmpty {
            body["tools"] = tools
            body["tool_choice"] = "auto"
        }

        guard let url = URL(string: config.effectiveBaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/chat/completions") else {
            throw NSError(domain: "LLM", code: -1, userInfo: [NSLocalizedDescriptionKey: "非法 baseURL"])
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, resp) = try await session.bytes(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            var errBody = ""
            for try await line in bytes.lines { errBody += line }
            throw NSError(domain: "LLM", code: (resp as? HTTPURLResponse)?.statusCode ?? -1,
                          userInfo: [NSLocalizedDescriptionKey: "HTTP 错误: \(errBody.prefix(300))"])
        }

        var toolAcc: [Int: (id: String, name: String, args: String)] = [:]
        for try await rawLine in bytes.lines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" {
                var ev = StreamEvent(); ev.done = true
                flushTools(&toolAcc, &ev)
                onEvent(ev)
                break
            }
            guard let data = payload.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = obj["choices"] as? [[String: Any]],
                  let first = choices.first else { continue }

            var ev = StreamEvent()
            if let delta = first["delta"] as? [String: Any] {
                if let c = delta["content"] as? String { ev.delta = c }
                if let r = delta["reasoning_content"] as? String { ev.reasoning = r }
                if let tcs = delta["tool_calls"] as? [[String: Any]] {
                    for tc in tcs {
                        let idx = tc["index"] as? Int ?? 0
                        var cur = toolAcc[idx] ?? (id: "", name: "", args: "")
                        if let id = tc["id"] as? String, !id.isEmpty { cur.id = id }
                        if let fn = tc["function"] as? [String: Any] {
                            if let n = fn["name"] as? String { cur.name = n }
                            if let a = fn["arguments"] as? String { cur.args += a }
                        }
                        toolAcc[idx] = cur
                    }
                }
            }
            if let fr = first["finish_reason"] as? String { ev.finish = fr }
            if ev.finish != nil { flushTools(&toolAcc, &ev) }
            onEvent(ev)
        }
    }

    private func flushTools(_ acc: inout [Int: (id: String, name: String, args: String)], _ ev: inout StreamEvent) {
        for (_, v) in acc.sorted(by: { $0.key < $1.key }) where !v.name.isEmpty {
            ev.toolCalls.append(ToolCall(id: v.id.isEmpty ? UUID().uuidString : v.id, name: v.name, arguments: v.args))
        }
        acc.removeAll()
    }

    private func encode(_ m: ChatMessage) -> [String: Any] {
        var d: [String: Any] = ["role": m.role.rawValue]
        if let c = m.content { d["content"] = c }
        if let tc = m.toolCalls, !tc.isEmpty {
            d["tool_calls"] = tc.map { ["id": $0.id, "type": "function",
                                          "function": ["name": $0.name, "arguments": $0.arguments]] }
        }
        if let id = m.toolCallId { d["tool_call_id"] = id }
        if let n = m.name { d["name"] = n }
        return d
    }

    /// 非流式简单调用（用于标题生成、摘要等）
    func chatOnce(config: ProviderConfig, messages: [ChatMessage]) async throws -> String {
        var body: [String: Any] = [
            "model": config.model,
            "messages": messages.map { encode($0) },
            "stream": false,
            "max_tokens": config.maxTokens
        ]
        guard let url = URL(string: config.effectiveBaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/chat/completions") else {
            throw NSError(domain: "LLM", code: -1, userInfo: [NSLocalizedDescriptionKey: "非法 baseURL"])
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await session.data(for: req)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let msg = choices.first?["message"] as? [String: Any],
              let content = msg["content"] as? String else {
            throw NSError(domain: "LLM", code: -2, userInfo: [NSLocalizedDescriptionKey: "解析失败"])
        }
        return content
    }
}
