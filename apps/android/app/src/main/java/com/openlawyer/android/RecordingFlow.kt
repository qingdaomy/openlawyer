package com.openlawyer.android

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material.icons.rounded.Translate
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.util.Locale
import kotlin.math.abs
import kotlin.math.sin

// MARK: - 录音模式选择提示

@Composable
fun RecordModeChooserDialog(
    onDismiss: () -> Unit,
    onSelect: (RecordingMode) -> Unit,
) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.35f)).clickable { onDismiss() }, contentAlignment = Alignment.BottomCenter) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp))
                    .background(MTheme.panel)
                    .clickable(enabled = false) {}
                    .windowInsetsPadding(WindowInsets.navigationBars)
                    .padding(horizontal = 16.dp, vertical = 14.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Box(
                    Modifier.align(Alignment.CenterHorizontally)
                        .size(width = 36.dp, height = 4.dp)
                        .clip(CircleShape)
                        .background(MTheme.border)
                )
                Text("录音", color = MTheme.text, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
                Text("选择录音方式，录音同时会实时识别语音文字并保存。", color = MTheme.secondary, fontSize = 11.5.sp)
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    RecordModeCard(
                        mode = RecordingMode.SCREEN_OFF,
                        title = "熄屏录音",
                        subtitle = "手机关闭屏幕（黑屏）、锁屏或切到后台后继续录音与转写，适合会议、谈话记录。",
                        icon = Icons.Rounded.Mic,
                        tint = MTheme.accent,
                        modifier = Modifier.weight(1f),
                        onClick = { onSelect(RecordingMode.SCREEN_OFF) }
                    )
                    RecordModeCard(
                        mode = RecordingMode.INTERPRET,
                        title = "同声传译",
                        subtitle = "边说边识别，并逐句翻译成目标语言，适合对外沟通与涉外会谈。",
                        icon = Icons.Rounded.Translate,
                        tint = MTheme.purple,
                        modifier = Modifier.weight(1f),
                        onClick = { onSelect(RecordingMode.INTERPRET) }
                    )
                }
                Text(
                    "取消",
                    color = MTheme.secondary,
                    fontSize = 14.sp,
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(10.dp))
                        .clickable(onClick = onDismiss)
                        .padding(vertical = 11.dp)
                )
            }
        }
    }
}

@Composable
private fun RecordModeCard(
    mode: RecordingMode,
    title: String,
    subtitle: String,
    icon: ImageVector,
    tint: Color,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    Column(
        modifier
            .clip(RoundedCornerShape(14.dp))
            .background(MTheme.panelAlt)
            .border(1.dp, MTheme.border, RoundedCornerShape(14.dp))
            .clickable(onClick = onClick)
            .padding(13.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Box(
            Modifier.size(42.dp).clip(CircleShape).background(tint.copy(alpha = 0.15f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(22.dp))
        }
        Text(title, color = MTheme.text, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
        Text(subtitle, color = MTheme.secondary, fontSize = 10.5.sp, lineHeight = 15.sp)
    }
}

// MARK: - 录音 / 同声传译全屏流程

@Composable
fun RecordingDialog(
    state: AndroidState,
    mode: RecordingMode,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val ui = RecordingStore.state

    var sourceLang by remember { mutableStateOf(SpeechLang.ZH) }
    var voskReady by remember { mutableStateOf(false) }
    var translateReady by remember { mutableStateOf(mode != RecordingMode.INTERPRET) }
    var readyChecked by remember { mutableStateOf(false) }
    var prepBusy by remember { mutableStateOf(false) }
    var prepText by remember { mutableStateOf("") }
    var prepProgress by remember { mutableStateOf<Float?>(null) }
    var starting by remember { mutableStateOf(false) }
    var localError by remember { mutableStateOf<String?>(null) }
    var showConfirmStop by remember { mutableStateOf(false) }

    LaunchedEffect(mode, sourceLang) {
        readyChecked = false
        voskReady = withContext(Dispatchers.IO) { RecordingModels.isVoskReady(context, sourceLang) }
        translateReady = if (mode == RecordingMode.INTERPRET) {
            withContext(Dispatchers.IO) { RecordingModels.isTranslatorReady(sourceLang, sourceLang.other) }
        } else true
        readyChecked = true
    }

    LaunchedEffect(ui.recording) {
        if (ui.recording) starting = false
    }
    LaunchedEffect(ui.error) {
        if (!ui.error.isNullOrBlank()) starting = false
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { grants ->
        val micGranted = grants[Manifest.permission.RECORD_AUDIO]
            ?: (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED)
        if (micGranted) {
            starting = true
            RecordingStore.update { it.copy(error = null) }
            RecordingService.start(
                context = context,
                mode = mode,
                sourceLang = sourceLang,
                modelPath = RecordingModels.modelDir(context, sourceLang).absolutePath,
            )
        } else {
            localError = "需要麦克风权限才能录音"
        }
    }

    fun launchRecording() {
        val hasMic = ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
        if (hasMic) {
            starting = true
            RecordingStore.update { it.copy(error = null) }
            RecordingService.start(
                context = context,
                mode = mode,
                sourceLang = sourceLang,
                modelPath = RecordingModels.modelDir(context, sourceLang).absolutePath,
            )
        } else {
            val permissions = mutableListOf(Manifest.permission.RECORD_AUDIO)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                permissions.add(Manifest.permission.POST_NOTIFICATIONS)
            }
            permissionLauncher.launch(permissions.toTypedArray())
        }
    }

    fun finishAndClose() {
        RecordingStore.reset()
        onClose()
    }

    fun requestClose() {
        when {
            ui.recording -> showConfirmStop = true
            ui.finishing || starting -> Unit
            else -> finishAndClose()
        }
    }

    BackHandler { requestClose() }

    Dialog(
        onDismissRequest = { requestClose() },
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Box(Modifier.fillMaxSize().background(MTheme.bg)) {
            Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
                // 顶栏
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Box(
                        Modifier.size(40.dp).clip(CircleShape).clickable { requestClose() },
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Rounded.Close, contentDescription = "关闭", tint = MTheme.text, modifier = Modifier.size(20.dp))
                    }
                    Text(
                        mode.title,
                        color = MTheme.text,
                        fontSize = 17.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.weight(1f),
                        textAlign = TextAlign.Center
                    )
                    Spacer(Modifier.size(40.dp))
                }

                when {
                    ui.savedAudioPath != null -> RecordingSavedView(
                        ui = ui,
                        mode = mode,
                        onShareAudio = {
                            val file = File(ui.savedAudioPath)
                            if (file.exists()) shareLocalFile(context, file, "audio/x-wav")
                        },
                        onShareText = {
                            val file = ui.savedTextPath?.let { File(it) }
                            if (file != null && file.exists()) shareLocalFile(context, file, "text/plain")
                        },
                        onDone = { finishAndClose() },
                    )
                    ui.recording || ui.finishing -> RecordingActiveView(
                        state = state,
                        ui = ui,
                        mode = mode,
                        sourceLang = ui.sourceLang,
                        onStop = {
                            if (!ui.finishing) {
                                RecordingStore.update { it.copy(finishing = true) }
                                RecordingService.stop(context)
                            }
                        },
                    )
                    else -> RecordingReadyView(
                        mode = mode,
                        sourceLang = sourceLang,
                        onSourceChange = { if (!prepBusy && !starting) sourceLang = it },
                        voskReady = voskReady,
                        translateReady = translateReady,
                        readyChecked = readyChecked,
                        prepBusy = prepBusy,
                        prepText = prepText,
                        prepProgress = prepProgress,
                        starting = starting,
                        onPrepare = {
                            if (!prepBusy) {
                            prepBusy = true
                            prepProgress = null
                            localError = null
                            scope.launch {
                                try {
                                    prepText = if (voskReady) {
                                        "正在准备离线翻译模型…"
                                    } else {
                                        "正在下载离线语音识别模型（${sourceLang.label}）…"
                                    }
                                    withContext(Dispatchers.IO) {
                                        RecordingModels.ensureVoskModel(context, sourceLang) { progress ->
                                            scope.launch(Dispatchers.Main) {
                                                prepProgress = progress
                                                if (progress == null) prepText = "正在解压语音模型…"
                                            }
                                        }
                                    }
                                    voskReady = true
                                    if (mode == RecordingMode.INTERPRET) {
                                        prepText = "正在准备离线翻译模型…"
                                        prepProgress = null
                                        withContext(Dispatchers.IO) {
                                            RecordingModels.ensureTranslator(sourceLang, sourceLang.other)
                                        }
                                        translateReady = true
                                    }
                                    prepText = "离线模型已就绪"
                                } catch (e: Exception) {
                                    prepText = ""
                                    localError = e.message ?: "离线模型准备失败，请检查网络后重试"
                                } finally {
                                    prepBusy = false
                                    prepProgress = null
                                }
                            }
                            }
                        },
                        onStart = { launchRecording() },
                    )
                }
            }
        }
    }

    if (showConfirmStop) {
        AlertDialog(
            onDismissRequest = { showConfirmStop = false },
            containerColor = MTheme.panel,
            title = { Text("正在录音", color = MTheme.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold) },
            text = { Text("停止后会保存音频与文字稿。", color = MTheme.secondary, fontSize = 13.sp) },
            confirmButton = {
                TextButton(onClick = {
                    showConfirmStop = false
                    RecordingStore.update { it.copy(finishing = true) }
                    RecordingService.stop(context)
                }) { Text("停止并保存", color = MTheme.red) }
            },
            dismissButton = {
                TextButton(onClick = { showConfirmStop = false }) { Text("继续录音", color = MTheme.accent) }
            }
        )
    }

    val errorMessage = localError ?: ui.error
    if (!errorMessage.isNullOrBlank()) {
        AlertDialog(
            onDismissRequest = {
                localError = null
                RecordingStore.update { it.copy(error = null) }
                starting = false
            },
            containerColor = MTheme.panel,
            title = { Text("录音提示", color = MTheme.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold) },
            text = { Text(errorMessage, color = MTheme.secondary, fontSize = 13.sp, lineHeight = 19.sp) },
            confirmButton = {
                TextButton(onClick = {
                    localError = null
                    RecordingStore.update { it.copy(error = null) }
                    starting = false
                }) { Text("知道了", color = MTheme.accent) }
            }
        )
    }
}

// MARK: - 准备 / 开始页

@Composable
private fun RecordingReadyView(
    mode: RecordingMode,
    sourceLang: SpeechLang,
    onSourceChange: (SpeechLang) -> Unit,
    voskReady: Boolean,
    translateReady: Boolean,
    readyChecked: Boolean,
    prepBusy: Boolean,
    prepText: String,
    prepProgress: Float?,
    starting: Boolean,
    onPrepare: () -> Unit,
    onStart: () -> Unit,
) {
    val ready = readyChecked && voskReady && (mode != RecordingMode.INTERPRET || translateReady)
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 26.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        // 模式说明卡片
        Column(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(MTheme.panel)
                .border(1.dp, MTheme.border, RoundedCornerShape(16.dp)).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Box(
                    Modifier.size(52.dp).clip(CircleShape)
                        .background((if (mode == RecordingMode.INTERPRET) MTheme.purple else MTheme.accent).copy(alpha = 0.15f)),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        if (mode == RecordingMode.INTERPRET) Icons.Rounded.Translate else Icons.Rounded.GraphicEq,
                        contentDescription = null,
                        tint = if (mode == RecordingMode.INTERPRET) MTheme.purple else MTheme.accent,
                        modifier = Modifier.size(26.dp)
                    )
                }
                Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(mode.title, color = MTheme.text, fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
                    Text(
                        if (mode == RecordingMode.INTERPRET) "边说边识别，逐句翻译并保存双语文字稿" else "边录边转写文字，手机黑屏/锁屏后继续录音",
                        color = MTheme.secondary,
                        fontSize = 11.sp
                    )
                }
            }
            val features = if (mode == RecordingMode.INTERPRET) {
                listOf(
                    "离线语音识别 + 系统离线翻译，录音不上传第三方",
                    "说话时实时显示原文，停顿后自动显示译文",
                    "结束后保存音频与双语文字稿到本机",
                )
            } else {
                listOf(
                    "手机关闭屏幕（黑屏）、锁屏或切到后台后持续录音，不错过关键内容",
                    "录音同时实时转写为文字，自动分段",
                    "结束后保存音频与完整文字稿到本机",
                )
            }
            Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
                features.forEach { line ->
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top) {
                        Box(Modifier.padding(top = 5.dp).size(5.dp).clip(CircleShape).background(MTheme.accent))
                        Text(line, color = MTheme.secondary, fontSize = 12.sp, lineHeight = 17.sp)
                    }
                }
            }
        }

        // 同声传译方向
        if (mode == RecordingMode.INTERPRET) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("翻译方向", color = MTheme.secondary, fontSize = 11.sp, modifier = Modifier.padding(start = 4.dp))
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    LanguageDirectionCard(
                        source = SpeechLang.ZH,
                        selected = sourceLang == SpeechLang.ZH,
                        enabled = !prepBusy,
                        modifier = Modifier.weight(1f),
                        onClick = { onSourceChange(SpeechLang.ZH) }
                    )
                    LanguageDirectionCard(
                        source = SpeechLang.EN,
                        selected = sourceLang == SpeechLang.EN,
                        enabled = !prepBusy,
                        modifier = Modifier.weight(1f),
                        onClick = { onSourceChange(SpeechLang.EN) }
                    )
                }
            }
        }

        // 离线模型准备
        Column(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(MTheme.panel)
                .border(1.dp, MTheme.border, RoundedCornerShape(14.dp)).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text("离线识别模型", color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            ModelStatusRow(
                title = "语音识别模型 · ${sourceLang.label}",
                ready = readyChecked && voskReady
            )
            if (mode == RecordingMode.INTERPRET) {
                ModelStatusRow(
                    title = "离线翻译模型 · ${sourceLang.label} → ${sourceLang.other.label}",
                    ready = readyChecked && translateReady
                )
            }
            if (!ready) {
                Text(
                    "首次使用需联网下载模型（语音约 42 MB${if (mode == RecordingMode.INTERPRET) "，翻译约 30 MB" else ""}），下载后完全离线可用。",
                    color = MTheme.muted,
                    fontSize = 10.5.sp,
                    lineHeight = 15.sp
                )
            }
            if (ready) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Icon(Icons.Rounded.CheckCircle, contentDescription = null, tint = MTheme.green, modifier = Modifier.size(15.dp))
                    Text("离线模型已就绪，可开始录音", color = MTheme.green, fontSize = 11.5.sp, fontWeight = FontWeight.Medium)
                }
            }
            if (prepBusy) {
                if (prepProgress != null) {
                    LinearProgressIndicator(
                        progress = { prepProgress ?: 0f },
                        color = MTheme.accent,
                        trackColor = MTheme.panelAlt,
                        modifier = Modifier.fillMaxWidth().height(5.dp).clip(CircleShape)
                    )
                    Text(
                        "${prepText} ${((prepProgress ?: 0f) * 100).toInt()}%",
                        color = MTheme.secondary,
                        fontSize = 11.sp
                    )
                } else {
                    LinearProgressIndicator(
                        color = MTheme.accent,
                        trackColor = MTheme.panelAlt,
                        modifier = Modifier.fillMaxWidth().height(5.dp).clip(CircleShape)
                    )
                    Text(prepText, color = MTheme.secondary, fontSize = 11.sp)
                }
            }
            if (!ready && !prepBusy) {
                Box(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(11.dp))
                        .background(MTheme.accent.copy(alpha = 0.12f))
                        .border(1.dp, MTheme.accent.copy(alpha = 0.35f), RoundedCornerShape(11.dp))
                        .clickable(enabled = readyChecked) { onPrepare() }
                        .padding(vertical = 11.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        if (!readyChecked) "正在检查模型…" else "下载并准备离线模型",
                        color = MTheme.accent,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
            }
        }

        Spacer(Modifier.height(2.dp))

        // 开始按钮
        Box(
            Modifier.fillMaxWidth()
                .clip(RoundedCornerShape(14.dp))
                .background(if (ready && !prepBusy && !starting) MTheme.accent else MTheme.accent.copy(alpha = 0.4f))
                .clickable(enabled = ready && !prepBusy && !starting) { onStart() }
                .padding(vertical = 15.dp),
            contentAlignment = Alignment.Center
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (starting) {
                    CircularProgressIndicator(color = MTheme.onAccent, strokeWidth = 2.dp, modifier = Modifier.size(18.dp))
                } else {
                    Icon(Icons.Rounded.Mic, contentDescription = null, tint = MTheme.onAccent, modifier = Modifier.size(20.dp))
                }
                Text(
                    if (starting) "正在启动录音…" else "开始录音",
                    color = MTheme.onAccent,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold
                )
            }
        }
        Text(
            if (mode == RecordingMode.INTERPRET) {
                "录音期间可锁屏或切到后台，录音与识别会继续；点击通知栏或返回 App 可停止并保存。"
            } else {
                "开始后可按电源键关闭屏幕（黑屏）或锁屏，录音与转写会继续；可从通知栏点击「停止并保存」，或点亮返回 App 停止。"
            },
            color = MTheme.muted,
            fontSize = 10.5.sp,
            lineHeight = 15.sp,
            modifier = Modifier.padding(horizontal = 4.dp)
        )
    }
}

@Composable
private fun LanguageDirectionCard(
    source: SpeechLang,
    selected: Boolean,
    enabled: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    Column(
        modifier
            .clip(RoundedCornerShape(12.dp))
            .background(if (selected) MTheme.accent.copy(alpha = 0.14f) else MTheme.panel)
            .border(1.dp, if (selected) MTheme.accent else MTheme.border, RoundedCornerShape(12.dp))
            .clickable(enabled = enabled, onClick = onClick)
            .padding(vertical = 12.dp, horizontal = 10.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Text(
            "${source.label} → ${source.other.label}",
            color = if (selected) MTheme.accent else MTheme.text,
            fontSize = 13.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
        )
        Text(
            if (source == SpeechLang.ZH) "说中文，翻译成英文" else "Speak English, translate to Chinese",
            color = MTheme.muted,
            fontSize = 9.5.sp
        )
    }
}

@Composable
private fun ModelStatusRow(title: String, ready: Boolean) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(
            Modifier.size(7.dp).clip(CircleShape).background(if (ready) MTheme.green else MTheme.muted)
        )
        Text(title, color = MTheme.text, fontSize = 12.sp, modifier = Modifier.weight(1f))
        Text(
            if (ready) "已就绪" else "未下载",
            color = if (ready) MTheme.green else MTheme.amber,
            fontSize = 10.5.sp,
            fontWeight = FontWeight.Medium
        )
    }
}

// MARK: - 录音进行中页面

@Composable
private fun RecordingActiveView(
    state: AndroidState,
    ui: RecordingUiState,
    mode: RecordingMode,
    sourceLang: SpeechLang,
    onStop: () -> Unit,
) {
    val scroll = rememberScrollState()
    val timer = String.format(Locale.US, "%02d:%02d", ui.elapsedSeconds / 60, ui.elapsedSeconds % 60)
    val tint = if (mode == RecordingMode.INTERPRET) MTheme.purple else MTheme.accent
    val level = ui.level

    LaunchedEffect(ui.segments.size, ui.partial) {
        scroll.animateScrollTo(scroll.maxValue)
    }

    Column(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
        Column(
            Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 10.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(Modifier.size(10.dp).clip(CircleShape).background(if (ui.finishing) MTheme.amber else MTheme.red))
                Text(
                    when {
                        ui.finishing -> "正在保存…"
                        mode == RecordingMode.INTERPRET -> "同声传译中 · ${sourceLang.label} → ${sourceLang.other.label}"
                        else -> "熄屏录音中"
                    },
                    color = MTheme.text,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold
                )
            }
            Text(timer, color = MTheme.text, fontSize = 38.sp, fontWeight = FontWeight.SemiBold, fontFamily = FontFamily.Monospace)
            // 电平条
            val barColor = tint
            Canvas(Modifier.fillMaxWidth().height(34.dp)) {
                val count = 28
                val gap = size.width / (count * 2f)
                val barWidth = gap
                for (i in 0 until count) {
                    val wave = abs(sin(i * 0.7 + ui.elapsedSeconds * 2.3)).toFloat()
                    val factor = if (ui.recording) (0.15f + level * (0.55f + 0.45f * wave)) else 0.12f
                    val barHeight = (size.height * factor).coerceAtLeast(3.dp.toPx())
                    val left = i * gap * 2f + gap / 2f
                    val top = (size.height - barHeight) / 2f
                    drawRoundRect(
                        color = barColor.copy(alpha = if (ui.finishing) 0.4f else 0.85f),
                        topLeft = Offset(left, top),
                        size = Size(barWidth, barHeight),
                        cornerRadius = CornerRadius(barWidth / 2f, barWidth / 2f)
                    )
                }
            }
            Text(
                if (ui.finishing) "正在保存音频与文字稿…" else "手机黑屏/锁屏中，录音与实时转写会继续",
                color = MTheme.muted,
                fontSize = 10.5.sp
            )
        }

        // 实时文字卡片
        Column(
            Modifier.weight(1f).fillMaxWidth()
                .clip(RoundedCornerShape(14.dp)).background(MTheme.panel)
                .border(1.dp, MTheme.border, RoundedCornerShape(14.dp))
                .verticalScroll(scroll)
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            if (ui.segments.isEmpty() && ui.partial.isEmpty()) {
                Column(
                    Modifier.fillMaxWidth().padding(top = 40.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Icon(Icons.Rounded.GraphicEq, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(28.dp))
                    Text(
                        "开始说话，文字会实时出现在这里…",
                        color = MTheme.muted,
                        fontSize = 12.sp,
                        textAlign = TextAlign.Center
                    )
                }
            }
            ui.segments.forEach { segment ->
                if (mode == RecordingMode.INTERPRET) {
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(segment.text, color = MTheme.text, fontSize = 14.sp, lineHeight = 21.sp, fontWeight = FontWeight.Medium)
                        when {
                            !segment.translation.isNullOrBlank() -> Text(
                                segment.translation,
                                color = MTheme.purple,
                                fontSize = 13.sp,
                                lineHeight = 19.sp
                            )
                            segment.translating -> Text("翻译中…", color = MTheme.muted, fontSize = 11.sp)
                            else -> Text("未获得译文", color = MTheme.muted, fontSize = 11.sp)
                        }
                    }
                } else {
                    Text(segment.text, color = MTheme.text, fontSize = 14.sp, lineHeight = 22.sp)
                }
            }
            if (ui.partial.isNotBlank()) {
                Text(
                    ui.partial,
                    color = if (mode == RecordingMode.INTERPRET) MTheme.purple.copy(alpha = 0.8f) else MTheme.secondary,
                    fontSize = 14.sp,
                    lineHeight = 21.sp
                )
            }
        }

        // 底部结束按钮
        Box(
            Modifier.fillMaxWidth().padding(vertical = 14.dp)
                .clip(RoundedCornerShape(14.dp))
                .background(if (ui.finishing) MTheme.red.copy(alpha = 0.45f) else MTheme.red)
                .clickable(enabled = !ui.finishing) { onStop() }
                .padding(vertical = 15.dp),
            contentAlignment = Alignment.Center
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (ui.finishing) {
                    CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(18.dp))
                } else {
                    Icon(Icons.Rounded.Stop, contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp))
                }
                Text(
                    if (ui.finishing) "正在保存…" else "结束并保存",
                    color = Color.White,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold
                )
            }
        }
    }
}

// MARK: - 保存结果页面

@Composable
private fun RecordingSavedView(
    ui: RecordingUiState,
    mode: RecordingMode,
    onShareAudio: () -> Unit,
    onShareText: () -> Unit,
    onDone: () -> Unit,
) {
    val duration = String.format(Locale.US, "%02d:%02d", ui.savedAudioSeconds / 60, ui.savedAudioSeconds % 60)
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 18.dp).padding(top = 26.dp, bottom = 26.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        Box(
            Modifier.size(76.dp).clip(CircleShape).background(MTheme.green.copy(alpha = 0.15f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(Icons.Rounded.CheckCircle, contentDescription = null, tint = MTheme.green, modifier = Modifier.size(42.dp))
        }
        Text("录音已保存", color = MTheme.text, fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
        Text(
            "${mode.title} · 时长 $duration · 共 ${ui.segments.size} 段文字",
            color = MTheme.secondary,
            fontSize = 12.sp
        )

        Column(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(MTheme.panel)
                .border(1.dp, MTheme.border, RoundedCornerShape(14.dp)).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            SavedFileRow(
                icon = Icons.Rounded.GraphicEq,
                tint = MTheme.accent,
                title = "录音音频",
                fileName = ui.savedAudioName.ifEmpty { File(ui.savedAudioPath.orEmpty()).name },
                detail = "WAV · $duration"
            )
            Box(Modifier.fillMaxWidth().height(1.dp).background(MTheme.border.copy(alpha = 0.6f)))
            SavedFileRow(
                icon = Icons.Rounded.Mic,
                tint = MTheme.green,
                title = if (mode == RecordingMode.INTERPRET) "双语文字稿" else "录音文字稿",
                fileName = ui.savedTextPath?.let { File(it).name } ?: "文字稿.txt",
                detail = "${ui.segments.size} 段 · ${ui.segments.sumOf { it.text.length }} 字"
            )
        }

        Column(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(MTheme.panelAlt).padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Text("保存位置", color = MTheme.secondary, fontSize = 10.5.sp)
            Text(
                "下载/OpenLawyer/录音（Android 10+ 文件管理器可见）；App 内目录：files/recordings/",
                color = MTheme.text,
                fontSize = 11.5.sp,
                lineHeight = 17.sp
            )
        }

        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            OutlinedAction(
                text = "分享音频",
                icon = Icons.Rounded.Share,
                modifier = Modifier.weight(1f),
                onClick = onShareAudio
            )
            OutlinedAction(
                text = "分享文字稿",
                icon = Icons.Rounded.Share,
                modifier = Modifier.weight(1f),
                onClick = onShareText
            )
        }

        Box(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(13.dp)).background(MTheme.accent)
                .clickable(onClick = onDone).padding(vertical = 14.dp),
            contentAlignment = Alignment.Center
        ) {
            Text("完成", color = MTheme.onAccent, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
private fun SavedFileRow(icon: ImageVector, tint: Color, title: String, fileName: String, detail: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(11.dp)) {
        Box(
            Modifier.size(38.dp).clip(RoundedCornerShape(10.dp)).background(tint.copy(alpha = 0.14f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(19.dp))
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, color = MTheme.text, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold)
            Text(fileName, color = MTheme.secondary, fontSize = 11.sp)
        }
        Text(detail, color = MTheme.muted, fontSize = 10.sp)
    }
}

@Composable
private fun OutlinedAction(
    text: String,
    icon: ImageVector,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    Row(
        modifier
            .clip(RoundedCornerShape(12.dp))
            .background(MTheme.panel)
            .border(1.dp, MTheme.border, RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 12.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(icon, contentDescription = null, tint = MTheme.accent, modifier = Modifier.size(16.dp))
        Spacer(Modifier.width(6.dp))
        Text(text, color = MTheme.text, fontSize = 12.5.sp, fontWeight = FontWeight.Medium)
    }
}

private fun shareLocalFile(context: Context, file: File, mime: String) {
    runCatching {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = mime
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(Intent.createChooser(intent, "分享或导出"))
    }
}
