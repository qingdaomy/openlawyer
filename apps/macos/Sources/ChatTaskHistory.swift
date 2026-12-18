import SwiftUI
import OpenLawyerCore

struct ChatTaskHistorySheet: View {
    let threadId: String
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var showArchived = false
    @State private var deleteTarget: ChatTaskSummary?

    private var threadName: String {
        if threadId == "group" { return "群聊" }
        return app.assistants.first { $0.id == threadId || $0.roleKey == threadId }?.name ?? "单聊"
    }

    private var activeTasks: [ChatTaskSummary] {
        app.chatTasks(for: threadId, archived: false)
    }

    private var archivedTasks: [ChatTaskSummary] {
        app.chatTasks(for: threadId, archived: true)
    }

    private var tasks: [ChatTaskSummary] {
        showArchived ? archivedTasks : activeTasks
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("任务记录 · \(threadName)")
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("每个任务是独立对话。可以归档旧任务、恢复归档任务，归档后也可永久删除。")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }

            Picker("", selection: $showArchived) {
                Text("进行中 (\(activeTasks.count))").tag(false)
                Text("已归档 (\(archivedTasks.count))").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 280)

            Divider().overlay(Theme.border)

            if tasks.isEmpty {
                EmptyHint(
                    symbol: showArchived ? "archivebox" : "bubble.left.and.bubble.right",
                    title: showArchived ? "还没有归档任务" : "还没有历史任务",
                    detail: showArchived
                        ? "右键或长按进行中的任务即可归档，之后可以在这里恢复或删除"
                        : "在对话中开始一个新任务后，旧任务会保存在这里"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(tasks) { task in
                            taskRow(task)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            HStack {
                Text("点击任务即可打开；右键或长按任务可归档 / 删除。")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                Spacer()
            }
        }
        .padding(18)
        .frame(width: 620, height: 620)
        .background(Theme.bg)
        .alert("删除任务", isPresented: Binding(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        )) {
            Button("取消", role: .cancel) { deleteTarget = nil }
            Button("删除", role: .destructive) {
                if let target = deleteTarget {
                    app.deleteChatTask(threadId: target.threadId, taskId: target.taskId)
                }
                deleteTarget = nil
            }
        } message: {
            Text("确认永久删除任务「\(deleteTarget?.title ?? "")」？删除后无法恢复。")
        }
    }

    private func taskRow(_ task: ChatTaskSummary) -> some View {
        let isCurrent = !task.isArchived && threadId == app.chatThread && app.activeChatTaskId == task.taskId
        return HStack(spacing: 10) {
            Button {
                if task.isArchived {
                    app.restoreChatTask(threadId: task.threadId, taskId: task.taskId)
                } else {
                    app.openChatTask(threadId: task.threadId, taskId: task.taskId)
                }
                dismiss()
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(task.title)
                            .scaledFont(size: 12.5, weight: .medium)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        if isCurrent {
                            Text("当前")
                                .scaledMono(8)
                                .foregroundStyle(Theme.accent)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Theme.accent.opacity(0.14)))
                        }
                        if task.isArchived {
                            Text("已归档")
                                .scaledMono(8)
                                .foregroundStyle(Theme.muted)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Theme.panelAlt))
                        }
                    }
                    if !task.preview.isEmpty {
                        Text(task.preview)
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    Text("\(task.updatedAt.formatted(date: .abbreviated, time: .shortened)) · \(task.messageCount) 条消息")
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if task.isArchived {
                Button("恢复") {
                    app.restoreChatTask(threadId: task.threadId, taskId: task.taskId)
                    dismiss()
                }
                .buttonStyle(GhostButtonStyle())
            } else {
                Button {
                    app.archiveChatTask(threadId: task.threadId, taskId: task.taskId)
                } label: {
                    Image(systemName: "archivebox")
                        .scaledFont(size: 11)
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.panel))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .help("归档任务")
            }

            Button {
                deleteTarget = task
            } label: {
                Image(systemName: "trash")
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.red)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Theme.panel))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("删除任务")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panel))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isCurrent ? Theme.accent.opacity(0.35) : Theme.border, lineWidth: 1)
        )
        .contextMenu {
            if task.isArchived {
                Button {
                    app.restoreChatTask(threadId: task.threadId, taskId: task.taskId)
                    dismiss()
                } label: {
                    Label("恢复任务", systemImage: "arrow.uturn.backward")
                }
            } else {
                Button {
                    app.archiveChatTask(threadId: task.threadId, taskId: task.taskId)
                } label: {
                    Label("归档任务", systemImage: "archivebox")
                }
            }
            Button(role: .destructive) {
                deleteTarget = task
            } label: {
                Label("删除任务", systemImage: "trash")
            }
        }
    }
}
