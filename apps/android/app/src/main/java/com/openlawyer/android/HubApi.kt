package com.openlawyer.android

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

class HubException(message: String) : Exception(message)

data class BootstrapDto(
    val assistants: List<Assistant>,
    val contacts: List<Contact>,
    val approvals: List<Approval>,
    val events: List<WorkEvent>,
    val matters: List<Matter>,
    val brief: Brief?,
    val messages: List<ChatMessage>,
    val settings: AppSettings,
)

data class ChatReplyDto(
    val assistantId: String,
    val text: String,
    val messageId: String,
)

data class ContractSendResult(val ok: Boolean, val message: String)

data class ScanUploadResult(val ok: Boolean, val fileName: String, val message: String)

object HubApi {
    private const val CONNECT_TIMEOUT = 10_000
    private const val READ_TIMEOUT = 120_000

    private fun cleanBase(baseUrl: String): String = baseUrl.trim().trimEnd('/')

    private fun query(path: String, params: Map<String, String>): String {
        if (params.isEmpty()) return path
        val joined = params.entries.joinToString("&") { (k, v) ->
            "${URLEncoder.encode(k, "UTF-8")}=${URLEncoder.encode(v, "UTF-8")}"
        }
        return "$path?$joined"
    }

    suspend fun bootstrap(baseUrl: String, token: String): BootstrapDto = withContext(Dispatchers.IO) {
        val root = JSONObject(request(baseUrl, token, "/api/bootstrap", "GET", null, timeoutMs = 10_000))
        val assistants = array(root, "assistants").map { parseAssistant(it) }
        val contacts = array(root, "contacts").map { parseContact(it) }
        val approvals = array(root, "approvals").map { parseApproval(it) }
        val events = array(root, "events").map { parseEvent(it) }
        val matters = array(root, "matters").map { parseMatter(it) }
        val brief = parseBrief(root.optJSONObject("brief"))
        val messages = array(root, "messages").map { parseMessage(it) }
        val settings = root.optJSONObject("settings")?.let { parseSettings(it) } ?: AppSettings()
        BootstrapDto(assistants, contacts, approvals, events, matters, brief, messages, settings)
    }

    suspend fun send(
        baseUrl: String,
        token: String,
        text: String,
        messageId: String? = null,
        imageBase64: String? = null,
        mimeType: String? = "image/jpeg",
        assistantId: String? = null,
        threadId: String? = null,
        contactId: String? = null,
        taskId: String? = null,
    ): ChatReplyDto = withContext(Dispatchers.IO) {
        val payload = JSONObject().apply {
            put("text", text)
            messageId?.let { put("messageId", it) }
            imageBase64?.let { put("imageBase64", it) }
            mimeType?.let { put("mimeType", it) }
            assistantId?.let { put("assistantId", it) }
            threadId?.let { put("threadId", it) }
            contactId?.let { put("contactId", it) }
            taskId?.let { put("taskId", it) }
        }.toString()
        val root = JSONObject(request(baseUrl, token, "/api/messages", "POST", payload))
        ChatReplyDto(
            assistantId = root.optString("assistantId", "chief"),
            text = root.optString("text", ""),
            messageId = root.optString("messageId", newId()),
        )
    }

    suspend fun decide(baseUrl: String, token: String, id: String, status: String) = withContext(Dispatchers.IO) {
        val payload = JSONObject().put("status", status).toString()
        request(baseUrl, token, "/api/approvals/$id/decide", "POST", payload)
        Unit
    }

    suspend fun updateAssistant(baseUrl: String, token: String, assistant: Assistant): Assistant = withContext(Dispatchers.IO) {
        val root = JSONObject(request(baseUrl, token, "/api/assistants/update", "POST", encodeAssistant(assistant).toString()))
        parseAssistant(root)
    }

    suspend fun saveSettings(
        baseUrl: String,
        token: String,
        settings: AppSettings,
        syncModel: Boolean = false,
    ): AppSettings = withContext(Dispatchers.IO) {
        val payload = JSONObject()
            .put("settings", encodeSettings(settings))
            .put("syncModel", syncModel)
            .toString()
        val root = JSONObject(request(baseUrl, token, "/api/settings", "POST", payload))
        parseSettings(root)
    }

    suspend fun addContact(baseUrl: String, token: String, contact: Contact): Contact = withContext(Dispatchers.IO) {
        val root = JSONObject(request(baseUrl, token, "/api/contacts", "POST", encodeContact(contact).toString()))
        parseContact(root)
    }

    suspend fun updateContact(baseUrl: String, token: String, contact: Contact): Contact = withContext(Dispatchers.IO) {
        val root = JSONObject(request(baseUrl, token, "/api/contacts/update", "POST", encodeContact(contact).toString()))
        parseContact(root)
    }

    suspend fun recordContact(baseUrl: String, token: String, contactId: String, note: String): Contact = withContext(Dispatchers.IO) {
        val payload = JSONObject().put("contactId", contactId).put("note", note).toString()
        val root = JSONObject(request(baseUrl, token, "/api/contacts/contact", "POST", payload))
        parseContact(root)
    }

    suspend fun deleteContact(baseUrl: String, token: String, id: String) = withContext(Dispatchers.IO) {
        request(baseUrl, token, "/api/contacts/delete", "POST", JSONObject().put("id", id).toString())
        Unit
    }

    suspend fun matters(baseUrl: String, token: String, contactId: String? = null): List<Matter> = withContext(Dispatchers.IO) {
        val path = query("/api/matters", if (contactId.isNullOrEmpty()) emptyMap() else mapOf("contactId" to contactId))
        val root = JSONObject(request(baseUrl, token, path, "GET", null))
        array(root, "matters").map { parseMatter(it) }
    }

    suspend fun saveMatter(baseUrl: String, token: String, matter: Matter): Matter = withContext(Dispatchers.IO) {
        val root = JSONObject(request(baseUrl, token, "/api/matters", "POST", encodeMatter(matter).toString()))
        parseMatter(root)
    }

    suspend fun deleteMatter(baseUrl: String, token: String, id: String) = withContext(Dispatchers.IO) {
        request(baseUrl, token, "/api/matters/delete", "POST", JSONObject().put("id", id).toString())
        Unit
    }

    suspend fun addEvent(baseUrl: String, token: String, event: WorkEvent): WorkEvent = withContext(Dispatchers.IO) {
        val root = JSONObject(request(baseUrl, token, "/api/events", "POST", encodeEvent(event).toString()))
        parseEvent(root)
    }

    suspend fun updateEvent(baseUrl: String, token: String, event: WorkEvent): WorkEvent = withContext(Dispatchers.IO) {
        val root = JSONObject(request(baseUrl, token, "/api/events/update", "POST", encodeEvent(event).toString()))
        parseEvent(root)
    }

    suspend fun deleteEvent(baseUrl: String, token: String, id: String) = withContext(Dispatchers.IO) {
        request(baseUrl, token, "/api/events/delete", "POST", JSONObject().put("id", id).toString())
        Unit
    }

    suspend fun searchLegal(baseUrl: String, token: String, query: String): List<LegalSearchResult> = withContext(Dispatchers.IO) {
        val payload = JSONObject().put("query", query).toString()
        val root = JSONObject(request(baseUrl, token, "/api/legal/search", "POST", payload))
        array(root, "results").map { parseLegalSearchResult(it) }
    }

    suspend fun searchCases(baseUrl: String, token: String, query: String, limit: Int = 8): CaseSearchResponse =
        searchCases(baseUrl, token, CaseSearchRequest(query = query, limit = limit))

    suspend fun searchCases(baseUrl: String, token: String, body: CaseSearchRequest): CaseSearchResponse = withContext(Dispatchers.IO) {
        val payload = body.toJson().toString()
        parseCaseSearchResponse(JSONObject(request(baseUrl, token, "/api/cases/search", "POST", payload)))
    }

    suspend fun generateTopics(baseUrl: String, token: String): HotTopicsResponse = withContext(Dispatchers.IO) {
        val root = JSONObject(request(baseUrl, token, "/api/topics/generate", "POST", "{}"))
        parseHotTopicsResponse(root)
    }

    suspend fun openCaseSearchLogin(baseUrl: String, token: String) = withContext(Dispatchers.IO) {
        request(baseUrl, token, "/api/cases/open", "POST", "{}")
        Unit
    }

    suspend fun caseArticle(baseUrl: String, token: String, url: String): CaseArticleResponse = withContext(Dispatchers.IO) {
        val payload = JSONObject().put("url", url).toString()
        parseCaseArticleResponse(JSONObject(request(baseUrl, token, "/api/cases/article", "POST", payload)))
    }

    suspend fun deliverables(baseUrl: String, token: String): List<DeliverableItem> = withContext(Dispatchers.IO) {
        val root = JSONObject(request(baseUrl, token, "/api/deliverables", "GET", null))
        array(root, "items").map { parseDeliverable(it) }
    }

    suspend fun deleteDeliverable(baseUrl: String, token: String, id: String) = withContext(Dispatchers.IO) {
        val payload = JSONObject().put("id", id).toString()
        request(baseUrl, token, "/api/deliverables/delete", "POST", payload)
        Unit
    }

    suspend fun socialMetrics(baseUrl: String, token: String): SocialMetricsPayload = withContext(Dispatchers.IO) {
        parseMetrics(JSONObject(request(baseUrl, token, "/api/metrics", "GET", null)))
    }

    suspend fun activities(baseUrl: String, token: String, contactId: String): List<ClientActivity> = withContext(Dispatchers.IO) {
        val path = query("/api/activities", mapOf("contactId" to contactId))
        val root = JSONObject(request(baseUrl, token, path, "GET", null))
        array(root, "activities").map { parseActivity(it) }
    }

    suspend fun contractTemplates(baseUrl: String, token: String): List<HubContractTemplate> = withContext(Dispatchers.IO) {
        val root = JSONObject(request(baseUrl, token, "/api/contracts", "GET", null))
        array(root, "templates").map { parseContractTemplate(it) }
    }

    suspend fun contractPDF(baseUrl: String, token: String, title: String, body: String, reference: String, contactId: String?): ByteArray = withContext(Dispatchers.IO) {
        val payload = JSONObject().apply {
            put("title", title)
            put("body", body)
            put("reference", reference)
            contactId?.let { put("contactId", it) }
        }.toString()
        requestBytes(baseUrl, token, "/api/contracts/pdf", "POST", payload)
    }

    suspend fun sendContract(
        baseUrl: String,
        token: String,
        recipient: String,
        recipientName: String,
        title: String,
        body: String,
        reference: String,
        subject: String,
        message: String,
        contactId: String?,
    ): ContractSendResult = withContext(Dispatchers.IO) {
        val payload = JSONObject().apply {
            put("recipient", recipient)
            put("recipientName", recipientName)
            put("title", title)
            put("body", body)
            put("reference", reference)
            put("subject", subject)
            put("message", message)
            contactId?.let { put("contactId", it) }
        }.toString()
        val root = JSONObject(request(baseUrl, token, "/api/contracts/send", "POST", payload))
        ContractSendResult(root.optBoolean("ok", false), root.optString("message", ""))
    }

    suspend fun profileAvatar(baseUrl: String, token: String): ByteArray = withContext(Dispatchers.IO) {
        requestBytes(baseUrl, token, "/api/profile/avatar", "GET", null)
    }

    suspend fun updateAvatar(baseUrl: String, token: String, bytes: ByteArray) = withContext(Dispatchers.IO) {
        val payload = JSONObject()
            .put("imageBase64", android.util.Base64.encodeToString(bytes, android.util.Base64.NO_WRAP))
            .toString()
        request(baseUrl, token, "/api/profile/avatar", "POST", payload)
        Unit
    }

    suspend fun uploadScan(
        baseUrl: String,
        token: String,
        fileName: String,
        pdfBytes: ByteArray,
    ): ScanUploadResult = withContext(Dispatchers.IO) {
        val payload = JSONObject()
            .put("fileName", fileName)
            .put("pdfBase64", android.util.Base64.encodeToString(pdfBytes, android.util.Base64.NO_WRAP))
            .toString()
        val root = JSONObject(request(baseUrl, token, "/api/scans/upload", "POST", payload, timeoutMs = 180_000))
        ScanUploadResult(
            ok = root.optBoolean("ok", false),
            fileName = root.optString("fileName", ""),
            message = root.optString("message", ""),
        )
    }

    suspend fun workDirectory(baseUrl: String, token: String, path: String = ""): WorkDirectoryListing = withContext(Dispatchers.IO) {
        val endpoint = if (path.isEmpty()) "/api/workdir" else query("/api/workdir", mapOf("path" to path))
        parseWorkDirectoryListing(JSONObject(request(baseUrl, token, endpoint, "GET", null)))
    }

    suspend fun downloadWorkFile(baseUrl: String, token: String, path: String): ByteArray = withContext(Dispatchers.IO) {
        val endpoint = query("/api/workdir/download", mapOf("path" to path))
        requestBytes(baseUrl, token, endpoint, "GET", null, timeoutMs = 300_000)
    }

    suspend fun downloadMedia(baseUrl: String, token: String, path: String): ByteArray = withContext(Dispatchers.IO) {
        val pathWithQuery = query("/api/media", mapOf("path" to path))
        requestBytes(baseUrl, token, pathWithQuery, "GET", null)
    }

    private fun array(root: JSONObject, key: String): List<JSONObject> {
        val arr = root.optJSONArray(key) ?: return emptyList()
        return (0 until arr.length()).mapNotNull { arr.optJSONObject(it) }
    }

    private fun request(
        baseUrl: String,
        token: String,
        path: String,
        method: String,
        body: String?,
        timeoutMs: Int = READ_TIMEOUT,
    ): String {
        val bytes = requestBytes(baseUrl, token, path, method, body, timeoutMs)
        return String(bytes, Charsets.UTF_8)
    }

    private fun requestBytes(
        baseUrl: String,
        token: String,
        path: String,
        method: String,
        body: String?,
        timeoutMs: Int = READ_TIMEOUT,
    ): ByteArray {
        val base = cleanBase(baseUrl)
        if (base.isEmpty()) throw HubException("Hub 地址格式不正确")
        val connection = (URL(base + path).openConnection() as HttpURLConnection).apply {
            requestMethod = method
            connectTimeout = CONNECT_TIMEOUT
            readTimeout = timeoutMs
            setRequestProperty("Authorization", "Bearer $token")
            setRequestProperty("Content-Type", "application/json")
        }
        if (body != null) {
            val payload = body.toByteArray(Charsets.UTF_8)
            connection.setDoOutput(true)
            connection.setFixedLengthStreamingMode(payload.size)
            connection.outputStream.use { it.write(payload) }
        }
        val code = connection.responseCode
        val stream = if (code in 200..299) connection.inputStream else connection.errorStream
        val bytes = stream?.use { it.readBytes() } ?: ByteArray(0)
        connection.disconnect()
        if (code !in 200..299) {
            val text = String(bytes, Charsets.UTF_8)
            throw HubException("Hub 返回 $code：${text.take(200)}")
        }
        return bytes
    }
}
