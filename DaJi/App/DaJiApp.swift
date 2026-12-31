import SwiftUI

@main
struct DaJiApp: App {
    @StateObject private var settings = AppSettings.shared
    @StateObject private var chat = ChatStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(chat)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var chat: ChatStore
    @State private var input = ""
    @State private var showSettings = false
    @State private var showSkills = false
    @StateObject private var speech = SpeechRecognizer()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(chat.messages) { msg in
                                MessageRow(msg: msg)
                            }
                            if chat.isRunning || !chat.streamingText.isEmpty {
                                MessageRow(msg: ChatMessage(role: .assistant,
                                                            content: chat.streamingText,
                                                            reasoning: chat.streamingReasoning.isEmpty ? nil : "思考中…"))
                                .id("streaming")
                            }
                            if let err = chat.errorText {
                                Text("错误: \(err)")
                                    .font(.footnote)
                                    .foregroundStyle(.red)
                                    .padding(8)
                                    .background(.red.opacity(0.1))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                        .padding()
                    }
                    .onChange(of: chat.messages.count) { _, _ in
                        if let last = chat.messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }

                if !chat.statusText.isEmpty {
                    Text(chat.statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                }

                HStack(spacing: 8) {
                        // 语音输入
                        Button {
                            if speech.isRecording { speech.stop(); if !speech.transcript.isEmpty { input = speech.transcript } }
                            else { speech.requestPermission { ok in if ok { speech.start() } } }
                        } label: {
                            Image(systemName: speech.isRecording ? "mic.fill" : "mic")
                                .font(.system(size: 22))
                                .foregroundStyle(speech.isRecording ? .red : .primary)
                        }
                    TextField("给妲己发消息…", text: $input, axis: .vertical)
                        .lineLimit(1...5)
                        .padding(10)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 20))

                    if chat.isRunning {
                        Button("停") { chat.stop() }
                            .buttonStyle(.borderedProminent)
                    } else {
                        Button {
                            let t = input.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !t.isEmpty else { return }
                            input = ""
                            chat.send(t)
                        } label: {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: 30))
                        }
                        .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.bar)
            }
            .navigationTitle("妲己 DaJi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("清空") { chat.clear() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("设置") { showSettings = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("技能") { showSkills = true }
                }
            }
            .sheet(isPresented: $showSkills) {
                NavigationStack { SkillsView(mgr: .shared) }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
                    .environmentObject(settings)
            }
        }
    }
}

struct MessageRow: View {
    let msg: ChatMessage

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if msg.role == .user { Spacer(minLength: 40) }
            VStack(alignment: msg.role == .user ? .trailing : .leading, spacing: 4) {
                if let r = msg.reasoning, !r.isEmpty {
                    Text(r).font(.caption).foregroundStyle(.secondary)
                        .padding(6)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                if let c = msg.content, !c.isEmpty {
                    Text(c)
                        .textSelection(.enabled)
                        .padding(10)
                        .background(msg.role == .user ? Color.accentColor : Color(.secondarySystemBackground))
                        .foregroundStyle(msg.role == .user ? .white : .primary)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                if let tcs = msg.toolCalls {
                    ForEach(tcs) { tc in
                        Label("\(tc.name)", systemImage: "wrench.and.screwdriver")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if msg.role == .tool {
                    Text("工具结果: \(msg.content?.prefix(200) ?? "")")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            if msg.role != .user { Spacer(minLength: 40) }
        }
        .frame(maxWidth: .infinity, alignment: msg.role == .user ? .trailing : .leading)
    }
}
