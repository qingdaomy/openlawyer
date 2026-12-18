package com.openlawyer.android

import android.content.Context
import android.net.Uri
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.ByteArrayOutputStream
import java.io.File
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

enum class MobileTab(val title: String) {
    DASHBOARD("工作台"),
    CHAT("对话"),
    CLIENTS("客户"),
    ME("我的"),
}

enum class WorkbenchSection(val label: String, val symbol: String) {
    OVERVIEW("今日概览", "square.grid.2x2.fill"),
    CONTENT("内容获客", "megaphone.fill"),
    KNOWLEDGE("知识与技能", "books.vertical.fill"),
    SCHEDULE("今日安排", "calendar.badge.clock"),
}

sealed class Route {
    data class Chat(val assistantId: String, val isGroup: Boolean) : Route()
    data object Approvals : Route()
    data class ClientDetail(val contactId: String) : Route()
    data object Deliverables : Route()
    data object DeliverablesList : Route()
    data class Knowledge(val mode: String? = null, val query: String? = null) : Route()
    data class LegalDetail(val kind: String, val id: String) : Route()
    data object Contracts : Route()
    data class ContractDetail(val template: HubContractTemplate) : Route()
    data object Calendar : Route()
    data object Metrics : Route()
    data object Settings : Route()
    data object ProfileEdit : Route()
    data object WorkTimeline : Route()
}

data class ChatComposerSeed(
    val id: String = newId(),
    val threadId: String,
    val skillKind: String,
    val skillId: String,
    val skillName: String,
)

class AndroidState(context: Context) {
    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences("openlawyer.android", Context.MODE_PRIVATE)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    // Navigation
    var tab by mutableStateOf(MobileTab.DASHBOARD)
    val routeStack = mutableStateListOf<Route>()

    // Workbench data
    val assistants = mutableStateListOf<Assistant>()
    val contacts = mutableStateListOf<Contact>()
    val approvals = mutableStateListOf<Approval>()
    val events = mutableStateListOf<WorkEvent>()
    val matters = mutableStateListOf<Matter>()
    val messages = mutableStateListOf<ChatMessage>()
    var brief by mutableStateOf<Brief?>(null)

    var settings by mutableStateOf(AppSettings())
    var appearance by mutableStateOf(AppAppearance.from(prefs.getString("openlawyer.appearance", null)))
    var teamConfigured by mutableStateOf(false)

    val workbenchSections = mutableStateListOf<WorkbenchSection>()
    var chatThread by mutableStateOf("group")
    val pendingTasks = mutableStateMapOf<String, String>()
    val isThinking: Boolean get() = pendingTasks.isNotEmpty()
    fun isThinkingIn(thread: String): Boolean = pendingTasks.values.contains(thread)

    var toast by mutableStateOf<String?>(null)
    var selectedAssistantID by mutableStateOf<String?>(null)
    var modelTestResult by mutableStateOf("")

    var hubURL by mutableStateOf(prefs.getString("hubURL", "") ?: "")
    var hubToken by mutableStateOf(prefs.getString("hubToken", "") ?: "")
    var hubConnected by mutableStateOf(false)
    var hubStatus by mutableStateOf("未连接")
    var hubError by mutableStateOf<String?>(null)

    var contractTemplates by mutableStateOf<List<HubContractTemplate>>(emptyList())
    var contractsLoading by mutableStateOf(false)
    var socialMetrics by mutableStateOf<SocialMetricsPayload?>(null)
    val unreadThreads = mutableStateListOf<String>()
    var deliverables by mutableStateOf<List<DeliverableItem>>(emptyList())
    private var deliverablesCacheLoaded = false
    var chatSeed by mutableStateOf<ChatComposerSeed?>(null)
    var contentDraft by mutableStateOf("")
    var topicsGenerating by mutableStateOf(false)
    var avatarBitmap by mutableStateOf<Bitmap?>(null)

    private val knownMessageIDs = mutableSetOf<String>()
    private var didLoadMessages = false
    private var lastSync = 0L
    private var pollJob: Job? = null

    init {
        LegalLibrary.init(appContext)
        settings = loadLocalSettings()
        if (settings.practiceAreas == null) {
            val areas = prefs.getStringSet("openlawyer.practice_areas", null)?.toList()
            if (areas != null) settings = settings.copy(practiceAreas = areas.sorted())
        }
        loadLocal()
        loadDeliverablesCache()
        loadWorkbenchOrder()
        val localAvatar = runCatching {
            if (avatarFile().exists()) BitmapFactory.decodeFile(avatarFile().absolutePath) else null
        }.getOrNull()
        if (localAvatar != null) avatarBitmap = localAvatar
        if (brief == null) brief = buildBrief()
        if (hubURL.isNotEmpty() && hubToken.isNotEmpty()) connectHub()
    }

    private val hubClientValid: Boolean get() = hubURL.trim().isNotEmpty()

    // MARK: - Navigation

    fun selectTab(next: MobileTab) {
        tab = next
        routeStack.clear()
    }

    fun push(route: Route) {
        routeStack.add(route)
    }

    fun pop() {
        if (routeStack.isNotEmpty()) routeStack.removeAt(routeStack.lastIndex)
    }

    fun openChat(threadId: String) {
        chatThread = threadId
        unreadThreads.remove(threadId)
        tab = MobileTab.CHAT
        routeStack.clear()
        push(Route.Chat(threadId, threadId == "group"))
    }

    fun useLegalSkill(kind: String, id: String, name: String) {
        val document = assistants.firstOrNull { it.roleKey == "document" }
        val thread = document?.id ?: "document"
        chatThread = thread
        unreadThreads.remove(thread)
        chatSeed = ChatComposerSeed(threadId = thread, skillKind = kind, skillId = id, skillName = name)
        tab = MobileTab.CHAT
        routeStack.clear()
        push(Route.Chat(thread, false))
    }

    /// 工作台直接生成今日选题：统一使用 Mac 工作助理上的模型配置。
    fun generateTopics() {
        if (topicsGenerating) return
        topicsGenerating = true
        val contentId = assistants.firstOrNull { it.roleKey == "content" }?.id ?: "content"
        val areas = (settings.practiceAreas ?: prefs.getStringSet("openlawyer.practice_areas", null)?.toList() ?: emptyList()).sorted()
        val areaText = if (areas.isEmpty()) "通用法律" else areas.joinToString("、")
        val prompt = """
            我的执业方向是：$areaText。

            请给出今天 3 个短视频选题。每个选题包含：
            强钩子标题（不超过 20 字）、切入角度、核心事实、引用法条、合规边界。
            选题要能抓人，但不得编造案件或承诺结果。
        """.trimIndent()
        scope.launch {
            try {
                val reply = if (hubConnected) {
                    HubApi.send(
                        baseUrl = hubURL,
                        token = hubToken,
                        text = prompt,
                        messageId = newId(),
                        assistantId = contentId,
                        threadId = "group",
                        taskId = newId(),
                    ).text
                } else {
                    topicsGenerating = false
                    showToast("请先连接 Mac 工作助理，移动端使用 Mac 上的模型配置")
                    return@launch
                }
                val trimmedReply = reply.trim()
                if (trimmedReply.startsWith("模型调用失败") ||
                    trimmedReply.startsWith("模型未配置") ||
                    trimmedReply.contains("模型 API Key 无效") ||
                    trimmedReply.contains("模型返回 401")) {
                    topicsGenerating = false
                    showToast(trimmedReply)
                    return@launch
                }
                contentDraft = sanitizeTopics(reply)
                topicsGenerating = false
                showToast("内容助理已生成 3 个选题")
            } catch (e: Exception) {
                topicsGenerating = false
                showToast("选题生成失败：${e.message ?: "未知错误"}")
            }
        }
    }

    private fun sanitizeTopics(text: String): String {
        var result = text.trim()
        val name = settings.lawyerName.trim()
        if (name.isNotEmpty()) {
            result = result.replace(Regex("^" + Regex.escape(name) + "[，,：:\\s]*"), "")
        }
        val patterns = listOf(
            "(?:这个|该)?标题已(?:经)?锁定\\s*[：:]?\\s*",
            "(?:这个|该)?标题锁定\\s*[：:]?\\s*",
            "(?:文案|内容)已(?:经)?锁定\\s*[：:]?\\s*",
        )
        patterns.forEach { pattern -> result = result.replace(Regex(pattern), "") }
        result = result.replace(Regex("^[，,：:\\s]+"), "")
        return result.trim()
    }

    private fun loadWorkbenchOrder() {
        val saved = prefs.getString("openlawyer.workbench_order", "")
            ?.split(",")
            ?.mapNotNull { name -> WorkbenchSection.entries.firstOrNull { it.name == name } }
            ?: emptyList()
        workbenchSections.clear()
        saved.distinct().forEach { workbenchSections.add(it) }
        WorkbenchSection.entries.forEach { if (!workbenchSections.contains(it)) workbenchSections.add(it) }
    }

    private fun saveWorkbenchOrder() {
        prefs.edit().putString("openlawyer.workbench_order", workbenchSections.joinToString(",") { it.name }).apply()
    }

    fun moveWorkbenchSection(from: Int, to: Int) {
        if (from !in workbenchSections.indices) return
        val target = to.coerceIn(0, workbenchSections.lastIndex)
        if (from == target) return
        val item = workbenchSections.removeAt(from)
        workbenchSections.add(target, item)
        saveWorkbenchOrder()
    }

    // MARK: - Lawyer avatar

    private fun avatarFile(): File = File(appContext.filesDir, "avatar.png")

    private fun saveLocalAvatar(bytes: ByteArray) {
        runCatching { avatarFile().writeBytes(bytes) }
    }

    /// 优先同步本机尚未上传的头像，否则从 Mac 读取头像并缓存到本机。
    fun loadAvatarFromHub() {
        if (hubURL.isBlank() || hubToken.isBlank()) return
        val dirty = prefs.getBoolean("avatar_dirty", false)
        val localBytes = runCatching { if (avatarFile().exists()) avatarFile().readBytes() else null }.getOrNull()
        scope.launch {
            if (dirty && localBytes != null) {
                try {
                    HubApi.updateAvatar(hubURL, hubToken, localBytes)
                    prefs.edit().putBoolean("avatar_dirty", false).apply()
                } catch (_: Exception) {
                }
                return@launch
            }
            try {
                val bytes = HubApi.profileAvatar(hubURL, hubToken)
                val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return@launch
                saveLocalAvatar(bytes)
                avatarBitmap = bitmap
            } catch (_: Exception) {
                // Mac 尚未设置头像或暂时离线时，保留本机头像。
            }
        }
    }

    fun updateAvatar(imageBytes: ByteArray) {
        val original = BitmapFactory.decodeByteArray(imageBytes, 0, imageBytes.size)
        if (original == null) {
            showToast("头像处理失败")
            return
        }
        val maxSide = 512
        val ratio = minOf(1f, maxSide.toFloat() / maxOf(original.width, original.height, 1))
        val scaled = if (ratio < 1f) {
            Bitmap.createScaledBitmap(
                original,
                maxOf(1, (original.width * ratio).toInt()),
                maxOf(1, (original.height * ratio).toInt()),
                true,
            )
        } else original
        val out = ByteArrayOutputStream()
        scaled.compress(Bitmap.CompressFormat.PNG, 100, out)
        var bytes = out.toByteArray()
        if (bytes.size > 4_500_000) {
            val jpeg = ByteArrayOutputStream()
            scaled.compress(Bitmap.CompressFormat.JPEG, 88, jpeg)
            bytes = jpeg.toByteArray()
        }
        saveLocalAvatar(bytes)
        avatarBitmap = scaled
        if (!hubConnected) {
            prefs.edit().putBoolean("avatar_dirty", true).apply()
            showToast("头像已保存，连接 Mac 后会同步")
            return
        }
        scope.launch {
            try {
                HubApi.updateAvatar(hubURL, hubToken, bytes)
                prefs.edit().putBoolean("avatar_dirty", false).apply()
                showToast("头像已更新并同步到 Mac")
            } catch (e: Exception) {
                prefs.edit().putBoolean("avatar_dirty", true).apply()
                showToast("头像已保存在本机，同步 Mac 失败")
            }
        }
    }

    // MARK: - Local persistence

    private fun loadLocalSettings(): AppSettings {
        val raw = prefs.getString("settings", null) ?: return AppSettings()
        return runCatching { parseSettings(JSONObject(raw)) }.getOrElse { AppSettings() }
    }

    private fun saveLocalSettings() {
        val editor = prefs.edit().putString("settings", encodeSettings(settings).toString())
        settings.practiceAreas?.let { editor.putStringSet("openlawyer.practice_areas", it.toSet()) }
        editor.apply()
    }

    private fun loadLocal() {
        val savedAssistants = prefs.getString("local_assistants", null)
        assistants.clear()
        if (savedAssistants != null) {
            runCatching {
                val arr = JSONArray(savedAssistants)
                (0 until arr.length()).forEach { assistants.add(parseAssistant(arr.getJSONObject(it))) }
            }
        }
        if (assistants.isEmpty()) assistants.addAll(seedAssistants())
        loadList("local_contacts", contacts) { parseContact(it) }
        loadList("local_events", events) { parseEvent(it) }
        loadList("local_matters", matters) { parseMatter(it) }
        loadList("local_approvals", approvals) { parseApproval(it) }
        loadList("local_messages", messages) { parseMessage(it) }
        teamConfigured = prefs.getBoolean("team_configured", false)
    }

    private fun <T> loadList(key: String, target: MutableList<T>, parser: (JSONObject) -> T) {
        target.clear()
        val raw = prefs.getString(key, null) ?: return
        runCatching {
            val arr = JSONArray(raw)
            (0 until arr.length()).forEach { target.add(parser(arr.getJSONObject(it))) }
        }
    }

    private fun saveAssistants() {
        prefs.edit().putString("local_assistants", JSONArray().apply { assistants.forEach { put(encodeAssistant(it)) } }.toString()).apply()
    }

    private fun saveContacts() {
        prefs.edit().putString("local_contacts", JSONArray().apply { contacts.forEach { put(encodeContact(it)) } }.toString()).apply()
    }

    private fun saveEvents() {
        prefs.edit().putString("local_events", JSONArray().apply { events.forEach { put(encodeEvent(it)) } }.toString()).apply()
    }

    private fun saveMatters() {
        prefs.edit().putString("local_matters", JSONArray().apply { matters.forEach { put(encodeMatter(it)) } }.toString()).apply()
    }

    private fun saveMessages() {
        prefs.edit().putString("local_messages", JSONArray().apply { messages.forEach { put(encodeMessage(it)) } }.toString()).apply()
    }

    private fun saveApprovals() {
        val arr = JSONArray()
        approvals.forEach { a ->
            arr.put(JSONObject().apply {
                put("id", a.id); put("title", a.title); put("detail", a.detail); put("kind", a.kind)
                put("status", a.status); put("createdAt", encodeDate(a.createdAt))
                a.decidedAt?.let { put("decidedAt", encodeDate(it)) }
            })
        }
        prefs.edit().putString("local_approvals", arr.toString()).apply()
    }

    private fun loadLocalDataFromStore() {
        loadList("local_contacts", contacts) { parseContact(it) }
        loadList("local_events", events) { parseEvent(it) }
        loadList("local_matters", matters) { parseMatter(it) }
        loadList("local_approvals", approvals) { parseApproval(it) }
        loadList("local_messages", messages) { parseMessage(it) }
        loadList("local_assistants", assistants) { parseAssistant(it) }
        if (assistants.isEmpty()) assistants.addAll(seedAssistants())
        teamConfigured = prefs.getBoolean("team_configured", false)
    }

    private fun seedAssistants(): List<Assistant> = listOf(
        Assistant("chief", "chief", "小律", "sparkles", "接指令 · 分派 · 汇总", sortOrder = 0),
        Assistant("content", "content", "小媒", "megaphone.fill", "选题 · 文案 · 成片 · 发布", sortOrder = 1),
        Assistant("client", "client", "小客", "person.2.fill", "名片 · 线索 · 跟进 · 交付", sortOrder = 2),
        Assistant("document", "document", "小文", "doc.text.fill", "风格 · 配方 · 出稿 · 校验", sortOrder = 3),
        Assistant("schedule", "schedule", "小程", "calendar", "预约 · 排期 · 期限", sortOrder = 4),
        Assistant("intel", "intel", "小讯", "antenna.radiowaves.left.and.right", "新规 · 案例 · 行业热度", sortOrder = 5),
    )

    private fun buildBrief(): Brief {
        val now = System.currentTimeMillis()
        val todayEvents = events.filter { !it.isCancelled && OLDateFormat.isToday(it.start) }.sortedBy { it.start }
        val scheduleBody = if (todayEvents.isEmpty()) "今天暂无日程安排。" else todayEvents.joinToString("\n") { e ->
            val client = contacts.firstOrNull { it.id == e.contactId }?.name
            val suffix = client?.let { " · $it" } ?: ""
            val done = if (e.status == "done") "（已完成）" else ""
            "${OLDateFormat.time(e.start)}–${OLDateFormat.time(e.end)}  ${e.title}$suffix$done"
        }
        val weekEnd = OLDateFormat.startOfDay(now) + 7 * 86400_000L
        val maintenance = contacts.filter { (it.nextFollowupAt ?: Long.MAX_VALUE) <= weekEnd }
            .sortedBy { it.nextFollowupAt ?: Long.MAX_VALUE }
        val maintenanceBody = if (maintenance.isEmpty()) "未来 7 天没有到期的客户维护。" else maintenance.take(8).joinToString("\n") { c ->
            val overdue = if (c.isFollowupDue) "已到期" else OLDateFormat.shortDate(c.nextFollowupAt ?: now)
            val company = if (c.company.isEmpty()) "" else " · ${c.company}"
            "${c.name}$company  $overdue  · 每 ${c.followupCycleDays} 天维护"
        }
        val activeMatters = matters.filter { it.isActive }
        val mattersBody = if (activeMatters.isEmpty()) "暂无在办事项。" else activeMatters.take(8).joinToString("\n") { m ->
            val client = contacts.firstOrNull { it.id == m.contactId }?.name
            val owner = client?.let { " · $it" } ?: ""
            val deadline = m.nextDeadlineAt?.let { "  · 期限 ${OLDateFormat.shortDate(it)}" } ?: ""
            "${m.title}$owner  · ${m.stage}$deadline"
        }
        val pendingItems = approvals.filter { it.isPending }
        val approvalBody = if (pendingItems.isEmpty()) "暂无待处理事项。" else pendingItems.take(5).mapIndexed { i, item ->
            "${i + 1}. ${item.title}\n   ${item.detail}"
        }.joinToString("\n")
        return Brief(
            date = java.time.LocalDate.now().toString(),
            sections = listOf(
                BriefSection("今日日程", scheduleBody, "schedule"),
                BriefSection("客户维护", maintenanceBody, "maintenance"),
                BriefSection("在办事项", mattersBody, "matters"),
                BriefSection("待处理事项", approvalBody, "approval"),
            ),
            createdAt = now,
        )
    }

    // MARK: - Toasts

    fun showToast(message: String) {
        toast = message
        scope.launch {
            delay(2000)
            if (toast == message) toast = null
        }
    }

    // MARK: - Appearance

    fun changeAppearance(value: AppAppearance) {
        appearance = value
        prefs.edit().putString("openlawyer.appearance", value.raw).apply()
    }

    // MARK: - Chat

    private fun appendUnique(message: ChatMessage) {
        var incoming = message
        if (incoming.role == "assistant" && messages.any { it.id == incoming.id && it.role == "user" }) {
            incoming = incoming.copy(id = newId())
        }
        val index = messages.indexOfFirst { it.id == incoming.id }
        if (index >= 0) messages[index] = incoming else messages.add(incoming)
    }

    fun beginTask(taskId: String, thread: String) { pendingTasks[taskId] = thread }
    fun endTask(taskId: String) { pendingTasks.remove(taskId) }
    fun endAllThinking() { pendingTasks.clear() }

    fun send(
        text: String,
        imageBase64: String? = null,
        contactId: String? = null,
        taskId: String? = null,
    ) {
        val explicitTaskId = taskId
        val trimmed = text.trim()
        if (trimmed.isEmpty() && imageBase64 == null) return
        val prompt = if (trimmed.isEmpty()) "请看这张图片" else trimmed
        val skillUse = if (imageBase64 == null) LegalSkillCodec.decode(prompt) else null
        val display = when {
            skillUse != null -> skillUse.displayText
            imageBase64 == null -> prompt
            else -> "$prompt [图片]"
        }
        val thread = chatThread
        val threadMessages = messages.filter { it.threadId == thread }
        val scopedTaskId = if (!explicitTaskId.isNullOrBlank()) explicitTaskId.trim() else
            ChatTaskResolver.resolveTaskId(prompt, threadMessages, assistants)
        val taskId = scopedTaskId ?: newId()
        val messageId = if (scopedTaskId == null) taskId else newId()
        val userMessage = ChatMessage(
            id = messageId,
            role = "user",
            text = display,
            threadId = thread,
            taskId = taskId,
        )
        messages.add(userMessage)
        beginTask(taskId, thread)

        if (hubConnected) {
            scope.launch {
                try {
                    val response = HubApi.send(
                        baseUrl = hubURL,
                        token = hubToken,
                        text = prompt,
                        messageId = messageId,
                        imageBase64 = imageBase64,
                        mimeType = "image/jpeg",
                        assistantId = if (thread == "group") null else thread,
                        threadId = thread,
                        contactId = contactId,
                        taskId = taskId,
                    )
                    val reply = ChatMessage(
                        id = response.messageId,
                        role = "assistant",
                        assistantId = response.assistantId,
                        text = response.text,
                        threadId = thread,
                        taskId = taskId,
                    )
                    appendUnique(reply)
                    knownMessageIDs.add(reply.id)
                    if (tab != MobileTab.CHAT || chatThread != thread) {
                        val currentRoute = routeStack.lastOrNull()
                        if (currentRoute !is Route.Chat || currentRoute.assistantId != thread) {
                            if (!unreadThreads.contains(thread)) unreadThreads.add(thread)
                        }
                    }
                    endTask(taskId)
                    if (response.text.contains("已完成") || response.text.contains("已上线") || response.text.contains("已生成")) {
                        loadDeliverables(force = true)
                    }
                } catch (e: Exception) {
                    endTask(taskId)
                    hubConnected = false
                    hubStatus = "连接中断：${e.message ?: "未知错误"}"
                    appendUnique(
                        ChatMessage(
                            role = "assistant",
                            assistantId = "chief",
                            text = "Hub 连接中断，消息没有送达。请检查 Mac 是否在线后重连。",
                            threadId = thread,
                            taskId = taskId,
                        )
                    )
                }
            }
            return
        }

        saveMessages()
        val notice = ChatMessage(
            role = "assistant",
            assistantId = "chief",
            text = "未连接 Mac 工作助理。移动端不单独配置模型，请先在「我的 → 设置 → 连接 Mac」完成连接。",
            threadId = thread,
            taskId = taskId,
        )
        appendUnique(notice)
        saveMessages()
        endTask(taskId)
    }

    // MARK: - Approvals

    fun decide(approval: Approval, status: String) {
        approvals.removeAll { it.id == approval.id }
        if (hubConnected) {
            scope.launch {
                try {
                    HubApi.decide(hubURL, hubToken, approval.id, status)
                    refreshFromHub()
                    showToast(if (status == "approved") "已批准" else "已驳回")
                } catch (e: Exception) {
                    hubStatus = "操作失败：${e.message}"
                }
            }
            return
        }
        val idx = approvals.indexOfFirst { it.id == approval.id }
        if (idx >= 0) approvals[idx] = approval.copy(status = status, decidedAt = System.currentTimeMillis())
        saveApprovals()
        showToast(if (status == "approved") "已批准" else "已驳回")
    }

    // MARK: - Contacts / matters / events

    fun mattersFor(contactId: String): List<Matter> = matters.filter { it.contactId == contactId }

    fun addContact(contact: Contact) {
        if (hubConnected) {
            scope.launch {
                try {
                    HubApi.addContact(hubURL, hubToken, contact)
                    refreshFromHub()
                    showToast("客户已添加")
                } catch (e: Exception) {
                    hubError = "添加失败：${e.message}"
                }
            }
            return
        }
        contacts.add(contact)
        saveContacts()
        showToast("客户已添加")
    }

    fun updateContact(contact: Contact) {
        if (hubConnected) {
            scope.launch {
                try {
                    HubApi.updateContact(hubURL, hubToken, contact)
                    refreshFromHub()
                    showToast("客户资料已更新")
                } catch (e: Exception) {
                    hubError = "更新失败：${e.message}"
                }
            }
            return
        }
        val index = contacts.indexOfFirst { it.id == contact.id }
        if (index >= 0) contacts[index] = contact
        saveContacts()
        showToast("客户资料已更新")
    }

    fun recordContact(contact: Contact, note: String = "") {
        if (hubConnected) {
            scope.launch {
                try {
                    val updated = HubApi.recordContact(hubURL, hubToken, contact.id, note)
                    refreshFromHub()
                    val next = updated.nextFollowupAt?.let { OLDateFormat.date(it) } ?: "—"
                    showToast("已记录联系 · 下次维护 $next")
                } catch (e: Exception) {
                    hubError = "记录失败：${e.message}"
                }
            }
            return
        }
        val index = contacts.indexOfFirst { it.id == contact.id }
        if (index >= 0) {
            val now = System.currentTimeMillis()
            val updated = contact.copy(
                lastContactAt = now,
                nextFollowupAt = now + contact.followupCycleDays.coerceAtLeast(1) * 86400_000L,
                updatedAt = now,
            )
            contacts[index] = updated
            saveContacts()
            val next = OLDateFormat.date(updated.nextFollowupAt!!)
            showToast("已记录联系 · 下次维护 $next")
        }
    }

    fun saveMatter(matter: Matter) {
        if (hubConnected) {
            scope.launch {
                try {
                    HubApi.saveMatter(hubURL, hubToken, matter)
                    refreshFromHub()
                    showToast("事项已保存")
                } catch (e: Exception) {
                    hubError = "保存失败：${e.message}"
                }
            }
            return
        }
        val index = matters.indexOfFirst { it.id == matter.id }
        if (index >= 0) matters[index] = matter else matters.add(matter)
        saveMatters()
        showToast("事项已保存")
    }

    fun deleteMatter(matter: Matter) {
        if (hubConnected) {
            scope.launch {
                try {
                    HubApi.deleteMatter(hubURL, hubToken, matter.id)
                    refreshFromHub()
                    showToast("事项已删除")
                } catch (e: Exception) {
                    hubError = "删除失败：${e.message}"
                }
            }
            return
        }
        matters.removeAll { it.id == matter.id }
        saveMatters()
        showToast("事项已删除")
    }

    fun addEvent(event: WorkEvent) {
        if (hubConnected) {
            scope.launch {
                try {
                    HubApi.addEvent(hubURL, hubToken, event)
                    refreshFromHub()
                    showToast("已加入日历")
                } catch (e: Exception) {
                    hubError = "添加日程失败：${e.message}"
                }
            }
            return
        }
        events.add(event)
        saveEvents()
        showToast("已加入日历")
    }

    fun updateEvent(event: WorkEvent) {
        if (hubConnected) {
            scope.launch {
                try {
                    HubApi.updateEvent(hubURL, hubToken, event)
                    refreshFromHub()
                    showToast("日程已更新")
                } catch (e: Exception) {
                    hubError = "更新失败：${e.message}"
                }
            }
            return
        }
        val index = events.indexOfFirst { it.id == event.id }
        if (index >= 0) events[index] = event else events.add(event)
        saveEvents()
        showToast("日程已更新")
    }

    fun deleteEvent(event: WorkEvent) {
        if (hubConnected) {
            scope.launch {
                try {
                    HubApi.deleteEvent(hubURL, hubToken, event.id)
                    refreshFromHub()
                    showToast("日程已删除")
                } catch (e: Exception) {
                    hubError = "删除失败：${e.message}"
                }
            }
            return
        }
        events.removeAll { it.id == event.id }
        saveEvents()
        showToast("日程已删除")
    }

    // MARK: - Assistants & settings

    fun saveTeam(updated: List<Assistant>) {
        updated.forEach { a ->
            val idx = assistants.indexOfFirst { it.id == a.id }
            if (idx >= 0) assistants[idx] = a else assistants.add(a)
        }
        saveAssistants()
        teamConfigured = true
        prefs.edit().putBoolean("team_configured", true).apply()
        if (hubConnected) {
            scope.launch {
                try {
                    updated.forEach { HubApi.updateAssistant(hubURL, hubToken, it) }
                    refreshFromHub()
                } catch (_: Exception) {
                }
            }
        }
        showToast("团队设置已保存")
    }

    fun rename(assistant: Assistant, name: String) {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return
        val updated = assistant.copy(name = trimmed)
        val idx = assistants.indexOfFirst { it.id == assistant.id }
        if (idx >= 0) assistants[idx] = updated
        saveAssistants()
        if (hubConnected) {
            scope.launch {
                try {
                    HubApi.updateAssistant(hubURL, hubToken, updated)
                    refreshFromHub()
                    showToast("已重命名为「$trimmed」")
                } catch (_: Exception) {
                    showToast("已重命名为「$trimmed」")
                }
            }
        } else {
            showToast("已重命名为「$trimmed」")
        }
    }

    fun renameAssistant(assistant: Assistant, name: String) {
        val updated = assistant.copy(name = name)
        val idx = assistants.indexOfFirst { it.id == assistant.id }
        if (idx >= 0) assistants[idx] = updated
        saveAssistants()
        if (!hubConnected) return
        scope.launch {
            try {
                HubApi.updateAssistant(hubURL, hubToken, updated)
                refreshFromHub()
                showToast("助理名字已同步")
            } catch (_: Exception) {
                showToast("本机已改名，Mac 同步失败")
            }
        }
    }

    fun setTrust(assistant: Assistant, level: String) {
        val updated = assistant.copy(trustLevel = level)
        val idx = assistants.indexOfFirst { it.id == assistant.id }
        if (idx >= 0) assistants[idx] = updated
        saveAssistants()
        if (hubConnected) {
            scope.launch { runCatching { HubApi.updateAssistant(hubURL, hubToken, updated); refreshFromHub() } }
        }
    }

    fun saveSettings(syncModel: Boolean = false) {
        saveLocalSettings()
        if (!hubConnected) {
            showToast("设置已保存")
            return
        }
        val snapshot = settings
        scope.launch {
            try {
                val saved = HubApi.saveSettings(hubURL, hubToken, snapshot, syncModel = syncModel)
                settings = settings.copy(
                    lawyerName = saved.lawyerName,
                    firmName = saved.firmName,
                    baseURL = saved.baseURL,
                    model = saved.model,
                    autoPublish = saved.autoPublish,
                    dailyIntelLimit = saved.dailyIntelLimit,
                )
                saveLocalSettings()
                showToast("设置已同步到 Mac")
            } catch (_: Exception) {
                showToast("本机已保存，Mac 同步失败")
            }
        }
    }

    fun testModel() {
        modelTestResult = "正在连接…"
        val snapshot = settings
        scope.launch {
            try {
                val reply = LLMClient.complete(snapshot, "只回复 OK。", "ping")
                modelTestResult = "连接成功 · ${reply.take(30)}"
            } catch (e: Exception) {
                modelTestResult = "连接失败 · ${e.message}"
            }
        }
    }

    // MARK: - Hub

    fun connectHub() {
        val url = hubURL.trim()
        if (url.isEmpty() || !(url.startsWith("http://") || url.startsWith("https://"))) {
            hubConnected = false
            hubStatus = "未连接"
            hubError = "Hub 地址格式不正确。请重新配对，或手动填写完整地址。"
            return
        }
        hubStatus = "连接中…"
        hubError = null
        scope.launch {
            try {
                val payload = HubApi.bootstrap(url, hubToken.trim())
                applyPayload(payload)
                hubURL = url
                hubToken = hubToken.trim()
                prefs.edit().putString("hubURL", hubURL).putString("hubToken", hubToken).apply()
                hubConnected = true
                hubStatus = "已连接 · ${payload.assistants.size} 位助理"
                startPolling()
                loadContracts()
                loadMetrics()
                loadDeliverables(force = true)
                loadAvatarFromHub()
                showToast("已连接 Mac")
            } catch (e: Exception) {
                hubConnected = false
                hubStatus = "未连接"
                hubError = "连不上这台 Mac。\n\n请确认：\n1. Mac 上的 OpenLawyer 正在运行\n2. 手机与 Mac 在同一个 Tailscale 网络\n3. Mac 防火墙已允许 OpenLawyer\n\n${e.message ?: "连接失败"}"
            }
        }
    }

    fun pair(code: String) {
        val uri = runCatching { Uri.parse(code) }.getOrNull()
        if (uri == null || uri.scheme != "openlawyer" || uri.host != "pair") {
            hubError = "这不是 OpenLawyer 的绑定二维码。请在 Mac 的设置 → Hub 服务 → 绑定手机 中重新生成。"
            return
        }
        val url = uri.getQueryParameter("url")
        val token = uri.getQueryParameter("token")
        if (url.isNullOrEmpty() || token.isNullOrEmpty()) {
            hubError = "二维码缺少 Mac 地址或配对令牌，请重新生成。"
            return
        }
        hubURL = url
        hubToken = token
        connectHub()
    }

    fun disconnectHub() {
        hubConnected = false
        hubStatus = "未连接"
        pollJob?.cancel()
        loadLocalDataFromStore()
    }

    private fun startPolling() {
        pollJob?.cancel()
        pollJob = scope.launch {
            while (true) {
                delay(45_000)
                lastSync = 0L
                syncNow()
            }
        }
    }

    fun syncNow() {
        if (!hubConnected && hubURL.isEmpty()) return
        if (hubURL.isEmpty() || hubToken.isEmpty()) return
        val now = System.currentTimeMillis()
        if (now - lastSync <= 20_000) return
        lastSync = now
        scope.launch {
            refreshFromHub()
            loadMetrics()
            loadDeliverables()
            loadContracts()
        }
    }

    suspend fun refreshFromHub() {
        if (hubURL.isEmpty()) return
        try {
            val payload = HubApi.bootstrap(hubURL, hubToken)
            applyPayload(payload)
        } catch (e: Exception) {
            hubStatus = "同步失败：${e.message}"
        }
    }

    private fun applyPayload(payload: BootstrapDto) {
        assistants.clear(); assistants.addAll(payload.assistants)
        contacts.clear(); contacts.addAll(payload.contacts)
        approvals.clear(); approvals.addAll(payload.approvals)
        events.clear(); events.addAll(payload.events)
        matters.clear(); matters.addAll(payload.matters)
        brief = payload.brief ?: buildBrief()
        val loaded = payload.messages
        if (didLoadMessages) {
            for (message in loaded) {
                if (!knownMessageIDs.contains(message.id) && message.role == "assistant") {
                    if (tab != MobileTab.CHAT || chatThread != message.threadId) {
                        if (!unreadThreads.contains(message.threadId)) unreadThreads.add(message.threadId)
                    }
                }
            }
        }
        knownMessageIDs.clear()
        knownMessageIDs.addAll(loaded.map { it.id })
        didLoadMessages = true
        messages.clear(); messages.addAll(loaded)
        settings = settings.copy(
            lawyerName = payload.settings.lawyerName,
            firmName = payload.settings.firmName,
            baseURL = payload.settings.baseURL,
            model = payload.settings.model,
            apiKey = "",
            autoPublish = payload.settings.autoPublish,
            dailyIntelLimit = payload.settings.dailyIntelLimit,
            practiceAreas = payload.settings.practiceAreas ?: settings.practiceAreas,
        )
        saveLocalSettings()
    }

    // MARK: - Hub-loaded resources

    fun loadContracts() {
        if (!hubConnected) return
        contractsLoading = true
        scope.launch {
            try {
                contractTemplates = HubApi.contractTemplates(hubURL, hubToken)
                contractsLoading = false
            } catch (_: Exception) {
                contractsLoading = false
            }
        }
    }

    private fun loadDeliverablesCache() {
        val raw = prefs.getString("local_deliverables", null) ?: return
        runCatching {
            val arr = JSONArray(raw)
            deliverables = (0 until arr.length()).mapNotNull { i -> arr.optJSONObject(i)?.let { parseDeliverable(it) } }
            deliverablesCacheLoaded = true
        }
    }

    private fun saveDeliverablesCache() {
        val arr = JSONArray()
        deliverables.forEach { arr.put(encodeDeliverable(it)) }
        prefs.edit().putString("local_deliverables", arr.toString()).apply()
    }

    /// 默认优先使用本地缓存；只有首次或强制刷新时才向 Mac 拉取。
    fun loadDeliverables(force: Boolean = false) {
        if (!force && deliverablesCacheLoaded) return
        if (!hubConnected) return
        scope.launch {
            try {
                deliverables = HubApi.deliverables(hubURL, hubToken)
                deliverablesCacheLoaded = true
                saveDeliverablesCache()
            } catch (_: Exception) {
            }
        }
    }

    fun deleteDeliverable(item: DeliverableItem) {
        if (!hubConnected) {
            showToast("请先连接 Mac 后再删除")
            return
        }
        scope.launch {
            try {
                HubApi.deleteDeliverable(hubURL, hubToken, item.id)
                deliverables = deliverables.filterNot { it.id == item.id }
                saveDeliverablesCache()
                showToast("交付物已删除")
            } catch (e: Exception) {
                showToast("删除失败：${e.message ?: "未知错误"}")
            }
        }
    }

    fun loadMetrics() {
        if (!hubConnected) return
        scope.launch {
            try {
                socialMetrics = HubApi.socialMetrics(hubURL, hubToken)
            } catch (_: Exception) {
            }
        }
    }

    fun searchCases(query: String, limit: Int = 8, onResult: (Result<CaseSearchResponse>) -> Unit) {
        searchCases(CaseSearchRequest(query = query, limit = limit), onResult)
    }

    fun searchCases(request: CaseSearchRequest, onResult: (Result<CaseSearchResponse>) -> Unit) {
        if (!hubConnected) {
            onResult(Result.failure(HubException("未连接 Mac")))
            return
        }
        scope.launch {
            onResult(runCatching { HubApi.searchCases(hubURL, hubToken, request) })
        }
    }

    fun fetchCaseArticle(url: String, onResult: (Result<CaseArticleResponse>) -> Unit) {
        if (!hubConnected) {
            onResult(Result.failure(HubException("请先连接 Mac 工作助理")))
            return
        }
        scope.launch {
            onResult(runCatching { HubApi.caseArticle(hubURL, hubToken, url) })
        }
    }

    fun openCaseSearchLogin() {
        if (!hubConnected) {
            showToast("请先连接 Mac 工作助理")
            return
        }
        scope.launch {
            try {
                HubApi.openCaseSearchLogin(hubURL, hubToken)
                showToast("已让 Mac 打开中国裁判文书网登录窗口，请完成登录后重试")
            } catch (e: Exception) {
                showToast("打开登录失败：${e.message ?: "未知错误"}")
            }
        }
    }

    fun analyzeCasesWithDocument(query: String, items: List<CaseSearchItem>) {
        if (items.isEmpty()) return
        val document = assistants.firstOrNull { it.roleKey == "document" }
        val thread = document?.id ?: "document"
        selectedAssistantID = document?.id
        openChat(thread)
        val caseText = items.mapIndexed { index, item ->
            buildString {
                append("【案例 ${index + 1}】${item.title}\n")
                if (item.caseNo.isNotEmpty()) append("案号：${item.caseNo}\n")
                if (item.court.isNotEmpty()) append("法院：${item.court}\n")
                if (item.judgmentDate.isNotEmpty()) append("裁判日期：${item.judgmentDate}\n")
                if (item.procedure.isNotEmpty()) append("审理程序：${item.procedure}\n")
                if (item.reason.isNotEmpty()) append("裁判理由摘要：${item.reason}\n")
                if (item.url.isNotEmpty()) append("原文链接：${item.url}\n")
            }
        }.joinToString("\n")
        send(
            """
            请基于下列从中国裁判文书网检索到的文书进行分析总结，围绕我的检索目的：$query：
            1. 按争议焦点归组，说明哪些法院/判决支持我的观点，哪些持保留或相反态度；
            2. 指出每份文书可支持的具体裁判观点与关键事实差异，附案号、法院、日期；
            3. 仅依据下方给出的检索结果，不得编造未出现的案号、当事人、法条或裁判结论；
            4. 如果摘要信息不足以支持结论，明确标注"需打开原文核对"，不要猜测。

            $caseText
            """.trimIndent()
        )
    }

    fun searchLegal(query: String, onResult: (Result<List<LegalSearchResult>>) -> Unit) {
        if (!hubConnected) {
            onResult(Result.failure(HubException("未连接 Mac")))
            return
        }
        scope.launch {
            val result = runCatching { HubApi.searchLegal(hubURL, hubToken, query) }
            onResult(result)
        }
    }

    fun refreshOrReload() {
        if (hubConnected) {
            scope.launch {
                refreshFromHub()
                showToast("已刷新")
            }
        } else {
            loadLocalDataFromStore()
            showToast("已刷新")
        }
    }

    fun currentHubClient(): Pair<String, String>? =
        if (hubURL.trim().isNotEmpty() && hubToken.trim().isNotEmpty()) hubURL to hubToken else null
}
