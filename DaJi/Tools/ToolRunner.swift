import Foundation
import UIKit

/// 工具定义 + 执行器（对 APK 工具清单的最小可用裁剪）
/// iOS 越狱/巨魔环境：终端走 posix_spawn，其余走系统 API
final class ToolRunner: ObservableObject {
    static let shared = ToolRunner()

    @Published var enabledTools: Set<String> = ["bash", "read_file", "write_file", "glob_files",
                                                "grep_files", "fetch_url", "web_search",
                                                "screenshot", "tap", "swipe", "type_text",
                                                "press_key", "launch_app", "open_uri",
                                                "wait", "create_note", "search_notes"]

    // MARK: - 工具 schema
    func toolSchemas() -> [[String: Any]] {
        var list: [[String: Any]] = []

        func add(_ name: String, _ desc: String, _ props: [String: Any], required: [String] = []) {
            guard enabledTools.contains(name) else { return }
            list.append([
                "type": "function",
                "function": [
                    "name": name,
                    "description": desc,
                    "parameters": ["type": "object", "properties": props, "required": required]
                ]
            ])
        }

        add("bash", "在 iOS 设备上执行 shell 命令（越狱/巨魔环境可用）",
            ["command": ["type": "string", "description": "shell 命令"]], required: ["command"])

        add("read_file", "读取文本文件",
            ["path": ["type": "string"], "max_lines": ["type": "integer"]], required: ["path"])

        add("write_file", "写入文本文件",
            ["path": ["type": "string"], "content": ["type": "string"]], required: ["path", "content"])

        add("glob_files", "按模式查找文件",
            ["pattern": ["type": "string"], "path": ["type": "string"]], required: ["pattern"])

        add("grep_files", "在文件中搜索文本",
            ["query": ["type": "string"], "path": ["type": "string"]], required: ["query"])

        add("fetch_url", "读取 HTTP(S) 网页静态正文",
            ["url": ["type": "string"], "max_chars": ["type": "integer"]], required: ["url"])

        add("web_search", "搜索公开网页",
            ["query": ["type": "string"], "max_results": ["type": "integer"]], required: ["query"])

        add("screenshot", "截图当前屏幕", [:])

        add("tap", "点击屏幕坐标（0-999 归一化）",
            ["x": ["type": "integer"], "y": ["type": "integer"]], required: ["x", "y"])

        add("swipe", "滑动屏幕（归一化坐标）",
            ["x1": ["type": "integer"], "y1": ["type": "integer"],
             "x2": ["type": "integer"], "y2": ["type": "integer"]], required: ["x1", "y1", "x2", "y2"])

        add("type_text", "向输入框写入文本",
            ["text": ["type": "string"]], required: ["text"])

        add("press_key", "按系统按键（back/home）",
            ["button": ["type": "string"]], required: ["button"])

        add("launch_app", "启动应用（越狱环境）",
            ["bundle_id": ["type": "string"]], required: ["bundle_id"])

        add("open_uri", "用系统打开 URI",
            ["uri": ["type": "string"]], required: ["uri"])

        add("wait", "等待毫秒",
            ["duration_ms": ["type": "integer"]], required: ["duration_ms"])

        add("create_note", "创建备忘录",
            ["title": ["type": "string"], "content": ["type": "string"]], required: ["content"])

        add("search_notes", "搜索备忘录",
            ["query": ["type": "string"]], required: ["query"])

        return list
    }

    // MARK: - 执行
    func execute(name: String, arguments: String) async -> String {
        guard let data = arguments.data(using: .utf8),
              let args = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return "参数解析失败: \(arguments.prefix(200))"
        }
        switch name {
        case "bash": return runShell(args["command"] as? String ?? "")
        case "read_file": return readFile(args)
        case "write_file": return writeFile(args)
        case "glob_files": return globFiles(args)
        case "grep_files": return grepFiles(args)
        case "fetch_url": return await fetchURL(args)
        case "web_search": return await webSearch(args)
        case "screenshot": return screenshot()
        case "tap": return tap(args)
        case "swipe": return swipe(args)
        case "type_text": return "iOS 下 type_text 需在应用内输入框实现，暂返回占位"
        case "press_key": return pressKey(args)
        case "launch_app": return launchApp(args)
        case "open_uri": return openURI(args)
        case "wait": return waitMs(args)
        case "create_note": return createNote(args)
        case "search_notes": return searchNotes(args)
        default: return "未知工具: \(name)"
        }
    }

    // MARK: - 工具实现
    private func runShell(_ cmd: String) -> String {
        guard !cmd.isEmpty else { return "空命令" }
        return ShellRunner.run(cmd)
    }

    private func readFile(_ a: [String: Any]) -> String {
        guard let p = a["path"] as? String else { return "缺少 path" }
        let url = URL(fileURLWithPath: p)
        guard let content = try? String(contentsOf: url, encoding: .utf8) else {
            return "读取失败: \(p)"
        }
        let lines = content.split(separator: "\n", omittingEmptySubsequences: false)
        let maxL = a["max_lines"] as? Int ?? 2000
        return lines.prefix(maxL).map(String.init).joined(separator: "\n")
    }

    private func writeFile(_ a: [String: Any]) -> String {
        guard let p = a["path"] as? String, let c = a["content"] as? String else { return "缺少 path/content" }
        do {
            let url = URL(fileURLWithPath: p)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try c.write(to: url, atomically: true, encoding: .utf8)
            return "已写入 \(p) (\(c.utf8.count) 字节)"
        } catch { return "写入失败: \(error.localizedDescription)" }
    }

    private func globFiles(_ a: [String: Any]) -> String {
        guard let pattern = a["pattern"] as? String else { return "缺少 pattern" }
        let base = a["path"] as? String ?? FileManager.default.currentDirectoryPath
        let e = FileManager.default.enumerator(atPath: base)
        var out: [String] = []
        while let f = e?.nextObject() as? String {
            if f.contains(pattern.replacingOccurrences(of: "*", with: "")) { out.append(f) }
            if out.count >= 100 { break }
        }
        return out.isEmpty ? "无匹配" : out.joined(separator: "\n")
    }

    private func grepFiles(_ a: [String: Any]) -> String {
        guard let q = a["query"] as? String else { return "缺少 query" }
        let base = a["path"] as? String ?? FileManager.default.currentDirectoryPath
        let esc = q.replacingOccurrences(of: "\"", with: "\\\"")
        let raw = ShellRunner.run("grep -rn \"\(esc)\" \(base) 2>/dev/null | head -100")
        return raw.isEmpty || raw.hasPrefix("(无输出") ? "无匹配" : String(raw.prefix(4000))
    }

    private func fetchURL(_ a: [String: Any]) async -> String {
        guard let s = a["url"] as? String, let url = URL(string: s) else { return "非法 url" }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let maxC = a["max_chars"] as? Int ?? 8000
            let text = String(data: data, encoding: .utf8) ?? ""
            return String(text.prefix(maxC))
        } catch { return "请求失败: \(error.localizedDescription)" }
    }

    private func webSearch(_ a: [String: Any]) async -> String {
        guard let q = a["query"] as? String,
              let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://duckduckgo.com/html/?q=\(enc)") else { return "缺少 query" }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let html = String(data: data, encoding: .utf8) ?? ""
            return String(html.prefix(6000))
        } catch { return "搜索失败: \(error.localizedDescription)" }
    }

    private func screenshot() -> String {
        // 越狱环境可用截图命令；非越狱返回说明
        if let path = ShellRunner.run("which screencapture 2>/dev/null").trimmingCharacters(in: .whitespacesAndNewlines) as String?, !path.isEmpty {
            return "截图工具: \(path)"
        }
        return "iOS 非越狱环境不支持屏幕截图"
    }

    private func tap(_ a: [String: Any]) -> String {
        let x = a["x"] as? Int ?? 0, y = a["y"] as? Int ?? 0
        return UIInjection.tap(x: x, y: y)
    }
    private func swipe(_ a: [String: Any]) -> String {
        let x1 = a["x1"] as? Int ?? 0, y1 = a["y1"] as? Int ?? 0
        let x2 = a["x2"] as? Int ?? 0, y2 = a["y2"] as? Int ?? 0
        let ms = a["duration_ms"] as? Int ?? 300
        return UIInjection.swipe(x1: x1, y1: y1, x2: x2, y2: y2, durationMs: ms)
    }
    private func pressKey(_ a: [String: Any]) -> String {
        let b = (a["button"] as? String ?? "").lowercased()
        switch b {
        case "home": return UIInjection.pressHome()
        case "back": return UIInjection.pressHome()
        default: return "press_key 不支持: \(b)"
        }
    }
    private func launchApp(_ a: [String: Any]) -> String {
        guard let bid = a["bundle_id"] as? String,
              let url = URL(string: "\(bid)://") else { return "缺少 bundle_id" }
        DispatchQueue.main.async { UIApplication.shared.open(url) }
        return "已尝试打开 \(bid)"
    }
    private func openURI(_ a: [String: Any]) -> String {
        guard let s = a["uri"] as? String, let url = URL(string: s) else { return "非法 uri" }
        DispatchQueue.main.async { UIApplication.shared.open(url) }
        return "已打开 \(s)"
    }
    private func waitMs(_ a: [String: Any]) -> String {
        let ms = a["duration_ms"] as? Int ?? 1000
        Thread.sleep(forTimeInterval: Double(ms) / 1000.0)
        return "已等待 \(ms)ms"
    }
    private func createNote(_ a: [String: Any]) -> String {
        let title = a["title"] as? String ?? "便签"
        let content = a["content"] as? String ?? ""
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Notes", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(title).md")
        try? content.write(to: url, atomically: true, encoding: .utf8)
        return "已保存便签: \(url.path)"
    }
    private func searchNotes(_ a: [String: Any]) -> String {
        let q = a["query"] as? String ?? ""
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Notes", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return "无便签"
        }
        var out: [String] = []
        for f in files where (try? String(contentsOf: f, encoding: .utf8))?.contains(q) == true {
            out.append(f.lastPathComponent)
        }
        return out.isEmpty ? "无匹配" : out.joined(separator: "\n")
    }
}

// MARK: - Shell 执行
enum ShellRunner {
    static func run(_ cmd: String) -> String {
        var fds: [Int32] = [0, 0]
        guard pipe(&fds) == 0 else { return "pipe failed" }
        let readFD = fds[0], writeFD = fds[1]

        var actions: posix_spawn_file_actions_t? = nil
        var attr: posix_spawnattr_t? = nil
        posix_spawn_file_actions_init(&actions)
        posix_spawnattr_init(&attr)
        posix_spawn_file_actions_addclose(&actions, readFD)
        posix_spawn_file_actions_adddup2(&actions, writeFD, STDOUT_FILENO)
        posix_spawn_file_actions_adddup2(&actions, writeFD, STDERR_FILENO)
        posix_spawn_file_actions_addclose(&actions, writeFD)

        let argvStrings = ["/bin/sh", "-c", cmd]
        let envStrings = ["PATH=/usr/bin:/bin:/usr/sbin:/sbin:/var/jb/usr/bin:/var/jb/usr/local/bin",
                          "HOME=/var/mobile", "TMPDIR=/tmp"]
        var argv: [UnsafeMutablePointer<CChar>?] = argvStrings.map { strdup($0) } + [nil]
        var envp: [UnsafeMutablePointer<CChar>?] = envStrings.map { strdup($0) } + [nil]

        var pid: pid_t = 0
        let rc = posix_spawn(&pid, "/bin/sh", &actions, &attr, &argv, &envp)

        posix_spawn_file_actions_destroy(&actions)
        posix_spawnattr_destroy(&attr)
        for p in argv { if p != nil { free(p) } }
        for p in envp { if p != nil { free(p) } }
        close(writeFD)
        guard rc == 0 else { close(readFD); return "posix_spawn failed rc=\(rc)" }

        var out = ""
        var buf = [CChar](repeating: 0, count: 8192)
        while true {
            let n = read(readFD, &buf, buf.count - 1)
            if n <= 0 { break }
            buf[Int(n)] = 0
            out += String(cString: buf)
            if out.count > 25000 { break }
        }
        close(readFD)
        var st: Int32 = 0
        waitpid(pid, &st, 0)
        if out.count > 20000 { out = String(out.prefix(20000)) + "\n...(truncated)" }
        return out.isEmpty ? "(no output)" : out
    }
}
