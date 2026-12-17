package com.openlawyer.android

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.BufferedReader
import java.net.HttpURLConnection
import java.net.URL

class LLMException(message: String) : Exception(message)

object LLMClient {
    suspend fun complete(settings: AppSettings, system: String, user: String): String = withContext(Dispatchers.IO) {
        var base = settings.baseURL.trim()
        if (base.isEmpty()) throw LLMException("尚未填写模型接口地址")
        val model = settings.model.trim()
        if (model.isEmpty()) throw LLMException("尚未填写模型名称")
        val apiKey = settings.apiKey.trim()
        if (apiKey.isEmpty()) throw LLMException("尚未填写模型 API Key")
        while (base.endsWith("/")) base = base.dropLast(1)
        val connection = (URL("$base/chat/completions").openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            connectTimeout = 10000
            readTimeout = 90000
            doOutput = true
            setRequestProperty("Content-Type", "application/json")
            setRequestProperty("Authorization", "Bearer $apiKey")
        }
        val payload = JSONObject()
            .put("model", model)
            .put("messages", org.json.JSONArray().apply {
                put(JSONObject().put("role", "system").put("content", system))
                put(JSONObject().put("role", "user").put("content", user))
            })
        connection.outputStream.use { it.write(payload.toString().toByteArray(Charsets.UTF_8)) }
        val code = connection.responseCode
        val stream = if (code in 200..299) connection.inputStream else connection.errorStream
        val text = stream?.bufferedReader()?.use(BufferedReader::readText) ?: ""
        connection.disconnect()
        if (code !in 200..299) throw LLMException("模型返回 $code：${text.take(160)}")
        val root = JSONObject(text)
        val choices = root.optJSONArray("choices")
        val content = choices?.optJSONObject(0)?.optJSONObject("message")?.optString("content") ?: ""
        if (content.isEmpty()) throw LLMException("模型返回为空")
        content
    }
}
