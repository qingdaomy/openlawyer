import Foundation

// MARK: - Task-scoped chat resolution

/// 一条用户需求及其在对话中的追问、助理回复。
public struct ChatTaskSnapshot: Identifiable, Sendable {
    public var id: String { taskId }
    public var taskId: String
    public var request: ChatMessage
    public var messages: [ChatMessage]
    public var replies: [ChatMessage]
    public var lastUserMessage: ChatMessage?
    /// 最后一条用户消息之后还没有助理回复。
    public var isAwaitingReply: Bool

    public var lastReply: ChatMessage? { replies.last }
}

public enum ChatTaskResolver {
    /// 计算一条消息归属的任务 ID。
    /// 新消息直接使用 taskId；旧数据没有 taskId 时，用户消息以自身 id 为任务，
    /// 助理消息归到它之前最近的一条用户消息。
    public static func resolvedTaskId(for message: ChatMessage, in threadMessages: [ChatMessage]) -> String {
        if let taskId = message.taskId?.trimmingCharacters(in: .whitespacesAndNewlines),
           !taskId.isEmpty {
            return taskId
        }
        if message.role == "user" { return message.id }
        guard let index = threadMessages.firstIndex(where: { $0.id == message.id }) else {
            return message.id
        }
        if index > 0 {
            var fallbackUser: ChatMessage?
            for i in stride(from: index - 1, through: 0, by: -1) where threadMessages[i].role == "user" {
                if threadMessages[i].threadId == message.threadId {
                    return effectiveTaskId(forUser: threadMessages[i])
                }
                if fallbackUser == nil { fallbackUser = threadMessages[i] }
            }
            if let fallbackUser { return effectiveTaskId(forUser: fallbackUser) }
        }
        return message.id
    }

    private static func effectiveTaskId(forUser message: ChatMessage) -> String {
        if let taskId = message.taskId?.trimmingCharacters(in: .whitespacesAndNewlines),
           !taskId.isEmpty {
            return taskId
        }
        return message.id
    }

    public static func task(taskId: String, in threadMessages: [ChatMessage]) -> ChatTaskSnapshot? {
        var request: ChatMessage?
        var messages: [ChatMessage] = []
        var replies: [ChatMessage] = []
        var lastUser: ChatMessage?
        var lastUserIndex = -1

        for (index, message) in threadMessages.enumerated() {
            guard resolvedTaskId(for: message, in: threadMessages) == taskId else { continue }
            messages.append(message)
            if message.role == "user" {
                if request == nil { request = message }
                lastUser = message
                lastUserIndex = index
            } else if message.role == "assistant" {
                replies.append(message)
            }
        }
        // 删除任务根用户消息后，剩余的助理回复/追问仍属于同一任务，不能整个任务突然消失。
        guard let resolvedRequest = request ?? messages.first else { return nil }

        let awaiting: Bool
        if lastUserIndex < 0 {
            awaiting = false
        } else {
            let lastReplyIndex = threadMessages.lastIndex {
                $0.role == "assistant"
                    && resolvedTaskId(for: $0, in: threadMessages) == taskId
            }
            awaiting = lastReplyIndex == nil || lastReplyIndex! < lastUserIndex
        }

        return ChatTaskSnapshot(
            taskId: taskId,
            request: resolvedRequest,
            messages: messages,
            replies: replies,
            lastUserMessage: lastUser,
            isAwaitingReply: awaiting
        )
    }

    /// 当前线程最后一条用户消息所对应的任务。
    public static func activeTask(in threadMessages: [ChatMessage]) -> ChatTaskSnapshot? {
        if let lastUser = threadMessages.last(where: { $0.role == "user" }) {
            let taskId = effectiveTaskId(forUser: lastUser)
            if let snapshot = task(taskId: taskId, in: threadMessages) { return snapshot }
        }
        guard let last = threadMessages.last else { return nil }
        let taskId = resolvedTaskId(for: last, in: threadMessages)
        return task(taskId: taskId, in: threadMessages)
    }

    /// 同一任务里最近一次回复的助理，用于让追问继续交给同一位助理。
    public static func lastAssistantId(forTaskId taskId: String, in threadMessages: [ChatMessage]) -> String? {
        threadMessages.last { message in
            message.role == "assistant"
                && resolvedTaskId(for: message, in: threadMessages) == taskId
                && !(message.assistantId ?? "").isEmpty
        }?.assistantId
    }

    /// 根据输入内容查找它要接续的已有任务。
    /// 优先精确命中某个任务最新回复提供的快捷回复，其次处理片头片尾与确认类短回复。
    public static func resolveTaskId(
        for input: String,
        in threadMessages: [ChatMessage],
        assistants: [Assistant] = [],
        preferredTaskId: String? = nil
    ) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        var seen = Set<String>()
        var taskIds: [String] = []
        for message in threadMessages.reversed() {
            let id = resolvedTaskId(for: message, in: threadMessages)
            if seen.insert(id).inserted { taskIds.append(id) }
        }
        if let preferredTaskId, let index = taskIds.firstIndex(of: preferredTaskId) {
            taskIds.remove(at: index)
            taskIds.insert(preferredTaskId, at: 0)
        }

        // 1. 命中某个任务最新回复给出的选项，直接续到该任务。
        for taskId in taskIds {
            guard let snapshot = task(taskId: taskId, in: threadMessages),
                  !snapshot.isAwaitingReply,
                  let reply = snapshot.lastReply else { continue }
            let roleKey = assistants.first { $0.id == reply.assistantId }?.roleKey
            let options = ChatQuickReplies.suggestions(for: reply, assistantRoleKey: roleKey)
            if options.contains(trimmed) { return taskId }
            if let exact = options.first(where: { $0.count >= 2 && trimmed.contains($0) }) {
                // 避免“确认发布”误命中“确认”之类过短词
                if exact.count >= 3 || trimmed == exact { return taskId }
            }
        }

        // 2. 手动输入的“用推荐标题”“确认这版”等短追问，归到当前任务。
        let preferredSnapshot = preferredTaskId.flatMap { task(taskId: $0, in: threadMessages) }
        if let active = preferredSnapshot ?? activeTask(in: threadMessages),
           !active.isAwaitingReply,
           let reply = active.lastReply {
            let text = reply.text
            let hasTitles = text.contains("发布标题") || text.contains("推荐：")
                || text.contains("标题：") || text.contains("标题:")
                || text.contains("标题已锁定") || text.contains("标题锁定")
            let wantsTitle = trimmed.contains("推荐标题")
                || trimmed.contains("用推荐") || trimmed.contains("用备选")
                || (trimmed.contains("第") && trimmed.contains("标题"))
                || (trimmed.contains("用") && trimmed.contains("标题"))
            if hasTitles && wantsTitle { return active.taskId }
            let confirmsScript = trimmed == "确认这版" || trimmed == "确认文案"
                || trimmed == "确认分镜" || trimmed == "就按这版" || trimmed == "按这版来"
            if confirmsScript {
                let historyText = active.messages.map(\.text).joined(separator: "\n")
                if text.contains("确认这版") || text.contains("确认文案")
                    || text.contains("口播稿") || text.contains("口播文案")
                    || text.contains("分镜")
                    || historyText.contains("发布标题") || historyText.contains("推荐：")
                    || historyText.contains("口播稿") || historyText.contains("口播文案")
                    || historyText.contains("分镜") {
                    return active.taskId
                }
            }
            if text.contains("片头片尾") {
                if trimmed == "默认" || trimmed.contains("默认片头")
                    || trimmed.contains("片头：") || trimmed.contains("片头:")
                    || trimmed.contains("片尾：") || trimmed.contains("片尾:")
                    || trimmed.contains("片头") || trimmed.contains("片尾") {
                    return active.taskId
                }
            }
            if (text.contains("您是指") || text.contains("是指"))
                && (trimmed == "对" || trimmed == "是" || trimmed == "不是"
                    || trimmed.hasPrefix("对，") || trimmed.hasPrefix("不是")) {
                return active.taskId
            }
            // 工作台选题/多个候选方案后的短序号追问（“二”“第二个”“选2”等）
            // 必须继续当前任务，避免新建任务导致前面选题内容被任务隔离隐藏。
            let taskText = active.messages.map(\.text).joined(separator: "\n") + "\n" + reply.text
            let hasNumberedOptions = (taskText.contains("选题一") && taskText.contains("选题二"))
                || (taskText.contains("方案一") && taskText.contains("方案二"))
                || (taskText.contains("第一个") && taskText.contains("第二个"))
                || (text.contains("1.") && text.contains("2."))
                || (text.contains("1、") && text.contains("2、"))
                || (text.contains("一、") && text.contains("二、"))
                || (reply.quickReplies ?? []).count >= 2
            if hasNumberedOptions, isOrdinalSelection(trimmed) {
                return active.taskId
            }
            // 同一上下文中的自然追问（“我想再让你查一下……他代理……的情况”等）继续当前任务，
            // 避免新建任务把上一轮检索结果/回答从对话里隐藏掉。
            if isContextFollowUp(trimmed, active: active, reply: reply) {
                return active.taskId
            }
        }
        return nil
    }

    private static func isContextFollowUp(_ input: String, active: ChatTaskSnapshot, reply: ChatMessage) -> Bool {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 260 else { return false }
        let explicitMarkers = [
            "再查", "再帮我查", "再检索", "再搜索", "再找", "再问", "再让你", "继续查", "继续检索",
            "继续找", "继续问", "继续帮我", "接着查", "接着找", "接着问", "补充查", "补充一下",
            "进一步查", "进一步了解", "进一步核实", "顺便查", "另外查", "另外再", "另外帮我",
            "同时查", "再核实", "再确认一下", "再帮我核实", "再帮我确认", "基于刚才", "基于上面",
            "基于前面", "在此基础上", "结合刚才", "结合上面", "针对刚才", "针对上面", "前面查到",
            "上面查到", "刚才查到", "上一次", "上一轮", "前面的结果", "上面的结果", "这些案例",
            "那些案例", "上述案例", "该律师", "这位律师", "那位律师", "这个律师", "同一个律师",
            "同一律师", "他代理", "她代理", "其代理", "他委托", "她委托", "其委托", "他名下",
            "她名下", "其名下", "该公司", "这家公司", "那家公司", "同一家公司", "同一个公司",
            "上述公司", "这个案子", "该案", "此案", "同一个案子", "这个当事人", "同一个当事人",
            "回到刚才", "回到前面", "回到文案", "回到前面那个", "说回刚才", "说回前面",
            "再改一版", "改一版", "再改改", "修改一下刚才", "基于刚才那个"
        ]
        if explicitMarkers.contains(where: { text.contains($0) }) { return true }
        let prefixes = ["另外", "此外", "还有", "同时", "接着", "然后", "继续", "补充", "进一步", "顺便", "基于", "针对刚才", "针对上面", "关于刚才", "关于上面", "上述", "前面", "刚才"]
        if prefixes.contains(where: { text.hasPrefix($0) }) { return true }
        // 上一轮是裁判文书检索结果时，在这个上下文里继续发问一律留在当前任务，
        // 保证前面的检索回答与案例列表不会被新任务隐藏（需要独立新任务时点“新任务”）。
        if !(reply.caseItems ?? []).isEmpty { return true }
        return false
    }

    /// 连续对话默认续接：优先识别快捷回复/确认/追问的既有任务，否则继续当前正在进行的任务。
    /// 只有用户主动点“新任务”时上层才会强制开启新任务，避免普通追问把上一轮回答从界面隐藏。
    public static func resolveOrContinueTaskId(
        for input: String,
        in threadMessages: [ChatMessage],
        assistants: [Assistant] = []
    ) -> String? {
        if let explicit = resolveTaskId(for: input, in: threadMessages, assistants: assistants) {
            return explicit
        }
        return activeTask(in: threadMessages)?.taskId
    }

    /// 识别“一 / 二 / 2 / 第二个 / 选二 / 选题二 / 第二篇”等序号选择。
    private static func isOrdinalSelection(_ input: String) -> Bool {
        let compact = input
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        guard !compact.isEmpty, compact.count <= 12 else { return false }
        let pattern = "^(?:确认|确定|定下|就定|我?(?:想|要|选)|就|那就|还是)?(?:选择|选|要|用|按|就)?(?:第)?(?:选题|方案|标题|版)?([一二三四五六七八九十]|[1-9])(?:(?:个|条|项|篇|题)?(?:选题|方案|版)?)?(?:吧|的|就行|可以|那个)?$"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(compact.startIndex..<compact.endIndex, in: compact)
        return regex.firstMatch(in: compact, range: range) != nil
    }

    // MARK: - Cross-thread continuity

    /// 一次性计算消息 -> 任务 ID，避免每次渲染都对旧数据反复回溯。
    public static func taskIdMap(_ messages: [ChatMessage]) -> [String: String] {
        var map: [String: String] = [:]
        var lastUserByThread: [String: String] = [:]
        var lastUserGlobal: String?
        for message in messages {
            if let taskId = message.taskId?.trimmingCharacters(in: .whitespacesAndNewlines), !taskId.isEmpty {
                map[message.id] = taskId
                if message.role == "user" {
                    lastUserByThread[message.threadId] = taskId
                    lastUserGlobal = taskId
                }
            } else if message.role == "user" {
                map[message.id] = message.id
                lastUserByThread[message.threadId] = message.id
                lastUserGlobal = message.id
            } else {
                map[message.id] = lastUserByThread[message.threadId] ?? lastUserGlobal ?? message.id
            }
        }
        return map
    }

    /// 某个任务是否与指定线程关联：
    /// - 群聊：任务里有群聊消息；
    /// - 助理私聊：任务里有一条该线程消息，或有该助理在群聊/其他线程的回复。
    /// 这样群聊里 @小媒 的任务，切到小媒私聊可以继续；私聊新建任务不会污染群聊。
    public static func taskAssociated(taskId: String, threadId: String, in allMessages: [ChatMessage]) -> Bool {
        let map = taskIdMap(allMessages)
        for message in allMessages where map[message.id] == taskId {
            if message.threadId == threadId { return true }
            if threadId != "group", message.role == "assistant", message.assistantId == threadId {
                return true
            }
        }
        return false
    }

    public static func taskIds(forThread threadId: String, in allMessages: [ChatMessage]) -> [String] {
        let map = taskIdMap(allMessages)
        var associated = Set<String>()
        var ordered: [String] = []
        for message in allMessages {
            guard let taskId = map[message.id] else { continue }
            if !associated.contains(taskId) {
                let matches = message.threadId == threadId
                    || (threadId != "group" && message.role == "assistant" && message.assistantId == threadId)
                if matches {
                    associated.insert(taskId)
                    ordered.append(taskId)
                }
            }
        }
        return ordered
    }

    /// 切换线程（群聊 ↔ 助理私聊、助理之间切换）时应自动带着走的任务。
    /// 仅当当前任务与目标线程有关联时承接，私聊独立任务不会污染群聊或其他助理。
    public static func carriedTaskId(
        fromThread: String,
        toThread: String,
        activeTaskId: String?,
        in allMessages: [ChatMessage]
    ) -> String? {
        guard fromThread != toThread, let activeTaskId else { return nil }
        guard taskAssociated(taskId: activeTaskId, threadId: toThread, in: allMessages) else { return nil }
        return activeTaskId
    }

    /// 该线程默认展示/继续的任务。selection 为空字符串表示用户显式点了「新任务」，返回 nil。
    public static func activeTaskId(
        forThread threadId: String,
        selection: String?,
        archivedTaskIds: Set<String> = [],
        in allMessages: [ChatMessage]
    ) -> String? {
        if let selection {
            if selection.isEmpty { return nil }
            if !archivedTaskIds.contains(selection),
               task(taskId: selection, in: allMessages) != nil,
               taskAssociated(taskId: selection, threadId: threadId, in: allMessages) {
                return selection
            }
        }
        let map = taskIdMap(allMessages)
        var taskLatest: [String: Date] = [:]
        for message in allMessages {
            guard let taskId = map[message.id], !archivedTaskIds.contains(taskId) else { continue }
            if let current = taskLatest[taskId], current >= message.createdAt { continue }
            taskLatest[taskId] = message.createdAt
        }
        var best: (id: String, updatedAt: Date)?
        for taskId in taskIds(forThread: threadId, in: allMessages) {
            guard let updated = taskLatest[taskId] else { continue }
            if best == nil || updated >= best!.updatedAt {
                best = (taskId, updated)
            }
        }
        return best?.id
    }

    /// 模型对话使用的历史消息：同一任务内的消息优先；
    /// 新任务参考已完成的其他任务，但不把其他正在处理中的需求混进来。
    public static func history(
        for taskId: String,
        in threadMessages: [ChatMessage],
        excludingMessageId: String?,
        limit: Int = 12
    ) -> [ChatMessage] {
        var awaitingTasks = Set<String>()
        var seen = Set<String>()
        for message in threadMessages where message.role == "user" {
            let id = effectiveTaskId(forUser: message)
            if seen.insert(id).inserted,
               let snapshot = task(taskId: id, in: threadMessages),
               snapshot.isAwaitingReply {
                awaitingTasks.insert(id)
            }
        }

        let rootIndex = threadMessages.firstIndex {
            resolvedTaskId(for: $0, in: threadMessages) == taskId
        } ?? threadMessages.endIndex
        var result: [ChatMessage] = []
        for (index, message) in threadMessages.enumerated() {
            if let excludingMessageId, message.id == excludingMessageId { continue }
            let owner = resolvedTaskId(for: message, in: threadMessages)
            if owner == taskId {
                result.append(message)
            } else if index < rootIndex && !awaitingTasks.contains(owner) {
                // 仅带入当前任务发起之前已完成的其他任务；
                // 当前任务发起之后穿插的其他任务（含已完成）不混入，避免答非所问。
                result.append(message)
            }
        }
        return Array(result.suffix(limit))
    }
}

// MARK: - Quick replies

public enum ChatQuickReplies {
    public static let platformSelection = ["全部发布", "抖音", "小红书", "先不发布"]
    public static let videoReview = ["审片通过", "重做", "先不发布"]
    public static let videoScript = ["默认", "自定义片头片尾", "直接进成片", "再改一版"]
    public static let videoReady = ["直接进成片", "再改一版", "先不做"]

    public static func suggestions(for message: ChatMessage, assistantRoleKey: String? = nil) -> [String] {
        if let explicit = message.quickReplies {
            return explicit
        }
        return suggestions(for: message.text, assistantRoleKey: assistantRoleKey)
    }

    /// 判断一条助理回复是否是可直接拍摄/出片的完整口播文案。
    public static func looksLikeContentScript(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasScriptMarker = t.contains("标题：") || t.contains("标题:")
            || t.contains("发布标题") || t.contains("推荐：")
            || t.contains("口播稿") || t.contains("口播文案") || t.contains("逐字稿")
        return hasScriptMarker && t.count > 60 && !t.contains("分镜脚本") && !t.contains("请审片")
    }

    public static func suggestions(for text: String, assistantRoleKey: String? = nil) -> [String] {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)

        // 成片制作中 / 重做中
        if t.contains("开始按律师专属墨金风格制作成片")
            || t.contains("正在制作成片")
            || t.contains("重新生成一版成片")
            || t.contains("成片制作 ·") && t.contains("制作中") {
            return []
        }
        if t.contains("成片生成失败") || t.contains("没有找到可用文案") || t.contains("暂时不能出片") {
            return ["重新出文案", "换个主题", "先不做"]
        }

        // 成片完成待审片
        if t.contains("成片已生成") && (t.contains("审片") || t.contains("请审片")) {
            return videoReview
        }
        if t.contains("成片制作") && t.contains("成片已生成") {
            return videoReview
        }

        // 审片通过 / 选择发布平台
        if t.contains("审片已通过")
            || t.contains("选择要发布的平台")
            || t.contains("全部发布 /") {
            return platformSelection
        }

        // 发布中，不要再次要求确认发布
        if t.contains("发布已确认")
            || t.contains("正在上传")
            || t.contains("正在发布") {
            return []
        }

        // 发布结果
        if t.contains("多平台发布结果") || (t.contains("发布结果") && t.contains("已发布")) {
            return ["查看新媒体数据", "再做一条", "先这样"]
        }

        // 暂停 / 取消
        if t.contains("已暂停发布") {
            return ["继续发布", "先不发布"]
        }
        if t.contains("已取消") || t.contains("已结束当前内容任务") {
            return ["重新开始", "先不做"]
        }

        // 片头片尾问答
        if t.contains("片头片尾") && (t.contains("默认") || t.contains("一句")) {
            return videoScript
        }
        if t.contains("请直接发：片头") {
            return ["用默认片头片尾", "先不做"]
        }
        if t.contains("片头片尾已记录")
            || t.contains("片头用本期标题")
            || t.contains("回复「直接进成片」") {
            return videoReady
        }

        // 文案成稿（模型可能用“标题：”“发布标题”“口播稿”等等价写法）
        if looksLikeContentScript(t) {
            if t.contains("片头片尾") { return videoScript }
            return ["直接进成片", "自定义片头片尾", "再改一版"]
        }

        // 合同 / 文书
        if t.contains("已按配方")
            || (t.contains("合同编号") && t.contains("第一条"))
            || (t.contains("第一条") && (t.contains("合同") || t.contains("协议"))) {
            return ["再改一版", "检查合同风险", "先这样"]
        }

        // 文案确认 / 逐字稿 / 分镜
        if t.contains("确认文案") || (t.contains("文案") && t.contains("确认") && !t.contains("已确认")) {
            return ["确认文案", "再改一版", "先看分镜"]
        }
        if t.contains("逐字稿") || t.contains("分镜") || t.contains("第二版") || t.contains("第一版") {
            return ["确认这版", "再改一版", "先不拍"]
        }
        if (t.contains("沿用") && t.contains("文案"))
            || t.contains("直接进成片") || t.contains("先出文案") {
            return videoReady
        }
        if t.contains("替换还是") || (t.contains("是指") && t.contains("替换")) {
            return ["对，替换", "不是，各出一条", "先不出这条"]
        }

        // 审片 / 可拍 / 成片
        if t.contains("审片") && (t.contains("确认") || t.contains("通过")) {
            return videoReview
        }
        if t.contains("可拍") && !t.contains("收到") {
            return ["可拍", "再改一版", "先不拍"]
        }
        if t.contains("请审片") || t.contains("审片") || t.contains("成片") {
            return videoReview
        }

        // 选题
        if t.contains("选题") && (t.contains("1.") || t.contains("第 1")) {
            return ["按第 1 条做视频", "换一批", "先不拍"]
        }

        // 澄清 / 追问
        if t.contains("您是指") || t.contains("是指") || t.contains("是不是")
            || t.contains("是否") || t.contains("对吗") || t.contains("吗？") {
            return ["对，立刻做", "不是，我再说明", "先算了"]
        }
        if t.contains("补充") || t.contains("具体") || t.contains("没太清楚") {
            return ["我再补充一下", "先看客户", "稍后再说"]
        }

        switch assistantRoleKey {
        case "content": return ["直接出文案", "再给 3 个选题", "换一个角度"]
        case "client": return ["看客户详情", "先预览", "发跟进消息"]
        case "document": return ["直接出稿", "检查法条", "再改一版"]
        case "schedule": return ["排到明天", "加个日程", "看本周"]
        case "intel": return ["转成选题", "继续跟踪", "只看官方的"]
        default: return ["先做第一步", "帮我拆解", "看今日待办"]
        }
    }
}
