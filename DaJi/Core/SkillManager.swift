import Foundation
import Combine

/// 技能管理：加载/启用/给模型注入技能清单
@MainActor
final class SkillManager: ObservableObject {
    static let shared = SkillManager()
    @Published var skills: [Skill] = []
    @Published var activeSkill: Skill?

    init() { load() }

    func load() {
        skills = SkillStore.scan()
    }

    var enabledSkills: [Skill] { skills.filter(\.enabled) }

    /// 注入到 system prompt 的技能清单（只给名字+描述+路径，正文按需读）
    func catalogPrompt() -> String {
        guard !enabledSkills.isEmpty else { return "" }
        var s = "\n\n【可用技能包】(需要时用 read_file 读取对应 SKILL.md 全文再执行)\n"
        for sk in enabledSkills {
            s += "- \(sk.name): \(sk.description)  (path: \(sk.path)/SKILL.md)\n"
        }
        return s
    }

    func skillBody(_ name: String) -> String? {
        skills.first { $0.name == name }?.body
    }

    func refresh() { load() }
}
