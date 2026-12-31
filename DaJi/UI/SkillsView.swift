import SwiftUI

struct SkillsView: View {
    @ObservedObject var mgr: SkillManager
    @State private var detail: Skill?

    var body: some View {
        List {
            Section("已装技能 (\(mgr.skills.count))") {
                if mgr.skills.isEmpty {
                    Text("还没有技能包，把技能目录放进 Documents/Skills/<名字>/SKILL.md")
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(mgr.skills) { sk in
                    Button {
                        detail = sk
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(sk.name).font(.headline)
                            Text(sk.description).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                }
            }
            Section {
                Button("重新扫描") { mgr.refresh() }
            }
        }
        .navigationTitle("技能包")
        .sheet(item: $detail) { sk in
            NavigationStack {
                ScrollView {
                    Text(sk.body)
                        .font(.system(.footnote, design: .monospaced))
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .navigationTitle(sk.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("关闭") { detail = nil } } }
            }
        }
    }
}
