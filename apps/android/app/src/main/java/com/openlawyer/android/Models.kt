package com.openlawyer.android

import org.json.JSONArray
import org.json.JSONObject
import java.time.*
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale
import java.util.UUID

// MARK: - Swift / Hub JSON date helpers
// Foundation's default Codable Date representation is seconds since 2001-01-01.
private const val APPLE_REFERENCE_OFFSET = 978307200.0

fun parseDate(value: Any?): Long? {
    return when (value) {
        null, JSONObject.NULL -> null
        is Number -> {
            val d = value.toDouble()
            when {
                d > 100_000_000_000.0 -> d.toLong()
                d > 1_000_000_000.0 -> (d * 1000.0).toLong()
                else -> ((d + APPLE_REFERENCE_OFFSET) * 1000.0).toLong()
            }
        }
        is String -> {
            if (value.isBlank()) return null
            value.toDoubleOrNull()?.let { parseDate(it) }
                ?: runCatching { Instant.parse(value).toEpochMilli() }.getOrNull()
                ?: runCatching { LocalDateTime.parse(value).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli() }.getOrNull()
                ?: runCatching { LocalDate.parse(value).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli() }.getOrNull()
        }
        else -> null
    }
}

fun parseDateOr(value: Any?, fallback: Long = System.currentTimeMillis()): Long =
    parseDate(value) ?: fallback

fun encodeDate(ms: Long): Double = ms / 1000.0 - APPLE_REFERENCE_OFFSET

fun newId(): String = UUID.randomUUID().toString()

// MARK: - Models

data class Assistant(
    val id: String,
    val roleKey: String,
    val name: String,
    val symbol: String,
    val tagline: String,
    val trustLevel: String = "assist",
    val enabled: Boolean = true,
    val sortOrder: Int = 0,
    val currentTask: String = "",
    val nextTask: String = "",
    val lastActiveAt: Long? = null,
    val autoDays: String = "工作日",
    val autoStart: String = "09:00",
    val autoEnd: String = "18:00",
    val autoCadence: String = "每小时",
) {
    val trustLabel: String get() = if (trustLevel == "auto") "自动" else "协助"
    val autoWindowLabel: String get() = "$autoDays $autoStart–$autoEnd · $autoCadence"
}

data class Contact(
    val id: String = newId(),
    val name: String,
    val company: String = "",
    val phone: String = "",
    val wechat: String = "",
    val email: String = "",
    val type: String = "个人客户",
    val tags: String = "",
    val source: String = "手动录入",
    val note: String = "",
    val createdAt: Long = System.currentTimeMillis(),
    val stage: String = "潜在客户",
    val followupCycleDays: Int = 30,
    val lastContactAt: Long? = null,
    val nextFollowupAt: Long? = null,
    val updatedAt: Long? = null,
) {
    val displayCompany: String get() = company.ifEmpty { "—" }
    val isFollowupDue: Boolean get() = nextFollowupAt?.let { it <= System.currentTimeMillis() } ?: false
    val effectiveLastContact: Long get() = lastContactAt ?: createdAt
}

data class Matter(
    val id: String = newId(),
    val contactId: String = "",
    val title: String,
    val category: String = "其他",
    val stage: String = "在办",
    val status: String = "active",
    val court: String = "",
    val caseNo: String = "",
    val summary: String = "",
    val nextDeadlineAt: Long? = null,
    val createdAt: Long = System.currentTimeMillis(),
    val updatedAt: Long? = null,
    val closedAt: Long? = null,
) {
    val isActive: Boolean get() = status != "closed"
}

data class WorkEvent(
    val id: String = newId(),
    val title: String,
    val detail: String = "",
    val kind: String = "schedule",
    val assistantId: String = "schedule",
    val start: Long,
    val end: Long,
    val contactId: String = "",
    val matterId: String = "",
    val status: String = "scheduled",
    val location: String = "",
    val source: String = "manual",
) {
    val isDone: Boolean get() = status == "done"
    val isCancelled: Boolean get() = status == "cancelled"
}

data class Approval(
    val id: String = newId(),
    val title: String,
    val detail: String,
    val kind: String,
    val status: String = "pending",
    val createdAt: Long = System.currentTimeMillis(),
    val decidedAt: Long? = null,
) {
    val isPending: Boolean get() = status == "pending"
}

data class BriefSection(
    val title: String,
    val body: String,
    val kind: String,
)

data class Brief(
    val date: String,
    val sections: List<BriefSection>,
    val createdAt: Long,
)

data class ChatMessage(
    val id: String = newId(),
    val role: String,
    val assistantId: String? = null,
    val text: String,
    val createdAt: Long = System.currentTimeMillis(),
    val mediaPath: String? = null,
    val mediaKind: String? = null,
    val threadId: String = "group",
    val taskId: String? = null,
    val quickReplies: List<String>? = null,
)

data class AppSettings(
    val lawyerName: String = "律师",
    val firmName: String = "",
    val baseURL: String = "",
    val model: String = "",
    val apiKey: String = "",
    val autoPublish: Boolean = true,
    val dailyIntelLimit: Int = 5,
    val practiceAreas: List<String>? = null,
) {
    val isModelConfigured: Boolean
        get() = baseURL.trim().isNotEmpty() && model.trim().isNotEmpty() && apiKey.trim().isNotEmpty()
}

data class ClientActivity(
    val id: String,
    val contactId: String,
    val kind: String,
    val title: String,
    val detail: String,
    val createdAt: Long,
)

data class DeliverableItem(
    val id: String,
    val type: String,
    val title: String,
    val path: String? = null,
    val url: String? = null,
    val contactId: String? = null,
    val createdAt: Long = System.currentTimeMillis(),
)

data class HubContractField(
    val key: String,
    val label: String,
    val placeholder: String,
    val multiline: Boolean,
)

data class HubContractSection(
    val heading: String,
    val guidance: String,
)

data class HubContractTemplate(
    val id: String,
    val name: String,
    val category: String,
    val summary: String,
    val fields: List<HubContractField>,
    val sections: List<HubContractSection>,
    val checklist: List<String>,
    val recipeText: String,
    val source: String,
)

data class HubMetricStats(
    val playCount: Int = 0,
    val commentCount: Int = 0,
    val diggCount: Int = 0,
    val shareCount: Int = 0,
    val collectCount: Int = 0,
)

data class HubMetricItem(
    val awemeId: String,
    val desc: String,
    val createTime: Long,
    val stats: HubMetricStats,
) {
    val id: String get() = awemeId
}

data class HubMetricSnapshot(
    val ts: Long,
    val items: List<HubMetricItem>,
)

data class HubPlatformSession(
    val platform: String,
    val loggedIn: Boolean,
    val reason: String,
    val url: String? = null,
    val checkedAt: Long? = null,
)

data class SocialMetricsPayload(
    val latest: HubMetricSnapshot? = null,
    val previous: HubMetricSnapshot? = null,
    val platforms: List<SocialBinding> = emptyList(),
    val byPlatform: Map<String, HubMetricSnapshot> = emptyMap(),
    val sessions: List<HubPlatformSession> = emptyList(),
)

data class SocialBinding(
    val platform: String,
    val handle: String = "",
    val boundAt: Long = System.currentTimeMillis(),
)

data class LegalSearchResult(
    val lawName: String,
    val articleNo: String,
    val text: String,
    val status: String,
)

data class LegalSkillSource(
    val name: String,
    val url: String,
    val commit: String,
    val commitDate: String,
    val license: String,
    val copyright: String,
)

data class LegalSkill(
    val id: String,
    val name: String,
    val category: String,
    val categoryName: String,
    val summary: String,
    val description: String,
    val body: String,
    val scripts: List<String>,
    val references: List<String>,
    val hasEvals: Boolean,
    val source: LegalSkillSource?,
) {
    val searchText: String
        get() = listOf(id, name, categoryName, summary, description, body).joinToString("\n").lowercase()
}

data class LegalExpert(
    val id: String,
    val name: String,
    val category: String,
    val categoryName: String,
    val summary: String,
    val description: String,
    val body: String,
    val skillIds: List<String>,
    val skillNames: List<String>,
) {
    val searchText: String
        get() = (listOf(id, name, categoryName, summary, description, body) + skillIds + skillNames)
            .joinToString("\n").lowercase()
}

data class LegalCatalog(
    val version: Int,
    val source: LegalSkillSource,
    val skills: List<LegalSkill>,
    val experts: List<LegalExpert>,
)

// MARK: - Parsers

private fun JSONObject.str(key: String, def: String = ""): String =
    if (has(key) && !isNull(key)) optString(key, def) else def

private fun JSONObject.optIntOr(key: String, def: Int): Int =
    if (has(key) && !isNull(key)) optInt(key, def) else def

private fun JSONObject.optBoolOr(key: String, def: Boolean): Boolean =
    if (has(key) && !isNull(key)) optBoolean(key, def) else def

private fun JSONObject.strList(key: String): List<String> {
    if (!has(key) || isNull(key)) return emptyList()
    val a = optJSONArray(key) ?: return emptyList()
    return (0 until a.length()).mapNotNull { i -> a.optString(i).takeIf { it.isNotEmpty() } }
}

fun parseAssistant(o: JSONObject) = Assistant(
    id = o.getString("id"),
    roleKey = o.str("roleKey", "chief"),
    name = o.getString("name"),
    symbol = o.str("symbol", "sparkles"),
    tagline = o.str("tagline"),
    trustLevel = o.str("trustLevel", "assist"),
    enabled = o.optBoolOr("enabled", true),
    sortOrder = o.optIntOr("sortOrder", 0),
    currentTask = o.str("currentTask"),
    nextTask = o.str("nextTask"),
    lastActiveAt = parseDate(o.opt("lastActiveAt")),
    autoDays = o.str("autoDays", "工作日"),
    autoStart = o.str("autoStart", "09:00"),
    autoEnd = o.str("autoEnd", "18:00"),
    autoCadence = o.str("autoCadence", "每小时"),
)

fun encodeAssistant(a: Assistant): JSONObject = JSONObject().apply {
    put("id", a.id)
    put("roleKey", a.roleKey)
    put("name", a.name)
    put("symbol", a.symbol)
    put("tagline", a.tagline)
    put("trustLevel", a.trustLevel)
    put("enabled", a.enabled)
    put("sortOrder", a.sortOrder)
    put("currentTask", a.currentTask)
    put("nextTask", a.nextTask)
    a.lastActiveAt?.let { put("lastActiveAt", encodeDate(it)) }
    put("autoDays", a.autoDays)
    put("autoStart", a.autoStart)
    put("autoEnd", a.autoEnd)
    put("autoCadence", a.autoCadence)
}

fun parseContact(o: JSONObject): Contact {
    val createdAt = parseDateOr(o.opt("createdAt"))
    val last = parseDate(o.opt("lastContactAt"))
    val next = parseDate(o.opt("nextFollowupAt")) ?: run {
        val base = last ?: createdAt
        base + o.optIntOr("followupCycleDays", 30).coerceAtLeast(1) * 86400_000L
    }
    return Contact(
        id = o.str("id", newId()),
        name = o.str("name"),
        company = o.str("company"),
        phone = o.str("phone"),
        wechat = o.str("wechat"),
        email = o.str("email"),
        type = o.str("type", "个人客户"),
        tags = o.str("tags"),
        source = o.str("source", "手动录入"),
        note = o.str("note"),
        createdAt = createdAt,
        stage = o.str("stage", "潜在客户"),
        followupCycleDays = o.optIntOr("followupCycleDays", 30).coerceAtLeast(1),
        lastContactAt = last,
        nextFollowupAt = next,
        updatedAt = parseDate(o.opt("updatedAt")) ?: createdAt,
    )
}

fun encodeContact(c: Contact): JSONObject = JSONObject().apply {
    put("id", c.id)
    put("name", c.name)
    put("company", c.company)
    put("phone", c.phone)
    put("wechat", c.wechat)
    put("email", c.email)
    put("type", c.type)
    put("tags", c.tags)
    put("source", c.source)
    put("note", c.note)
    put("createdAt", encodeDate(c.createdAt))
    put("stage", c.stage)
    put("followupCycleDays", c.followupCycleDays)
    c.lastContactAt?.let { put("lastContactAt", encodeDate(it)) }
    c.nextFollowupAt?.let { put("nextFollowupAt", encodeDate(it)) }
    put("updatedAt", encodeDate(c.updatedAt ?: c.createdAt))
}

fun parseMatter(o: JSONObject): Matter = Matter(
    id = o.str("id", newId()),
    contactId = o.str("contactId"),
    title = o.str("title"),
    category = o.str("category", "其他"),
    stage = o.str("stage", "在办"),
    status = o.str("status", "active"),
    court = o.str("court"),
    caseNo = o.str("caseNo"),
    summary = o.str("summary"),
    nextDeadlineAt = parseDate(o.opt("nextDeadlineAt")),
    createdAt = parseDateOr(o.opt("createdAt")),
    updatedAt = parseDate(o.opt("updatedAt")),
    closedAt = parseDate(o.opt("closedAt")),
)

fun encodeMatter(m: Matter): JSONObject = JSONObject().apply {
    put("id", m.id)
    put("contactId", m.contactId)
    put("title", m.title)
    put("category", m.category)
    put("stage", m.stage)
    put("status", m.status)
    put("court", m.court)
    put("caseNo", m.caseNo)
    put("summary", m.summary)
    m.nextDeadlineAt?.let { put("nextDeadlineAt", encodeDate(it)) }
    put("createdAt", encodeDate(m.createdAt))
    put("updatedAt", encodeDate(m.updatedAt ?: m.createdAt))
    m.closedAt?.let { put("closedAt", encodeDate(it)) }
}

fun parseEvent(o: JSONObject): WorkEvent = WorkEvent(
    id = o.str("id", newId()),
    title = o.str("title"),
    detail = o.str("detail"),
    kind = o.str("kind", "schedule"),
    assistantId = o.str("assistantId", "schedule"),
    start = parseDateOr(o.opt("start")),
    end = parseDateOr(o.opt("end")),
    contactId = o.str("contactId"),
    matterId = o.str("matterId"),
    status = o.str("status", "scheduled"),
    location = o.str("location"),
    source = o.str("source", "manual"),
)

fun encodeEvent(e: WorkEvent): JSONObject = JSONObject().apply {
    put("id", e.id)
    put("title", e.title)
    put("detail", e.detail)
    put("kind", e.kind)
    put("assistantId", e.assistantId)
    put("start", encodeDate(e.start))
    put("end", encodeDate(e.end))
    put("contactId", e.contactId)
    put("matterId", e.matterId)
    put("status", e.status)
    put("location", e.location)
    put("source", e.source)
}

fun parseApproval(o: JSONObject): Approval = Approval(
    id = o.str("id", newId()),
    title = o.str("title"),
    detail = o.str("detail"),
    kind = o.str("kind"),
    status = o.str("status", "pending"),
    createdAt = parseDateOr(o.opt("createdAt")),
    decidedAt = parseDate(o.opt("decidedAt")),
)

fun parseBrief(o: JSONObject?): Brief? {
    if (o == null) return null
    val arr = o.optJSONArray("sections") ?: JSONArray()
    val sections = (0 until arr.length()).mapNotNull { i ->
        val s = arr.optJSONObject(i) ?: return@mapNotNull null
        BriefSection(s.str("title"), s.str("body"), s.str("kind"))
    }
    return Brief(
        date = o.str("date"),
        sections = sections,
        createdAt = parseDateOr(o.opt("createdAt")),
    )
}

fun parseMessage(o: JSONObject): ChatMessage = ChatMessage(
    id = o.str("id", newId()),
    role = o.str("role", "assistant"),
    assistantId = o.str("assistantId").takeIf { it.isNotEmpty() },
    text = o.str("text"),
    createdAt = parseDateOr(o.opt("createdAt")),
    mediaPath = o.str("mediaPath").takeIf { it.isNotEmpty() },
    mediaKind = o.str("mediaKind").takeIf { it.isNotEmpty() },
    threadId = o.str("threadId", "group"),
    taskId = o.str("taskId").takeIf { it.isNotEmpty() },
    quickReplies = if (o.has("quickReplies") && !o.isNull("quickReplies")) o.strList("quickReplies") else null,
)

fun encodeMessage(m: ChatMessage): JSONObject = JSONObject().apply {
    put("id", m.id)
    put("role", m.role)
    m.assistantId?.let { put("assistantId", it) }
    put("text", m.text)
    put("createdAt", encodeDate(m.createdAt))
    m.mediaPath?.let { put("mediaPath", it) }
    m.mediaKind?.let { put("mediaKind", it) }
    put("threadId", m.threadId)
    m.taskId?.let { put("taskId", it) }
    m.quickReplies?.let { arr -> put("quickReplies", JSONArray(arr)) }
}

fun parseSettings(o: JSONObject): AppSettings = AppSettings(
    lawyerName = o.str("lawyerName", "律师"),
    firmName = o.str("firmName"),
    baseURL = o.str("baseURL"),
    model = o.str("model"),
    apiKey = o.str("apiKey"),
    autoPublish = o.optBoolOr("autoPublish", true),
    dailyIntelLimit = o.optIntOr("dailyIntelLimit", 5),
    practiceAreas = if (o.has("practiceAreas") && !o.isNull("practiceAreas")) o.strList("practiceAreas") else null,
)

fun encodeSettings(s: AppSettings): JSONObject = JSONObject().apply {
    put("lawyerName", s.lawyerName)
    put("firmName", s.firmName)
    put("baseURL", s.baseURL)
    put("model", s.model)
    put("apiKey", s.apiKey)
    put("autoPublish", s.autoPublish)
    put("dailyIntelLimit", s.dailyIntelLimit)
    s.practiceAreas?.let { put("practiceAreas", JSONArray(it)) }
}

fun encodeDeliverable(d: DeliverableItem): JSONObject = JSONObject().apply {
    put("id", d.id)
    put("type", d.type)
    put("title", d.title)
    d.path?.let { put("path", it) }
    d.url?.let { put("url", it) }
    d.contactId?.let { put("contactId", it) }
    put("createdAt", encodeDate(d.createdAt))
}


data class CaseSearchItem(
    val id: String,
    val title: String,
    val court: String = "",
    val caseNo: String = "",
    val judgmentDate: String = "",
    val procedure: String = "",
    val reason: String = "",
    val tags: List<String> = emptyList(),
    val url: String = "",
    val source: String = "中国裁判文书网",
)

data class HotTopicItem(
    val id: String,
    val platform: String,
    val platformName: String,
    val title: String,
    val snippet: String = "",
    val url: String = "",
)

data class HotTopicsResponse(
    val ok: Boolean,
    val text: String = "",
    val hotTopics: List<HotTopicItem> = emptyList(),
    val message: String = "",
)

fun parseHotTopicsResponse(root: JSONObject): HotTopicsResponse {
    val arr = root.optJSONArray("hotTopics") ?: JSONArray()
    val topics = (0 until arr.length()).mapNotNull { i ->
        val o = arr.optJSONObject(i) ?: return@mapNotNull null
        HotTopicItem(
            id = o.str("id", newId()),
            platform = o.str("platform"),
            platformName = o.str("platformName"),
            title = o.str("title"),
            snippet = o.str("snippet"),
            url = o.str("url"),
        )
    }
    return HotTopicsResponse(
        ok = root.optBoolOr("ok", false),
        text = root.str("text"),
        hotTopics = topics,
        message = root.str("message"),
    )
}

data class CaseSearchRequest(
    val query: String = "",
    val limit: Int = 50,
    val keywordScope: String = "全文",
    val cause: String = "",
    val caseName: String = "",
    val caseNo: String = "",
    val courtName: String = "",
    val courtLevel: String = "",
    val caseType: String = "",
    val procedureType: String = "",
    val documentType: String = "",
    val dateFrom: String = "",
    val dateTo: String = "",
    val caseLevel: String = "",
    val publicType: String = "",
    val judge: String = "",
    val party: String = "",
    val lawFirm: String = "",
    val lawyer: String = "",
    val legalBasis: String = "",
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("query", query)
        put("limit", limit)
        put("keywordScope", keywordScope)
        put("cause", cause)
        put("caseName", caseName)
        put("caseNo", caseNo)
        put("courtName", courtName)
        put("courtLevel", courtLevel)
        put("caseType", caseType)
        put("procedureType", procedureType)
        put("documentType", documentType)
        put("dateFrom", dateFrom)
        put("dateTo", dateTo)
        put("caseLevel", caseLevel)
        put("publicType", publicType)
        put("judge", judge)
        put("party", party)
        put("lawFirm", lawFirm)
        put("lawyer", lawyer)
        put("legalBasis", legalBasis)
    }
}

data class CaseArticleResponse(
    val ok: Boolean,
    val text: String = "",
    val message: String = "",
)

fun parseCaseArticleResponse(root: JSONObject): CaseArticleResponse = CaseArticleResponse(
    ok = root.optBoolOr("ok", false),
    text = root.str("text"),
    message = root.str("message"),
)

data class WorkDirectoryEntry(
    val name: String,
    val relativePath: String,
    val isDirectory: Boolean,
    val size: Long = 0L,
    val modifiedAt: Double = 0.0,
    val mimeType: String = "application/octet-stream",
) {
    val id: String get() = relativePath
}

data class WorkDirectoryListing(
    val path: String,
    val entries: List<WorkDirectoryEntry>,
)

fun parseWorkDirectoryListing(root: JSONObject): WorkDirectoryListing {
    val arr = root.optJSONArray("entries") ?: JSONArray()
    val entries = (0 until arr.length()).mapNotNull { i ->
        val o = arr.optJSONObject(i) ?: return@mapNotNull null
        WorkDirectoryEntry(
            name = o.str("name"),
            relativePath = o.str("relativePath"),
            isDirectory = o.optBoolOr("isDirectory", false),
            size = o.optLong("size", 0L),
            modifiedAt = o.optDouble("modifiedAt", 0.0),
            mimeType = o.str("mimeType", "application/octet-stream"),
        )
    }
    return WorkDirectoryListing(path = root.str("path"), entries = entries)
}

data class CaseSearchResponse(
    val ok: Boolean,
    val count: Int = 0,
    val items: List<CaseSearchItem> = emptyList(),
    val needLogin: Boolean = false,
    val message: String = "",
    val query: String? = null,
)

fun parseCaseSearchResponse(root: JSONObject): CaseSearchResponse {
    val arr = root.optJSONArray("items") ?: JSONArray()
    val items = (0 until arr.length()).mapNotNull { i ->
        val o = arr.optJSONObject(i) ?: return@mapNotNull null
        val tagsArr = o.optJSONArray("tags") ?: JSONArray()
        CaseSearchItem(
            id = o.str("id", newId()),
            title = o.str("title"),
            court = o.str("court"),
            caseNo = o.str("caseNo"),
            judgmentDate = o.str("judgmentDate"),
            procedure = o.str("procedure"),
            reason = o.str("reason"),
            tags = (0 until tagsArr.length()).mapNotNull { j -> tagsArr.optString(j).takeIf { it.isNotEmpty() } },
            url = o.str("url"),
            source = o.str("source", "中国裁判文书网"),
        )
    }
    return CaseSearchResponse(
        ok = root.optBoolOr("ok", false),
        count = root.optIntOr("count", items.size),
        items = items,
        needLogin = root.optBoolOr("needLogin", false),
        message = root.str("message"),
        query = oQuery(root),
    )
}

private fun oQuery(root: JSONObject): String? =
    if (root.has("query") && !root.isNull("query")) root.optString("query").takeIf { it.isNotEmpty() } else null

fun parseDeliverable(o: JSONObject): DeliverableItem = DeliverableItem(
    id = o.str("id", newId()),
    type = o.str("type"),
    title = o.str("title"),
    path = o.str("path").takeIf { it.isNotEmpty() },
    url = o.str("url").takeIf { it.isNotEmpty() },
    contactId = o.str("contactId").takeIf { it.isNotEmpty() },
    createdAt = parseDateOr(o.opt("createdAt")),
)

fun parseActivity(o: JSONObject) = ClientActivity(
    id = o.str("id", newId()),
    contactId = o.str("contactId"),
    kind = o.str("kind", "note"),
    title = o.str("title"),
    detail = o.str("detail"),
    createdAt = parseDateOr(o.opt("createdAt")),
)

fun parseContractTemplate(o: JSONObject): HubContractTemplate {
    val fieldsArr = o.optJSONArray("fields") ?: JSONArray()
    val sectionsArr = o.optJSONArray("sections") ?: JSONArray()
    return HubContractTemplate(
        id = o.str("id", newId()),
        name = o.str("name"),
        category = o.str("category"),
        summary = o.str("summary"),
        fields = (0 until fieldsArr.length()).mapNotNull { i ->
            val f = fieldsArr.optJSONObject(i) ?: return@mapNotNull null
            HubContractField(f.str("key"), f.str("label"), f.str("placeholder"), f.optBoolOr("multiline", false))
        },
        sections = (0 until sectionsArr.length()).mapNotNull { i ->
            val s = sectionsArr.optJSONObject(i) ?: return@mapNotNull null
            HubContractSection(s.str("heading"), s.str("guidance"))
        },
        checklist = o.strList("checklist"),
        recipeText = o.str("recipeText"),
        source = o.str("source"),
    )
}

fun parseMetricSnapshot(o: JSONObject?): HubMetricSnapshot? {
    if (o == null) return null
    val arr = o.optJSONArray("items") ?: JSONArray()
    val items = (0 until arr.length()).mapNotNull { i ->
        val item = arr.optJSONObject(i) ?: return@mapNotNull null
        val st = item.optJSONObject("stats") ?: JSONObject()
        HubMetricItem(
            awemeId = item.str("aweme_id"),
            desc = item.str("desc"),
            createTime = parseDateOr(item.opt("create_time"), 0L),
            stats = HubMetricStats(
                playCount = st.optIntOr("play_count", 0),
                commentCount = st.optIntOr("comment_count", 0),
                diggCount = st.optIntOr("digg_count", 0),
                shareCount = st.optIntOr("share_count", 0),
                collectCount = st.optIntOr("collect_count", 0),
            ),
        )
    }
    return HubMetricSnapshot(ts = parseDateOr(o.opt("ts"), 0L), items = items)
}

fun parseMetrics(o: JSONObject): SocialMetricsPayload {
    val platformsArr = o.optJSONArray("platforms") ?: JSONArray()
    val platforms = (0 until platformsArr.length()).mapNotNull { i ->
        val p = platformsArr.optJSONObject(i) ?: return@mapNotNull null
        SocialBinding(p.str("platform"), p.str("handle"), parseDateOr(p.opt("boundAt")))
    }
    val byPlatformObj = o.optJSONObject("byPlatform")
    val byPlatform = mutableMapOf<String, HubMetricSnapshot>()
    byPlatformObj?.keys()?.forEach { key ->
        parseMetricSnapshot(byPlatformObj.optJSONObject(key))?.let { byPlatform[key] = it }
    }
    val sessionsArr = o.optJSONArray("sessions") ?: JSONArray()
    val sessions = (0 until sessionsArr.length()).mapNotNull { i ->
        val s = sessionsArr.optJSONObject(i) ?: return@mapNotNull null
        HubPlatformSession(
            platform = s.str("platform"),
            loggedIn = s.optBoolOr("loggedIn", false),
            reason = s.str("reason"),
            url = s.str("url").takeIf { it.isNotEmpty() },
            checkedAt = parseDate(s.opt("checkedAt")),
        )
    }
    return SocialMetricsPayload(
        latest = parseMetricSnapshot(o.optJSONObject("latest")),
        previous = parseMetricSnapshot(o.optJSONObject("previous")),
        platforms = platforms,
        byPlatform = byPlatform,
        sessions = sessions,
    )
}

fun parseLegalSearchResult(o: JSONObject) = LegalSearchResult(
    lawName = o.str("lawName"),
    articleNo = o.str("articleNo"),
    text = o.str("text"),
    status = o.str("status"),
)

fun parseLegalSource(o: JSONObject?): LegalSkillSource? {
    if (o == null) return null
    return LegalSkillSource(
        name = o.str("name"),
        url = o.str("url"),
        commit = o.str("commit"),
        commitDate = o.str("commitDate"),
        license = o.str("license"),
        copyright = o.str("copyright"),
    )
}

fun parseLegalCatalog(root: JSONObject): LegalCatalog {
    val source = parseLegalSource(root.optJSONObject("source")) ?: LegalSkillSource(
        "Decikingship/legal-agent-skills",
        "https://github.com/Decikingship/legal-agent-skills",
        "", "", "MIT", "Copyright (c) 2026 John He (Decikingship)"
    )
    val skillsArr = root.optJSONArray("skills") ?: JSONArray()
    val skills = (0 until skillsArr.length()).mapNotNull { i ->
        val o = skillsArr.optJSONObject(i) ?: return@mapNotNull null
        LegalSkill(
            id = o.str("id"),
            name = o.str("name"),
            category = o.str("category"),
            categoryName = o.str("categoryName"),
            summary = o.str("summary"),
            description = o.str("description"),
            body = o.str("body"),
            scripts = o.strList("scripts"),
            references = o.strList("references"),
            hasEvals = o.optBoolOr("hasEvals", false),
            source = parseLegalSource(o.optJSONObject("source")),
        )
    }
    val expertsArr = root.optJSONArray("experts") ?: JSONArray()
    val experts = (0 until expertsArr.length()).mapNotNull { i ->
        val o = expertsArr.optJSONObject(i) ?: return@mapNotNull null
        LegalExpert(
            id = o.str("id"),
            name = o.str("name"),
            category = o.str("category"),
            categoryName = o.str("categoryName"),
            summary = o.str("summary"),
            description = o.str("description"),
            body = o.str("body"),
            skillIds = o.strList("skillIds"),
            skillNames = o.strList("skillNames"),
        )
    }
    return LegalCatalog(root.optIntOr("version", 1), source, skills, experts)
}

// MARK: - Legal skill codec

object LegalSkillCodec {
    const val MARKER = "【使用技能】"

    fun encode(kind: String, id: String, name: String, task: String = ""): String =
        "$MARKER$kind:$id:$name\n$task"

    data class Invocation(val kind: String, val id: String, val name: String, val task: String) {
        val kindLabel: String get() = if (kind == "expert") "专家" else "技能"
        val displayText: String get() {
            val t = task.trim()
            return if (t.isEmpty()) "用${kindLabel}「$name」处理" else "用${kindLabel}「$name」：$t"
        }
        val promptText: String get() {
            val t = task.trim()
            return if (t.isEmpty()) "请按「$name」的规范处理，并先向我确认开始前需要提供的材料和事实。" else t
        }
    }

    fun decode(text: String): Invocation? {
        val trimmed = text.trim()
        if (!trimmed.startsWith(MARKER)) return null
        val rest = trimmed.removePrefix(MARKER)
        val parts = rest.split("\n", limit = 2)
        val header = parts.firstOrNull() ?: ""
        val fields = header.split(":", limit = 3)
        if (fields.size != 3 || (fields[0] != "skill" && fields[0] != "expert")) return null
        val task = parts.getOrNull(1)?.trim() ?: ""
        return Invocation(fields[0], fields[1], fields[2], task)
    }
}

// MARK: - Date display

object OLDateFormat {
    private val locale = Locale.CHINA

    fun date(ms: Long): String = Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault())
        .format(DateTimeFormatter.ofPattern("yyyy年M月d日", locale))

    fun shortDate(ms: Long): String = Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault())
        .format(DateTimeFormatter.ofPattern("M月d日", locale))

    fun time(ms: Long): String = Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault())
        .format(DateTimeFormatter.ofPattern("HH:mm", locale))

    fun dateTime(ms: Long): String = Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault())
        .format(DateTimeFormatter.ofPattern("yyyy年M月d日 HH:mm", locale))

    fun monthDayWeek(ms: Long): String {
        val z = Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault())
        return "${z.monthValue}月${z.dayOfMonth}日 ${weekdayWide(z.dayOfWeek)}"
    }

    fun monthDay(ms: Long): String = shortDate(ms)

    fun weekdayWide(d: DayOfWeek): String = when (d) {
        DayOfWeek.MONDAY -> "星期一"
        DayOfWeek.TUESDAY -> "星期二"
        DayOfWeek.WEDNESDAY -> "星期三"
        DayOfWeek.THURSDAY -> "星期四"
        DayOfWeek.FRIDAY -> "星期五"
        DayOfWeek.SATURDAY -> "星期六"
        DayOfWeek.SUNDAY -> "星期日"
    }

    fun weekdayNarrow(d: DayOfWeek): String = when (d) {
        DayOfWeek.MONDAY -> "一"
        DayOfWeek.TUESDAY -> "二"
        DayOfWeek.WEDNESDAY -> "三"
        DayOfWeek.THURSDAY -> "四"
        DayOfWeek.FRIDAY -> "五"
        DayOfWeek.SATURDAY -> "六"
        DayOfWeek.SUNDAY -> "日"
    }

    fun monthWide(month: Int): String = "${month}月"

    fun yearMonth(ms: Long): String {
        val z = Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault())
        return "${z.year}年${z.monthValue}月"
    }

    fun isSameDay(a: Long, b: Long): Boolean {
        val za = Instant.ofEpochMilli(a).atZone(ZoneId.systemDefault())
        val zb = Instant.ofEpochMilli(b).atZone(ZoneId.systemDefault())
        return za.toLocalDate() == zb.toLocalDate()
    }

    fun isToday(ms: Long): Boolean = isSameDay(ms, System.currentTimeMillis())

    fun startOfDay(ms: Long): Long =
        Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault()).toLocalDate()
            .atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()

    fun endOfDay(ms: Long): Long = startOfDay(ms) + 86400_000L - 1
}
