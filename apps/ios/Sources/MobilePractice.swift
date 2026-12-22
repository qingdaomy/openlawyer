import SwiftUI

/// 移动端「办案」入口：与 Mac 端办案保持一致的五类工作入口。
struct MobilePractice: View {
    @EnvironmentObject var state: MobileState

    private var documentThread: String {
        state.assistants.first { $0.roleKey == "document" }?.id ?? "document"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    state.selectedAssistantID = documentThread
                    state.openChatWithDraft(
                        threadId: documentThread,
                        text: "帮我做证据阅卷：整理证据材料、梳理案件事实，并生成阅卷分析。"
                    )
                } label: {
                    practiceRow(symbol: "doc.text.viewfinder", tint: MTheme.accent, title: "证据阅卷", detail: "把材料交给小文，整理证据、梳理事实并做阅卷分析")
                }
                .buttonStyle(.plain)

                Button {
                    state.selectedAssistantID = documentThread
                    state.openChatWithDraft(
                        threadId: documentThread,
                        text: "帮我做诉讼可视化：根据案件材料整理时间轴、案件看板、大事记或法律关系图。"
                    )
                } label: {
                    practiceRow(symbol: "chart.xyaxis.line", tint: MTheme.teal, title: "诉讼可视化", detail: "时间轴、案件看板、大事记、关系图、对抗图等")
                }
                .buttonStyle(.plain)

                NavigationLink {
                    MobileContracts()
                        .environmentObject(state)
                } label: {
                    practiceRow(symbol: "signature", tint: MTheme.amber, title: "合同", detail: "合同模板、范本学习与远程起草审查")
                }
                .buttonStyle(.plain)

                NavigationLink {
                    MobileContracts()
                        .environmentObject(state)
                } label: {
                    practiceRow(symbol: "square.stack.3d.up.fill", tint: MTheme.red, title: "配方", detail: "合同配方与可复用的交付模板")
                }
                .buttonStyle(.plain)

                NavigationLink {
                    MobileDeliverables()
                        .environmentObject(state)
                } label: {
                    practiceRow(symbol: "clock.arrow.circlepath", tint: MTheme.secondary, title: "出稿", detail: "历史成稿与已生成的交付成果")
                }
                .buttonStyle(.plain)

                Text("在 Mac 端完成的可视化 Word/PDF、阅卷报告等工作文件，可在「我的 → Agent 工作目录」中远程查看、下载与分享。")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(MTheme.muted)
                    .lineSpacing(3)
                    .padding(.horizontal, 2)
                    .padding(.top, 2)
            }
            .padding(16)
        }
        .background(MTheme.bg)
        .navigationTitle("办案")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }

    private func practiceRow(symbol: String, tint: Color, title: String, detail: String) -> some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.opacity(0.14))
                Image(systemName: symbol)
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(tint)
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .scaledFont(size: 13.5, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                Text(detail)
                    .scaledFont(size: 10.5)
                    .foregroundStyle(MTheme.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .scaledFont(size: 11, weight: .semibold)
                .foregroundStyle(MTheme.muted)
        }
        .padding(13)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(MTheme.panel))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(MTheme.border, lineWidth: 1))
        .contentShape(Rectangle())
    }
}
