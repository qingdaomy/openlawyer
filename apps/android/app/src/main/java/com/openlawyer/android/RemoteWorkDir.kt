package com.openlawyer.android

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import kotlinx.coroutines.launch
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
fun WorkDirectoryScreen(state: AndroidState) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var folderPath by remember { mutableStateOf("") }
    var entries by remember { mutableStateOf<List<WorkDirectoryEntry>>(emptyList()) }
    var loading by remember { mutableStateOf(false) }
    var loadedOnce by remember { mutableStateOf(false) }
    var errorText by remember { mutableStateOf("") }
    var downloadingId by remember { mutableStateOf<String?>(null) }
    var pdfPreview by remember { mutableStateOf<PdfPreviewData?>(null) }

    fun load(target: String) {
        if (loading) return
        loading = true
        errorText = ""
        val client = state.currentHubClient()
        if (client == null) {
            loading = false
            loadedOnce = true
            entries = emptyList()
            errorText = "请先在「设置 → 连接 Mac」连接 Mac 工作助理"
            return
        }
        scope.launch {
            val result = runCatching { HubApi.workDirectory(client.first, client.second, target) }
            loading = false
            loadedOnce = true
            result.onSuccess { listing ->
                folderPath = listing.path
                entries = listing.entries
                errorText = ""
            }.onFailure { error ->
                entries = emptyList()
                errorText = "读取工作目录失败：${error.message ?: "未知错误"}"
            }
        }
    }

    fun goParent() {
        if (folderPath.isEmpty()) return
        val parent = folderPath.substringBeforeLast('/', "")
        folderPath = parent
        entries = emptyList()
        loadedOnce = false
        load(parent)
    }

    fun downloadFile(entry: WorkDirectoryEntry, shareAfter: Boolean) {
        if (downloadingId != null) return
        val client = state.currentHubClient()
        if (client == null) {
            state.showToast("请先连接 Mac 工作助理")
            return
        }
        downloadingId = entry.id
        scope.launch {
            val result = runCatching {
                val bytes = HubApi.downloadWorkFile(client.first, client.second, entry.relativePath)
                val parts = entry.relativePath.split('/').filter { it.isNotEmpty() && it != "." && it != ".." }
                if (parts.isEmpty()) throw HubException("文件名不合法")
                val dir = File(context.cacheDir, "remote_work/${System.currentTimeMillis()}").apply { mkdirs() }
                val file = File(dir, parts.last())
                file.writeBytes(bytes)
                file to bytes
            }
            downloadingId = null
            result.onSuccess { (file, bytes) ->
                if (shareAfter) {
                    shareWorkFile(context, file, entry.mimeType.ifBlank { mimeForName(entry.name) }, state)
                } else if (entry.name.lowercase().endsWith(".pdf")) {
                    pdfPreview = PdfPreviewData(entry.name, bytes)
                } else {
                    openWorkFile(context, file, entry.mimeType.ifBlank { mimeForName(entry.name) }, state)
                }
            }.onFailure { error ->
                val message = "下载失败：${error.message ?: "未知错误"}"
                if (entries.isEmpty()) errorText = message
                state.showToast(message)
            }
        }
    }

    BackHandler(enabled = folderPath.isNotEmpty()) { goParent() }

    LaunchedEffect(Unit) { load("") }

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(
            title = if (folderPath.isEmpty()) "Agent 工作目录" else folderPath.substringAfterLast('/'),
            onBack = { if (folderPath.isNotEmpty()) goParent() else state.pop() },
            trailing = { TopTextButton("刷新") { load(folderPath) } }
        )
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(
                Modifier.fillMaxWidth().mCard(padding = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Box(
                    Modifier.size(36.dp).clip(RoundedCornerShape(10.dp)).background(MTheme.amber.copy(alpha = 0.14f)),
                    contentAlignment = Alignment.Center
                ) { SymbolIcon("folder", MTheme.amber, 17.dp) }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        if (folderPath.isEmpty()) "Mac Agent · 工作文档" else folderPath,
                        color = MTheme.text, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold,
                        maxLines = 2, overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        if (state.hubConnected) "已连接 Mac · 支持下载、打开和分享" else "未连接 Mac，无法读取远程目录",
                        color = if (state.hubConnected) MTheme.secondary else MTheme.amber, fontSize = 10.sp
                    )
                }
                if (folderPath.isNotEmpty()) {
                    Text(
                        "上一级", color = MTheme.accent, fontSize = 11.sp, fontWeight = FontWeight.Medium,
                        modifier = Modifier.clip(CircleShape).background(MTheme.accent.copy(alpha = 0.12f))
                            .clickable { goParent() }.padding(horizontal = 9.dp, vertical = 6.dp)
                    )
                }
            }

            when {
                loading && !loadedOnce -> WorkDirectoryLoadingCard()
                errorText.isNotEmpty() && entries.isEmpty() -> WorkDirectoryErrorCard(errorText) { load(folderPath) }
                entries.isEmpty() -> WorkDirectoryEmptyCard(folderPath.isEmpty())
                else -> {
                    entries.forEach { entry ->
                        WorkDirectoryRow(
                            entry = entry,
                            downloading = downloadingId == entry.id,
                            anyDownloading = downloadingId != null,
                            onOpen = {
                                if (entry.isDirectory) {
                                    folderPath = entry.relativePath
                                    entries = emptyList()
                                    loadedOnce = false
                                    load(entry.relativePath)
                                } else {
                                    downloadFile(entry, shareAfter = false)
                                }
                            },
                            onShare = { downloadFile(entry, shareAfter = true) },
                        )
                    }
                }
            }
            Spacer(Modifier.height(20.dp))
        }
    }

    pdfPreview?.let { preview ->
        PdfDocumentDialog(preview) { pdfPreview = null }
    }
}

@Composable
private fun WorkDirectoryLoadingCard() {
    Row(
        Modifier.fillMaxWidth().mCard(padding = 13.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        CircularProgressIndicator(color = MTheme.accent, strokeWidth = 2.dp, modifier = Modifier.size(15.dp))
        Text("正在读取 Mac 工作目录…", color = MTheme.secondary, fontSize = 11.5.sp)
    }
}

@Composable
private fun WorkDirectoryErrorCard(message: String, onRetry: () -> Unit) {
    Column(
        Modifier.fillMaxWidth().mCard(padding = 13.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Text(message, color = MTheme.secondary, fontSize = 11.5.sp, lineHeight = 17.sp)
        Text(
            "重试", color = MTheme.accent, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold,
            modifier = Modifier.clip(RoundedCornerShape(6.dp)).clickable(onClick = onRetry).padding(vertical = 2.dp)
        )
    }
}

@Composable
private fun WorkDirectoryEmptyCard(isRoot: Boolean) {
    Column(
        Modifier.fillMaxWidth().mCard(padding = 22.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(7.dp)
    ) {
        SymbolIcon("folder", MTheme.muted, 26.dp)
        Text(if (isRoot) "工作目录为空" else "这个文件夹是空的", color = MTheme.secondary, fontSize = 12.sp, fontWeight = FontWeight.Medium)
        Text(
            "在 Mac 上让助理生成交付物、保存合同或导出文档后，会出现在这里",
            color = MTheme.muted, fontSize = 10.sp, textAlign = TextAlign.Center, lineHeight = 15.sp
        )
    }
}

@Composable
private fun WorkDirectoryRow(
    entry: WorkDirectoryEntry,
    downloading: Boolean,
    anyDownloading: Boolean,
    onOpen: () -> Unit,
    onShare: () -> Unit,
) {
    val tint = workEntryTint(entry)
    Row(
        Modifier.fillMaxWidth().mCard(padding = 11.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Row(
            Modifier.weight(1f).clickable(enabled = !anyDownloading) { onOpen() },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(11.dp)
        ) {
            Box(
                Modifier.size(36.dp).clip(RoundedCornerShape(9.dp)).background(tint.copy(alpha = 0.13f)),
                contentAlignment = Alignment.Center
            ) { SymbolIcon(workEntrySymbol(entry), tint, 16.dp) }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(
                    entry.name, color = MTheme.text, fontSize = 12.5.sp, fontWeight = FontWeight.Medium,
                    maxLines = 2, overflow = TextOverflow.Ellipsis
                )
                Text(
                    workEntrySubtitle(entry), color = MTheme.muted, fontSize = 9.5.sp,
                    fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis
                )
            }
        }
        when {
            downloading -> CircularProgressIndicator(color = MTheme.accent, strokeWidth = 2.dp, modifier = Modifier.size(16.dp))
            entry.isDirectory -> Icon(Icons.Rounded.ChevronRight, contentDescription = "进入文件夹", tint = MTheme.muted, modifier = Modifier.size(18.dp))
            else -> {
                Box(
                    Modifier.size(30.dp).clip(CircleShape).background(MTheme.accent.copy(alpha = 0.10f))
                        .clickable(enabled = !anyDownloading) { onOpen() },
                    contentAlignment = Alignment.Center
                ) { Icon(Icons.Rounded.Download, contentDescription = "下载并打开", tint = MTheme.accent, modifier = Modifier.size(15.dp)) }
                Box(
                    Modifier.size(30.dp).clip(CircleShape).background(MTheme.accent.copy(alpha = 0.10f))
                        .clickable(enabled = !anyDownloading) { onShare() },
                    contentAlignment = Alignment.Center
                ) { Icon(Icons.Rounded.Share, contentDescription = "下载并分享", tint = MTheme.accent, modifier = Modifier.size(14.dp)) }
            }
        }
    }
}

private fun workEntryExtension(entry: WorkDirectoryEntry): String =
    entry.name.substringAfterLast('.', "").lowercase()

private fun workEntrySymbol(entry: WorkDirectoryEntry): String {
    if (entry.isDirectory) return "folder"
    return when (workEntryExtension(entry)) {
        "pdf", "doc", "docx", "txt", "md", "log", "xls", "xlsx", "csv", "ppt", "pptx" -> "doc.text"
        "png", "jpg", "jpeg", "heic", "webp", "gif" -> "photo"
        "mp4", "mov", "m4v" -> "play.rectangle"
        "mp3", "m4a", "wav" -> "music"
        "html", "htm" -> "safari"
        else -> "doc.text"
    }
}

@Composable
private fun workEntryTint(entry: WorkDirectoryEntry): Color {
    if (entry.isDirectory) return MTheme.amber
    return when (workEntryExtension(entry)) {
        "pdf" -> MTheme.red
        "doc", "docx", "txt", "md" -> MTheme.accent
        "xls", "xlsx", "csv" -> MTheme.green
        "ppt", "pptx" -> MTheme.amber
        "png", "jpg", "jpeg", "heic", "webp", "gif" -> MTheme.purple
        "mp4", "mov", "m4v" -> MTheme.teal
        else -> MTheme.secondary
    }
}

private fun workEntrySubtitle(entry: WorkDirectoryEntry): String {
    val date = if (entry.modifiedAt > 0) {
        SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.CHINA).format(Date((entry.modifiedAt * 1000).toLong()))
    } else ""
    if (entry.isDirectory) return if (date.isEmpty()) "文件夹 · 点击进入" else "文件夹 · $date"
    val size = formatWorkSize(entry.size)
    val ext = workEntryExtension(entry).uppercase()
    return listOf(ext, size, date).filter { it.isNotEmpty() }.joinToString(" · ")
}

private fun formatWorkSize(bytes: Long): String = when {
    bytes < 1024 -> "$bytes B"
    bytes < 1024 * 1024 -> String.format(Locale.US, "%.1f KB", bytes / 1024.0)
    bytes < 1024L * 1024 * 1024 -> String.format(Locale.US, "%.1f MB", bytes / 1024.0 / 1024.0)
    else -> String.format(Locale.US, "%.2f GB", bytes / 1024.0 / 1024.0 / 1024.0)
}

private fun mimeForName(name: String): String = when (name.substringAfterLast('.', "").lowercase()) {
    "pdf" -> "application/pdf"
    "png" -> "image/png"
    "jpg", "jpeg" -> "image/jpeg"
    "gif" -> "image/gif"
    "webp" -> "image/webp"
    "heic" -> "image/heic"
    "mp4" -> "video/mp4"
    "mov" -> "video/quicktime"
    "mp3" -> "audio/mpeg"
    "m4a" -> "audio/mp4"
    "wav" -> "audio/wav"
    "txt", "md", "log" -> "text/plain"
    "html", "htm" -> "text/html"
    "docx" -> "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
    "xlsx" -> "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
    "pptx" -> "application/vnd.openxmlformats-officedocument.presentationml.presentation"
    else -> "application/octet-stream"
}

private fun openWorkFile(context: Context, file: File, mime: String, state: AndroidState) {
    val uri: Uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
    val intent = Intent(Intent.ACTION_VIEW).apply {
        setDataAndType(uri, mime.ifBlank { "application/octet-stream" })
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
    val launched = runCatching {
        context.startActivity(Intent.createChooser(intent, "打开 ${file.name}").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }.isSuccess
    if (!launched) shareWorkFile(context, file, mime, state)
}

private fun shareWorkFile(context: Context, file: File, mime: String, state: AndroidState) {
    val uri: Uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
    val intent = Intent(Intent.ACTION_SEND).apply {
        type = mime.ifBlank { "application/octet-stream" }
        putExtra(Intent.EXTRA_STREAM, uri)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
    runCatching {
        context.startActivity(Intent.createChooser(intent, "分享 ${file.name}").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }.onFailure {
        state.showToast("没有可用于打开或分享该文件的应用")
    }
}
