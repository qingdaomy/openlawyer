package com.openlawyer.android

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.BufferedReader
import java.net.HttpURLConnection
import java.net.URL

data class AssistantDto(
    val id: String,
    val roleKey: String,
    val name: String,
    val tagline: String,
    val trustLevel: String
)

data class ContactDto(
    val id: String,
    val name: String,
    val company: String,
    val tags: String,
    val source: String
)

data class ApprovalDto(
    val id: String,
    val title: String,
    val detail: String,
    val kind: String,
    val status: String
)

data class MessageDto(
    val id: String,
    val role: String,
    val assistantId: String?,
    val text: String
)

data class BootstrapDto(
    val assistants: List<AssistantDto>,
    val contacts: List<ContactDto>,
    val approvals: List<ApprovalDto>,
    val messages: List<MessageDto>
)

data class ChatReplyDto(val assistantId: String, val text: String, val messageId: String)

object HubApi {
    suspend fun bootstrap(baseUrl: String, token: String): BootstrapDto = withContext(Dispatchers.IO) {
        val body = request(baseUrl, token, "/api/bootstrap", "GET", null)
        val root = JSONObject(body)

        val assistants = root.getJSONArray("assistants").let { array ->
            (0 until array.length()).map { index ->
                val item = array.getJSONObject(index)
                AssistantDto(
                    id = item.getString("id"),
                    roleKey = item.optString("roleKey", "chief"),
                    name = item.getString("name"),
                    tagline = item.optString("tagline", ""),
                    trustLevel = item.optString("trustLevel", "assist")
                )
            }
        }

        val contacts = root.getJSONArray("contacts").let { array ->
            (0 until array.length()).map { index ->
                val item = array.getJSONObject(index)
                ContactDto(
                    id = item.getString("id"),
                    name = item.getString("name"),
                    company = item.optString("company", ""),
                    tags = item.optString("tags", ""),
                    source = item.optString("source", "")
                )
            }
        }

        val approvals = root.getJSONArray("approvals").let { array ->
            (0 until array.length()).map { index ->
                val item = array.getJSONObject(index)
                ApprovalDto(
                    id = item.getString("id"),
                    title = item.getString("title"),
                    detail = item.optString("detail", ""),
                    kind = item.optString("kind", ""),
                    status = item.optString("status", "pending")
                )
            }.filter { it.status == "pending" }
        }

        val messages = root.getJSONArray("messages").let { array ->
            (0 until array.length()).map { index ->
                val item = array.getJSONObject(index)
                MessageDto(
                    id = item.getString("id"),
                    role = item.getString("role"),
                    assistantId = item.optString("assistantId").takeIf { it.isNotBlank() },
                    text = item.getString("text")
                )
            }
        }

        BootstrapDto(assistants, contacts, approvals, messages)
    }

    suspend fun send(baseUrl: String, token: String, text: String): ChatReplyDto = withContext(Dispatchers.IO) {
        val payload = JSONObject()
            .put("text", text)
            .put("messageId", java.util.UUID.randomUUID().toString())
            .toString()
        val body = request(baseUrl, token, "/api/messages", "POST", payload)
        val root = JSONObject(body)
        ChatReplyDto(
            assistantId = root.optString("assistantId", "chief"),
            text = root.getString("text"),
            messageId = root.getString("messageId")
        )
    }

    suspend fun decide(baseUrl: String, token: String, id: String, status: String) = withContext(Dispatchers.IO) {
        val payload = JSONObject().put("status", status).toString()
        request(baseUrl, token, "/api/approvals/$id/decide", "POST", payload)
    }

    private fun request(baseUrl: String, token: String, path: String, method: String, body: String?): String {
        var base = baseUrl.trim().trimEnd('/')
        val connection = URL(base + path).openConnection() as HttpURLConnection
        connection.requestMethod = method
        connection.connectTimeout = 5000
        connection.readTimeout = 120000
        connection.setRequestProperty("Authorization", "Bearer $token")
        connection.setRequestProperty("Content-Type", "application/json")

        if (body != null) {
            connection.doOutput = true
            connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
        }

        val code = connection.responseCode
        val stream = if (code in 200..299) connection.inputStream else connection.errorStream
        val text = stream?.bufferedReader()?.use(BufferedReader::readText) ?: ""
        connection.disconnect()

        if (code !in 200..299) {
            throw IllegalStateException("HTTP $code：${text.take(160)}")
        }
        return text
    }
}
