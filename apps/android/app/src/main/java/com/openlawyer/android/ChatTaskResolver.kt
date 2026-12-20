package com.openlawyer.android

// Port of packages/OpenLawyerCore/Sources/OpenLawyerCore/ChatTaskResolver.swift

data class ChatTaskSnapshot(
    val taskId: String,
    val request: ChatMessage,
    val messages: List<ChatMessage>,
    val replies: List<ChatMessage>,
    val lastUserMessage: ChatMessage?,
    val isAwaitingReply: Boolean,
) {
    val lastReply: ChatMessage? get() = replies.lastOrNull()
}

object ChatTaskResolver {
    private fun effectiveTaskIdForUser(message: ChatMessage): String {
        val id = message.taskId?.trim()
        return if (!id.isNullOrEmpty()) id else message.id
    }

    fun resolvedTaskId(message: ChatMessage, threadMessages: List<ChatMessage>): String {
        val explicit = message.taskId?.trim()
        if (!explicit.isNullOrEmpty()) return explicit
        if (message.role == "user") return message.id
        val index = threadMessages.indexOfFirst { it.id == message.id }
        if (index > 0) {
            for (i in (index - 1) downTo 0) {
                if (threadMessages[i].role == "user") return effectiveTaskIdForUser(threadMessages[i])
            }
        }
        return message.id
    }

    fun task(taskId: String, threadMessages: List<ChatMessage>): ChatTaskSnapshot? {
        var request: ChatMessage? = null
        val messages = mutableListOf<ChatMessage>()
        val replies = mutableListOf<ChatMessage>()
        var lastUser: ChatMessage? = null
        var lastUserIndex = -1

        threadMessages.forEachIndexed { index, message ->
            if (resolvedTaskId(message, threadMessages) != taskId) return@forEachIndexed
            messages.add(message)
            if (message.role == "user") {
                if (request == null) request = message
                lastUser = message
                lastUserIndex = index
            } else if (message.role == "assistant") {
                replies.add(message)
            }
        }
        val root = request ?: return null
        val lastReplyIndex = threadMessages.indexOfLast {
            it.role == "assistant" && resolvedTaskId(it, threadMessages) == taskId
        }
        val awaiting = if (lastUserIndex < 0) false else lastReplyIndex == -1 || lastReplyIndex < lastUserIndex
        return ChatTaskSnapshot(taskId, root, messages, replies, lastUser, awaiting)
    }

    fun activeTask(threadMessages: List<ChatMessage>): ChatTaskSnapshot? {
        val lastUser = threadMessages.lastOrNull { it.role == "user" } ?: return null
        return task(effectiveTaskIdForUser(lastUser), threadMessages)
    }

    fun resolveTaskId(input: String, threadMessages: List<ChatMessage>, assistants: List<Assistant>): String? {
        val trimmed = input.trim()
        if (trimmed.isEmpty()) return null
        val seen = mutableSetOf<String>()
        val taskIds = mutableListOf<String>()
        for (message in threadMessages.asReversed()) {
            if (message.role != "user") continue
            val id = effectiveTaskIdForUser(message)
            if (seen.add(id)) taskIds.add(id)
        }

        for (taskId in taskIds) {
            val snapshot = task(taskId, threadMessages) ?: continue
            if (snapshot.isAwaitingReply) continue
            val reply = snapshot.lastReply ?: continue
            val roleKey = assistants.firstOrNull { it.id == reply.assistantId }?.roleKey
            val options = ChatQuickReplies.suggestionsFor(reply, roleKey)
            if (options.contains(trimmed)) return taskId
            val exact = options.firstOrNull { it.length >= 2 && trimmed.contains(it) }
            if (exact != null && (exact.length >= 3 || trimmed == exact)) return taskId
        }

        val active = activeTask(threadMessages)
        if (active != null && !active.isAwaitingReply) {
            val reply = active.lastReply
            if (reply != null) {
                val text = reply.text
                val hasTitles = text.contains("发布标题") || text.contains("推荐：") ||
                    text.contains("标题：") || text.contains("标题:") ||
                    text.contains("标题已锁定") || text.contains("标题锁定")
                val wantsTitle = trimmed.contains("推荐标题") ||
                    trimmed.contains("用推荐") || trimmed.contains("用备选") ||
                    (trimmed.contains("第") && trimmed.contains("标题")) ||
                    (trimmed.contains("用") && trimmed.contains("标题"))
                if (hasTitles && wantsTitle) return active.taskId
                val confirmsScript = trimmed == "确认这版" || trimmed == "确认文案" ||
                    trimmed == "确认分镜" || trimmed == "就按这版" || trimmed == "按这版来"
                if (confirmsScript) {
                    val historyText = active.messages.joinToString("\n") { it.text }
                    if (text.contains("确认这版") || text.contains("确认文案") ||
                        text.contains("口播稿") || text.contains("口播文案") ||
                        text.contains("分镜") || historyText.contains("发布标题") ||
                        historyText.contains("推荐：") || historyText.contains("口播稿") ||
                        historyText.contains("口播文案") || historyText.contains("分镜")
                    ) return active.taskId
                }
                if (text.contains("片头片尾")) {
                    if (trimmed == "默认" || trimmed.contains("默认片头") ||
                        trimmed.contains("片头：") || trimmed.contains("片头:") ||
                        trimmed.contains("片尾：") || trimmed.contains("片尾:") ||
                        trimmed.contains("片头") || trimmed.contains("片尾")
                    ) return active.taskId
                }
                if ((text.contains("您是指") || text.contains("是指")) &&
                    (trimmed == "对" || trimmed == "是" || trimmed == "不是" ||
                        trimmed.startsWith("对，") || trimmed.startsWith("不是"))
                ) return active.taskId
                val taskText = active.messages.joinToString("\n") { it.text } + "\n" + text
                val hasNumberedOptions = (taskText.contains("选题一") && taskText.contains("选题二")) ||
                    (taskText.contains("方案一") && taskText.contains("方案二")) ||
                    (taskText.contains("第一个") && taskText.contains("第二个")) ||
                    (text.contains("1.") && text.contains("2.")) ||
                    (text.contains("1、") && text.contains("2、")) ||
                    (text.contains("一、") && text.contains("二、")) ||
                    (reply.quickReplies?.size ?: 0) >= 2
                if (hasNumberedOptions && isOrdinalSelection(trimmed)) return active.taskId
                if (isContextFollowUp(trimmed, reply)) return active.taskId
            }
        }
        return null
    }

    private fun isContextFollowUp(input: String, reply: ChatMessage): Boolean {
        val text = input.trim()
        if (text.isEmpty() || text.length > 260) return false
        val explicitMarkers = listOf(
            "再查", "再帮我查", "再检索", "再搜索", "再找", "再问", "再让你", "继续查", "继续检索",
            "继续找", "继续问", "继续帮我", "接着查", "接着找", "接着问", "补充查", "补充一下",
            "进一步查", "进一步了解", "进一步核实", "顺便查", "另外查", "另外再", "另外帮我",
            "同时查", "再核实", "再确认一下", "再帮我核实", "再帮我确认", "基于刚才", "基于上面",
            "基于前面", "在此基础上", "结合刚才", "结合上面", "针对刚才", "针对上面", "前面查到",
            "上面查到", "刚才查到", "上一次", "上一轮", "前面的结果", "上面的结果", "这些案例",
            "那些案例", "上述案例", "该律师", "这位律师", "那位律师", "这个律师", "同一个律师",
            "同一律师", "他代理", "她代理", "其代理", "他委托", "她委托", "其委托", "他名下",
            "她名下", "其名下", "该公司", "这家公司", "那家公司", "同一家公司", "同一个公司",
            "上述公司", "这个案子", "该案", "此案", "同一个案子", "这个当事人", "同一个当事人"
        )
        if (explicitMarkers.any { text.contains(it) }) return true
        val prefixes = listOf("另外", "此外", "还有", "同时", "接着", "然后", "继续", "补充", "进一步", "顺便", "基于", "针对刚才", "针对上面", "关于刚才", "关于上面", "上述", "前面", "刚才")
        if (prefixes.any { text.startsWith(it) }) return true
        if (isCaseSearchReply(reply)) return true
        return false
    }

    private fun isCaseSearchReply(reply: ChatMessage): Boolean {
        if (reply.text.contains("篇文书") || reply.text.contains("裁判文书网") || reply.text.contains("检索到")) return true
        val quick = reply.quickReplies ?: return false
        return quick.any { it.contains("案例") || it.contains("判例") || it.contains("检索") }
    }

    fun resolveOrContinueTaskId(input: String, threadMessages: List<ChatMessage>, assistants: List<Assistant>): String? {
        resolveTaskId(input, threadMessages, assistants)?.let { return it }
        return activeTask(threadMessages)?.taskId
    }

    private fun isOrdinalSelection(input: String): Boolean {
        val compact = input.trim().replace(Regex("\\s+"), "")
        if (compact.isEmpty() || compact.length > 12) return false
        val pattern = Regex("^(?:确认|确定|定下|就定|我?(?:想|要|选)|就|那就|还是)?(?:选择|选|要|用|按|就)?(?:第)?(?:选题|方案|标题|版)?([一二三四五六七八九十]|[1-9])(?:(?:个|条|项|篇|题)?(?:选题|方案|版)?)?(?:吧|的|就行|可以|那个)?$")
        return pattern.matches(compact)
    }

    fun history(
        taskId: String,
        threadMessages: List<ChatMessage>,
        excludingMessageId: String?,
        limit: Int = 12,
    ): List<ChatMessage> {
        val awaitingTasks = mutableSetOf<String>()
        val seen = mutableSetOf<String>()
        for (message in threadMessages) {
            if (message.role != "user") continue
            val id = effectiveTaskIdForUser(message)
            if (seen.add(id)) {
                val snapshot = task(id, threadMessages)
                if (snapshot?.isAwaitingReply == true) awaitingTasks.add(id)
            }
        }
        val rootIndex = threadMessages.indexOfFirst {
            it.role == "user" && effectiveTaskIdForUser(it) == taskId
        }.let { if (it == -1) threadMessages.size else it }
        val result = mutableListOf<ChatMessage>()
        threadMessages.forEachIndexed { index, message ->
            if (excludingMessageId != null && message.id == excludingMessageId) return@forEachIndexed
            val owner = resolvedTaskId(message, threadMessages)
            if (owner == taskId) {
                result.add(message)
            } else if (index < rootIndex && !awaitingTasks.contains(owner)) {
                result.add(message)
            }
        }
        return result.takeLast(limit)
    }
}

object ChatQuickReplies {
    val platformSelection = listOf("全部发布", "抖音", "小红书", "先不发布")
    val videoReview = listOf("审片通过", "重做", "先不发布")
    val videoScript = listOf("默认", "自定义片头片尾", "直接进成片", "再改一版")
    val videoReady = listOf("直接进成片", "再改一版", "先不做")

    fun suggestionsFor(message: ChatMessage, assistantRoleKey: String? = null): List<String> {
        message.quickReplies?.let { return it }
        return suggestionsFor(message.text, assistantRoleKey)
    }

    fun looksLikeContentScript(text: String): Boolean {
        val t = text.trim()
        val hasMarker = t.contains("标题：") || t.contains("标题:") ||
            t.contains("发布标题") || t.contains("推荐：") ||
            t.contains("口播稿") || t.contains("口播文案") || t.contains("逐字稿")
        return hasMarker && t.length > 60 && !t.contains("分镜脚本") && !t.contains("请审片")
    }

    fun suggestionsFor(text: String, assistantRoleKey: String? = null): List<String> {
        val t = text.trim()
        if (t.contains("开始按律师专属墨金风格制作成片") ||
            t.contains("正在制作成片") ||
            t.contains("重新生成一版成片") ||
            (t.contains("成片制作 ·") && t.contains("制作中"))
        ) return emptyList()
        if (t.contains("成片生成失败") || t.contains("没有找到可用文案") || t.contains("暂时不能出片")) {
            return listOf("重新出文案", "换个主题", "先不做")
        }
        if ((t.contains("成片已生成") && (t.contains("审片") || t.contains("请审片"))) ||
            (t.contains("成片制作") && t.contains("成片已生成"))
        ) return videoReview
        if (t.contains("审片已通过") || t.contains("选择要发布的平台") || t.contains("全部发布 /")) {
            return platformSelection
        }
        if (t.contains("发布已确认") || t.contains("正在上传") || t.contains("正在发布")) return emptyList()
        if (t.contains("多平台发布结果") || (t.contains("发布结果") && t.contains("已发布"))) {
            return listOf("查看新媒体数据", "再做一条", "先这样")
        }
        if (t.contains("已暂停发布")) return listOf("继续发布", "先不发布")
        if (t.contains("已取消") || t.contains("已结束当前内容任务")) return listOf("重新开始", "先不做")
        if (t.contains("片头片尾") && (t.contains("默认") || t.contains("一句"))) return videoScript
        if (t.contains("请直接发：片头")) return listOf("用默认片头片尾", "先不做")
        if (t.contains("片头片尾已记录") || t.contains("片头用本期标题") || t.contains("回复「直接进成片」")) {
            return videoReady
        }
        if (looksLikeContentScript(t)) {
            return if (t.contains("片头片尾")) videoScript else listOf("直接进成片", "自定义片头片尾", "再改一版")
        }
        if (t.contains("已按配方") || (t.contains("合同编号") && t.contains("第一条")) ||
            (t.contains("第一条") && (t.contains("合同") || t.contains("协议")))
        ) return listOf("再改一版", "检查合同风险", "先这样")
        if (t.contains("确认文案") || (t.contains("文案") && t.contains("确认") && !t.contains("已确认"))) {
            return listOf("确认文案", "再改一版", "先看分镜")
        }
        if (t.contains("逐字稿") || t.contains("分镜") || t.contains("第二版") || t.contains("第一版")) {
            return listOf("确认这版", "再改一版", "先不拍")
        }
        if ((t.contains("沿用") && t.contains("文案")) || t.contains("直接进成片") || t.contains("先出文案")) {
            return videoReady
        }
        if (t.contains("替换还是") || (t.contains("是指") && t.contains("替换"))) {
            return listOf("对，替换", "不是，各出一条", "先不出这条")
        }
        if (t.contains("审片") && (t.contains("确认") || t.contains("通过"))) return videoReview
        if (t.contains("可拍") && !t.contains("收到")) return listOf("可拍", "再改一版", "先不拍")
        if (t.contains("请审片") || t.contains("审片") || t.contains("成片")) return videoReview
        if (t.contains("选题") && (t.contains("1.") || t.contains("第 1"))) {
            return listOf("按第 1 条做视频", "换一批", "先不拍")
        }
        if (t.contains("您是指") || t.contains("是指") || t.contains("是不是") ||
            t.contains("是否") || t.contains("对吗") || t.contains("吗？")
        ) return listOf("对，立刻做", "不是，我再说明", "先算了")
        if (t.contains("补充") || t.contains("具体") || t.contains("没太清楚")) {
            return listOf("我再补充一下", "先看客户", "稍后再说")
        }
        return when (assistantRoleKey) {
            "content" -> listOf("直接出文案", "再给 3 个选题", "换一个角度")
            "client" -> listOf("看客户详情", "先预览", "发跟进消息")
            "document" -> listOf("直接出稿", "检查法条", "再改一版")
            "schedule" -> listOf("排到明天", "加个日程", "看本周")
            "intel" -> listOf("转成选题", "继续跟踪", "只看官方的")
            else -> listOf("先做第一步", "帮我拆解", "看今日待办")
        }
    }
}
