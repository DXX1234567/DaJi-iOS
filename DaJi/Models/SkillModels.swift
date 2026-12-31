import Foundation

/// 技能包：SKILL.md + 附带资源
struct Skill: Identifiable, Codable, Equatable, Hashable {
    var id: String { name }
    var name: String
    var description: String = ""
    var body: String = ""
    var path: String = ""
    var enabled: Bool = true

    var fileName: String { "SKILL.md" }
}

enum SkillStore {
    static var root: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Skills", isDirectory: true)
    }

    static func ensureRoot() {
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    /// 扫描目录里的每个子目录：<name>/SKILL.md
    static func scan() -> [Skill] {
        ensureRoot()
        guard let dirs = try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ) else { return [] }
        var out: [Skill] = []
        for d in dirs where (try? d.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
            let md = d.appendingPathComponent("SKILL.md")
            if let text = try? String(contentsOf: md, encoding: .utf8) {
                out.append(parse(name: d.lastPathComponent, text: text, path: d.path))
            }
        }
        return out.sorted { $0.name < $1.name }
    }

    static func parse(name: String, text: String, path: String) -> Skill {
        // front matter 简单解析：--- 之间 key: value
        var desc = ""
        var body = text
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if lines.first?.trimmingCharacters(in: .whitespaces) == "---" {
            var end = -1
            for i in 1..<lines.count where lines[i].trimmingCharacters(in: .whitespaces) == "---" {
                end = i; break
            }
            if end > 0 {
                for l in lines[1..<end] {
                    let t = l.trimmingCharacters(in: .whitespaces)
                    if t.hasPrefix("description:") {
                        desc = t.replacingOccurrences(of: "description:", with: "").trimmingCharacters(in: .whitespaces)
                    }
                }
                body = lines[(end + 1)...].joined(separator: "\n")
            }
        }
        if desc.isEmpty, let first = body.split(separator: "\n").first {
            desc = String(first).prefix(120).description
        }
        return Skill(name: name, description: desc, body: body, path: path, enabled: true)
    }

    static func readResource(skill: Skill, relative: String) -> String? {
        let p = URL(fileURLWithPath: skill.path).appendingPathComponent(relative)
        return try? String(contentsOf: p, encoding: .utf8)
    }
}
