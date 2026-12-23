package com.openlawyer.android

import android.Manifest
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Color as AndroidColor
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.SystemClock
import android.provider.MediaStore
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.DocumentScanner
import androidx.compose.material.icons.rounded.FlashOff
import androidx.compose.material.icons.rounded.FlashOn
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.PhotoLibrary
import androidx.compose.material.icons.rounded.QrCodeScanner
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.BottomSheetDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

// MARK: - 数据模型

data class ScanPageData(
    val id: String,
    val source: Bitmap,
    val filter: ScanFilter = ScanFilter.ENHANCE,
    val preview: Bitmap = source,
    val text: String = "",
    val ocrDone: Boolean = false,
)

private data class ScanSaveOutcome(
    val pdfBytes: ByteArray,
    val fileName: String,
    val localPath: String,
    val uploaded: Boolean,
    val uploadMessage: String,
)

object ScanStorage {
    fun save(context: Context, baseName: String, pdfBytes: ByteArray, text: String): String {
        val safe = baseName.trim().replace(Regex("[\\\\/:*?\"<>|]"), "-").ifEmpty { "扫描件" }
        val dir = File(context.filesDir, "扫描件").apply { mkdirs() }
        var unique = safe
        var counter = 2
        while (File(dir, "$unique.pdf").exists()) {
            unique = "$safe-$counter"
            counter += 1
        }
        val pdfFile = File(dir, "$unique.pdf")
        pdfFile.writeBytes(pdfBytes)
        if (text.isNotBlank()) {
            runCatching { File(dir, "$unique.txt").writeText(text) }
        }
        var visible = "文件 → OpenLawyer → 扫描件/$unique.pdf"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            runCatching {
                val resolver = context.contentResolver
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, "$unique.pdf")
                    put(MediaStore.MediaColumns.MIME_TYPE, "application/pdf")
                    put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/OpenLawyer")
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }
                val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                if (uri != null) {
                    resolver.openOutputStream(uri)?.use { it.write(pdfBytes) }
                    val done = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                    resolver.update(uri, done, null, null)
                    visible = "下载/OpenLawyer/$unique.pdf"
                }
            }
        }
        return visible
    }
}

// MARK: - 「+」操作菜单

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ScanActionMenu(
    onDismiss: () -> Unit,
    onScan: () -> Unit,
    onQr: () -> Unit,
    onRecord: () -> Unit,
) {
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = MTheme.panel,
        dragHandle = { BottomSheetDefaults.DragHandle(color = MTheme.border) },
    ) {
        Column(
            Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(bottom = 30.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Text("添加", color = MTheme.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ScanMenuTile(
                    title = "扫描文档",
                    subtitle = "拍照 · 修正 · 成 PDF",
                    icon = Icons.Rounded.DocumentScanner,
                    tint = MTheme.accent,
                    modifier = Modifier.weight(1f),
                    onClick = onScan,
                )
                ScanMenuTile(
                    title = "扫码",
                    subtitle = "配对桌面端 Mac",
                    icon = Icons.Rounded.QrCodeScanner,
                    tint = MTheme.teal,
                    modifier = Modifier.weight(1f),
                    onClick = onQr,
                )
                ScanMenuTile(
                    title = "录音",
                    subtitle = "黑屏熄屏录音 · 同声传译",
                    icon = Icons.Rounded.Mic,
                    tint = MTheme.red,
                    modifier = Modifier.weight(1f),
                    onClick = onRecord,
                )
            }
        }
    }
}

@Composable
private fun ScanMenuTile(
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
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Box(
            Modifier.size(42.dp).clip(CircleShape).background(tint.copy(alpha = 0.15f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(22.dp))
        }
        Text(title, color = MTheme.text, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
        Text(subtitle, color = MTheme.secondary, fontSize = 10.5.sp, lineHeight = 14.sp)
    }
}

// MARK: - 扫描主流程

@Composable
fun DocumentScannerDialog(state: AndroidState, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var stage by remember { mutableStateOf("capture") }
    val pages = remember { mutableStateListOf<ScanPageData>() }
    var cropSource by remember { mutableStateOf<Bitmap?>(null) }
    var selectedIndex by remember { mutableStateOf(0) }
    var activeTemplate by remember { mutableStateOf<ScanDocumentTemplate?>(null) }
    val templateSlots = remember { mutableStateListOf<Bitmap>() }

    LaunchedEffect(Unit) {
        withContext(Dispatchers.Default) { ScanProcessor.ensureLoaded() }
    }

    BackHandler(enabled = stage != "capture") {
        when (stage) {
            "crop" -> {
                cropSource = null
                stage = if (pages.isEmpty()) "capture" else "review"
            }
            "review" -> stage = "capture"
        }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Surface2(Modifier.fillMaxSize(), color = MTheme.bg) {
            Box(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
                when (stage) {
                    "capture" -> ScanCaptureScreen(
                        existingCount = pages.size,
                        onClose = onDismiss,
                        onDoneExisting = {
                            if (pages.isNotEmpty()) {
                                selectedIndex = pages.lastIndex
                                stage = "review"
                            }
                        },
                        activeTemplate = activeTemplate,
                        templateSlotIndex = templateSlots.size,
                        onSelectTemplate = { tpl ->
                            activeTemplate = tpl
                            templateSlots.clear()
                        },
                        onCaptured = { bitmap, auto ->
                            val tpl = activeTemplate
                            if (tpl != null) {
                                // 证件模版：依次收集各面/各页，集齐后自动拼成一张 A4
                                if (templateSlots.size < tpl.slots.size) templateSlots.add(bitmap)
                                if (templateSlots.size >= tpl.slots.size) {
                                    val captured = templateSlots.toList()
                                    templateSlots.clear()
                                    activeTemplate = null
                                    scope.launch {
                                        val page = withContext(Dispatchers.Default) {
                                            ScanTemplateComposer.compose(tpl, captured)
                                        }
                                        addPageAndProcess(pages, page, scope)
                                        selectedIndex = pages.lastIndex.coerceAtLeast(0)
                                        stage = "review"
                                    }
                                }
                            } else if (auto) {
                                // 自动连拍：自动矫正后直接追加一页，停留在相机继续拍下一页（对齐 iOS VisionKit 连续扫描体验）
                                addPageAndProcess(pages, bitmap, scope)
                                selectedIndex = pages.lastIndex.coerceAtLeast(0)
                            } else {
                                cropSource = bitmap
                                stage = "crop"
                            }
                        },
                    )
                    "crop" -> {
                        val bitmap = cropSource
                        if (bitmap == null) {
                            LaunchedEffect(Unit) { stage = "capture" }
                        } else {
                            ScanCropScreen(
                                bitmap = bitmap,
                                onRetake = {
                                    cropSource = null
                                    stage = "capture"
                                },
                                onCancelAll = onDismiss,
                                onDone = { corrected ->
                                    addPageAndProcess(pages, corrected, scope)
                                    cropSource = null
                                    selectedIndex = pages.lastIndex.coerceAtLeast(0)
                                    stage = "review"
                                },
                            )
                        }
                    }
                    else -> ScanReviewScreen(
                        state = state,
                        pages = pages,
                        selectedIndex = selectedIndex.coerceIn(0, (pages.size - 1).coerceAtLeast(0)),
                        onSelect = { selectedIndex = it },
                        onAddPage = { stage = "capture" },
                        onClose = onDismiss,
                    )
                }
            }
        }
    }
}

@Composable
private fun Surface2(modifier: Modifier, color: Color, content: @Composable () -> Unit) {
    Box(modifier.background(color)) { content() }
}

private fun defaultCorners(): List<Offset> = listOf(
    Offset(0.06f, 0.06f),
    Offset(0.94f, 0.06f),
    Offset(0.94f, 0.94f),
    Offset(0.06f, 0.94f),
)

private fun addPageAndProcess(
    pages: SnapshotStateList<ScanPageData>,
    corrected: Bitmap,
    scope: CoroutineScope,
) {
    val id = newId()
    pages.add(ScanPageData(id = id, source = corrected, preview = corrected))
    scope.launch {
        val enhanced = withContext(Dispatchers.Default) {
            ScanProcessor.applyFilter(corrected, ScanFilter.ENHANCE)
        }
        var index = pages.indexOfFirst { it.id == id }
        if (index >= 0) pages[index] = pages[index].copy(preview = enhanced)
        val text = runCatching {
            withContext(Dispatchers.Default) {
                ScanProcessor.recognizeText(enhanced)
            }
        }.getOrDefault("")
        index = pages.indexOfFirst { it.id == id }
        if (index >= 0) pages[index] = pages[index].copy(text = text, ocrDone = true)
    }
}

// MARK: - 拍摄页

@Composable
private fun ScanCaptureScreen(
    existingCount: Int,
    activeTemplate: ScanDocumentTemplate? = null,
    templateSlotIndex: Int = 0,
    onSelectTemplate: (ScanDocumentTemplate?) -> Unit = {},
    onClose: () -> Unit,
    onDoneExisting: () -> Unit,
    onCaptured: (Bitmap, Boolean) -> Unit,
) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val scope = rememberCoroutineScope()
    var hasPermission by remember {
        mutableStateOf(
            ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED
        )
    }
    val permissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        hasPermission = it
    }
    LaunchedEffect(Unit) {
        if (!hasPermission) permissionLauncher.launch(Manifest.permission.CAMERA)
    }
    var imageCapture by remember { mutableStateOf<ImageCapture?>(null) }
    var hasFlash by remember { mutableStateOf(false) }
    var flashOn by remember { mutableStateOf(false) }
    var capturing by remember { mutableStateOf(false) }
    var errorText by remember { mutableStateOf<String?>(null) }
    var autoCapture by remember { mutableStateOf(true) }
    var showTemplatePicker by remember { mutableStateOf(false) }
    val currentSlot = activeTemplate?.slots?.getOrNull(templateSlotIndex)
    var documentCoverage by remember { mutableStateOf(0f) }
    var documentPresent by remember { mutableStateOf(false) }
    var stableSince by remember { mutableStateOf(0L) }
    var autoArmed by remember { mutableStateOf(true) }
    var autoFlash by remember { mutableStateOf(false) }

    val galleryPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) {
            scope.launch {
                capturing = true
                val bitmap = withContext(Dispatchers.IO) {
                    ScanProcessor.loadBitmap(context, uri, 2400)
                }
                capturing = false
                if (bitmap != null) onCaptured(bitmap, false) else errorText = "读取图片失败，请重试"
            }
        }
    }

    val takePhoto: (Boolean) -> Unit = { auto ->
        val capture = imageCapture
        if (capturing) {
            Unit
        } else if (capture == null) {
            errorText = "相机尚未就绪"
            capturing = false
        } else {
            capturing = true
            errorText = null
            val executor = ContextCompat.getMainExecutor(context)
            capture.takePicture(executor, object : ImageCapture.OnImageCapturedCallback() {
                override fun onCaptureSuccess(image: ImageProxy) {
                    val rotation = image.imageInfo.rotationDegrees
                    val decoded = runCatching { image.toBitmap() }.getOrNull()
                    image.close()
                    if (decoded == null) {
                        capturing = false
                        errorText = "拍照失败，请重试"
                        return
                    }
                    scope.launch {
                        val processed = withContext(Dispatchers.Default) {
                            val rotated = ScanProcessor.rotateBitmap(decoded, rotation.toFloat())
                            var out = ScanProcessor.downscale(rotated, 2400)
                            if (auto || activeTemplate != null) {
                                val quad = ScanProcessor.detectQuad(out)
                                if (quad != null) out = ScanProcessor.warp(out, quad)
                            }
                            out
                        }
                        capturing = false
                        if (auto && activeTemplate == null) {
                            autoFlash = true
                            scope.launch {
                                delay(220)
                                autoFlash = false
                            }
                        }
                        stableSince = 0L
                        documentPresent = false
                        if (activeTemplate != null) autoArmed = false
                        onCaptured(processed, auto || activeTemplate != null)
                    }
                }

                override fun onError(exception: ImageCaptureException) {
                    capturing = false
                    errorText = "拍照失败：${exception.message.orEmpty()}"
                }
            })
        }
    }

    // 文档在取景框内稳定约 650ms 后自动拍摄；拍完需等文档移开再重新触发，避免同一页连拍多次
    LaunchedEffect(autoCapture, documentPresent, capturing, imageCapture, existingCount) {
        if (!autoCapture || !documentPresent || capturing || imageCapture == null || !autoArmed) return@LaunchedEffect
        val elapsed = SystemClock.elapsedRealtime() - stableSince
        val wait = (650L - elapsed).coerceAtLeast(0L)
        if (wait > 0) delay(wait)
        if (autoArmed && documentPresent && !capturing && autoCapture && imageCapture != null) {
            autoArmed = false
            takePhoto(true)
        }
    }

    LaunchedEffect(documentPresent, autoCapture) {
        if (!documentPresent && !autoArmed) {
            delay(550)
            if (!documentPresent) autoArmed = true
        }
    }

    Box(Modifier.fillMaxSize().background(Color.Black)) {
        if (hasPermission) {
            CameraPreview(
                modifier = Modifier.fillMaxSize(),
                lifecycleOwner = lifecycleOwner,
                onImageCaptureReady = { capture ->
                    imageCapture = capture
                    if (capture == null) errorText = "相机初始化失败，可从相册导入照片"
                },
                onFlashAvailable = { available -> hasFlash = available },
                onFrameCoverage = { coverage ->
                    val now = SystemClock.elapsedRealtime()
                    documentCoverage = coverage
                    if (coverage >= 0.20f) {
                        if (!documentPresent) {
                            documentPresent = true
                            stableSince = now
                        }
                    } else {
                        if (documentPresent) documentPresent = false
                        stableSince = 0L
                    }
                },
            )
        } else {
            Column(
                Modifier.fillMaxSize().padding(28.dp),
                verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Icon(Icons.Rounded.DocumentScanner, contentDescription = null, tint = MTheme.accent, modifier = Modifier.size(46.dp))
                Spacer(Modifier.height(14.dp))
                Text("需要相机权限才能拍摄文档", color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Medium)
                Spacer(Modifier.height(12.dp))
                BorderedActionButton("授予相机权限", { permissionLauncher.launch(Manifest.permission.CAMERA) }, tint = MTheme.accent)
                Spacer(Modifier.height(12.dp))
                TextButton(onClick = {
                    galleryPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                }) {
                    Text("从相册导入", color = MTheme.accent, fontSize = 13.sp)
                }
            }
        }

        if (hasPermission) {
            Box(
                Modifier
                    .align(Alignment.Center)
                    .fillMaxWidth(if (activeTemplate != null) 0.86f else 0.86f)
                    .aspectRatio(currentSlot?.aspect ?: 0.72f)
                    .border(2.dp, Color.White.copy(alpha = 0.85f), RoundedCornerShape(14.dp))
            )
            Text(
                when {
                    activeTemplate != null && currentSlot != null -> {
                        val tpl = activeTemplate
                        "证件模板「${tpl.title}」：请拍摄 ${currentSlot.label}（第 ${templateSlotIndex + 1}/${tpl.slots.size} 张）" +
                            if (autoCapture) " · 对准后自动拍摄" else " · 按快门拍摄"
                    }
                    !autoCapture -> "将文档放入框内，四角尽量对齐 · 手动按快门拍摄"
                    existingCount > 0 -> "已自动拍摄 $existingCount 页 · 翻到下一页，对准后会自动继续"
                    else -> if (documentCoverage >= 0.20f) "已识别文档，保持稳定将自动拍摄…" else "自动识别中 · 将文档对准取景框会自动拍摄"
                },
                color = Color.White,
                fontSize = 11.sp,
                modifier = Modifier
                    .align(Alignment.Center)
                    .offset(y = 8.dp)
                    .clip(CircleShape)
                    .background(Color.Black.copy(alpha = 0.55f))
                    .padding(horizontal = 12.dp, vertical = 6.dp)
            )
        }

        // 顶部栏
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 10.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                Modifier.size(38.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.4f))
                    .clickable(enabled = !capturing) { onClose() },
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Rounded.Close, contentDescription = "关闭", tint = Color.White, modifier = Modifier.size(20.dp))
            }
            Spacer(Modifier.weight(1f))
            Text("拍摄文档", color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.weight(1f))
            if (hasPermission && hasFlash) {
                Box(
                    Modifier.size(38.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.4f))
                        .clickable {
                            flashOn = !flashOn
                            imageCapture?.flashMode = if (flashOn) ImageCapture.FLASH_MODE_ON else ImageCapture.FLASH_MODE_OFF
                        },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        if (flashOn) Icons.Rounded.FlashOn else Icons.Rounded.FlashOff,
                        contentDescription = "闪光灯",
                        tint = if (flashOn) MTheme.amber else Color.White,
                        modifier = Modifier.size(20.dp)
                    )
                }
            } else {
                Spacer(Modifier.size(38.dp))
            }
        }

        if (hasPermission) {
            Row(
                Modifier.align(Alignment.TopCenter).padding(top = 58.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Row(
                    Modifier
                        .clip(CircleShape)
                        .background(if (autoCapture) MTheme.accent.copy(alpha = 0.85f) else Color.Black.copy(alpha = 0.55f))
                        .clickable(enabled = !capturing) {
                            autoCapture = !autoCapture
                            autoArmed = true
                            stableSince = 0L
                            documentPresent = false
                        }
                        .padding(horizontal = 12.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Icon(Icons.Rounded.DocumentScanner, contentDescription = null, tint = Color.White, modifier = Modifier.size(13.dp))
                    Text(if (autoCapture) "自动连拍：开" else "自动连拍：关", color = Color.White, fontSize = 10.5.sp, fontWeight = FontWeight.Medium)
                }
                Row(
                    Modifier
                        .clip(CircleShape)
                        .background(if (activeTemplate != null) MTheme.teal.copy(alpha = 0.90f) else Color.Black.copy(alpha = 0.55f))
                        .clickable(enabled = !capturing) { showTemplatePicker = true }
                        .padding(horizontal = 12.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Icon(Icons.Rounded.PhotoLibrary, contentDescription = null, tint = Color.White, modifier = Modifier.size(13.dp))
                    Text(activeTemplate?.let { "模板：${it.title}" } ?: "证件模板", color = Color.White, fontSize = 10.5.sp, fontWeight = FontWeight.Medium)
                }
            }
        }

        // 底部操作栏
        if (hasPermission) {
            Row(
                Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .background(Color.Black.copy(alpha = 0.45f))
                    .padding(top = 14.dp, bottom = 26.dp),
                horizontalArrangement = Arrangement.SpaceEvenly,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(
                    Modifier.width(64.dp).clip(RoundedCornerShape(10.dp))
                        .clickable(enabled = !capturing) {
                            galleryPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                        }
                        .padding(vertical = 4.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(3.dp)
                ) {
                    Icon(Icons.Rounded.PhotoLibrary, contentDescription = "相册", tint = Color.White, modifier = Modifier.size(22.dp))
                    Text("相册导入", color = Color.White, fontSize = 10.sp)
                }

                Box(
                    Modifier
                        .size(72.dp)
                        .clip(CircleShape)
                        .border(4.dp, Color.White, CircleShape)
                        .padding(6.dp)
                        .clip(CircleShape)
                        .background(if (capturing) Color.White.copy(alpha = 0.6f) else Color.White)
                        .clickable(enabled = !capturing && imageCapture != null) {
                            takePhoto(false)
                        },
                    contentAlignment = Alignment.Center
                ) {
                    Box(Modifier.fillMaxSize().clip(CircleShape).background(Color.White))
                }

                Column(
                    Modifier.width(64.dp).clip(RoundedCornerShape(10.dp))
                        .clickable(enabled = existingCount > 0 && !capturing) { onDoneExisting() }
                        .padding(vertical = 4.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(3.dp)
                ) {
                    if (existingCount > 0) {
                        Icon(Icons.Rounded.Check, contentDescription = "完成", tint = MTheme.green, modifier = Modifier.size(22.dp))
                        Text("完成 $existingCount 页", color = Color.White, fontSize = 10.sp)
                    } else {
                        Spacer(Modifier.size(22.dp))
                        Text("", fontSize = 10.sp)
                    }
                }
            }
        }

        if (autoFlash) {
            Box(Modifier.fillMaxSize().background(Color.White.copy(alpha = 0.20f)))
        }

        if (capturing) {
            Box(
                Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.5f)),
                contentAlignment = Alignment.Center
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    CircularProgressIndicator(color = Color.White, strokeWidth = 2.5.dp, modifier = Modifier.size(32.dp))
                    Text("正在处理…", color = Color.White, fontSize = 12.sp)
                }
            }
        }

        if (showTemplatePicker) {
            ScanTemplatePickerDialog(
                selected = activeTemplate,
                onSelect = { tpl ->
                    onSelectTemplate(tpl)
                    showTemplatePicker = false
                },
                onDismiss = { showTemplatePicker = false }
            )
        }

        errorText?.let { message ->
            AlertDialog(
                onDismissRequest = { errorText = null },
                containerColor = MTheme.panel,
                title = { Text("提示", color = MTheme.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold) },
                text = { Text(message, color = MTheme.secondary, fontSize = 13.sp) },
                confirmButton = {
                    TextButton(onClick = { errorText = null }) { Text("知道了", color = MTheme.accent) }
                }
            )
        }
    }
}

@Composable
private fun CameraPreview(
    modifier: Modifier,
    lifecycleOwner: androidx.lifecycle.LifecycleOwner,
    onImageCaptureReady: (ImageCapture?) -> Unit,
    onFlashAvailable: (Boolean) -> Unit,
    onFrameCoverage: (Float) -> Unit,
) {
    val context = LocalContext.current
    val previewView = remember {
        PreviewView(context).apply { scaleType = PreviewView.ScaleType.FILL_CENTER }
    }
    val coverageCallback by rememberUpdatedState(onFrameCoverage)
    val analysisExecutor = remember { Executors.newSingleThreadExecutor() }
    val lastAnalysis = remember { longArrayOf(0L) }
    DisposableEffect(lifecycleOwner) {
        val future = ProcessCameraProvider.getInstance(context)
        val executor = ContextCompat.getMainExecutor(context)
        val listener = Runnable {
            runCatching {
                val provider = future.get()
                val preview = Preview.Builder().build().also { it.setSurfaceProvider(previewView.surfaceProvider) }
                val capture = ImageCapture.Builder()
                    .setCaptureMode(ImageCapture.CAPTURE_MODE_MAXIMIZE_QUALITY)
                    .build()
                val analysis = ImageAnalysis.Builder()
                    .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                    .setTargetResolution(android.util.Size(960, 720))
                    .build()
                analysis.setAnalyzer(analysisExecutor) { image ->
                    val now = SystemClock.elapsedRealtime()
                    if (now - lastAnalysis[0] >= 260L) {
                        lastAnalysis[0] = now
                        val coverage = ScanProcessor.detectDocumentCoverage(image)
                        executor.execute { coverageCallback(coverage) }
                    }
                    image.close()
                }
                provider.unbindAll()
                val camera = provider.bindToLifecycle(
                    lifecycleOwner,
                    androidx.camera.core.CameraSelector.DEFAULT_BACK_CAMERA,
                    preview,
                    capture,
                    analysis
                )
                onImageCaptureReady(capture)
                onFlashAvailable(camera.cameraInfo.hasFlashUnit())
            }.onFailure {
                onImageCaptureReady(null)
            }
        }
        future.addListener(listener, executor)
        onDispose {
            onImageCaptureReady(null)
            runCatching { future.get().unbindAll() }
            runCatching { analysisExecutor.shutdown() }
        }
    }
    androidx.compose.ui.viewinterop.AndroidView(
        factory = { previewView },
        modifier = modifier
    )
}

// MARK: - 边框修正页

@Composable
private fun ScanCropScreen(
    bitmap: Bitmap,
    onRetake: () -> Unit,
    onCancelAll: () -> Unit,
    onDone: (Bitmap) -> Unit,
) {
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current
    var working by remember(bitmap) { mutableStateOf(bitmap) }
    val cornersState = remember(bitmap) { mutableStateOf(defaultCorners()) }
    var detecting by remember { mutableStateOf(true) }
    var processing by remember { mutableStateOf(false) }
    var detectTrigger by remember { mutableStateOf(0) }

    LaunchedEffect(working, detectTrigger) {
        detecting = true
        val source = working
        val detected = withContext(Dispatchers.Default) { ScanProcessor.detectQuad(source) }
        if (detected != null && detected.size == 4 && source.width > 0 && source.height > 0) {
            cornersState.value = detected.map { point ->
                Offset(
                    (point.x / source.width).toFloat().coerceIn(0f, 1f),
                    (point.y / source.height).toFloat().coerceIn(0f, 1f)
                )
            }
        }
        detecting = false
    }

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(
            title = "修正边框",
            leftText = "重拍",
            onLeftClick = onRetake,
            trailing = {
                TopTextButton(
                    text = if (processing) "处理中…" else "下一步",
                    enabled = !processing && !detecting,
                ) {
                    val source = working
                    val points = cornersState.value.map {
                        org.opencv.core.Point(
                            (it.x * source.width).toDouble(),
                            (it.y * source.height).toDouble()
                        )
                    }
                    scope.launch {
                        processing = true
                        val corrected = withContext(Dispatchers.Default) { ScanProcessor.warp(source, points) }
                        processing = false
                        onDone(corrected)
                    }
                }
            }
        )

        BoxWithConstraints(
            Modifier.weight(1f).fillMaxWidth().padding(12.dp),
            contentAlignment = Alignment.Center
        ) {
            val cw = constraints.maxWidth.toFloat()
            val ch = constraints.maxHeight.toFloat()
            val imgW = working.width.toFloat().coerceAtLeast(1f)
            val imgH = working.height.toFloat().coerceAtLeast(1f)
            val fit = min(cw / imgW, ch / imgH)
            val widthDp = with(density) { (imgW * fit).toDp() }
            val heightDp = with(density) { (imgH * fit).toDp() }
            var boxSize by remember { mutableStateOf(IntSize.Zero) }
            val corners = cornersState.value
            val accentColor = MTheme.accent

            Box(
                Modifier
                    .size(widthDp, heightDp)
                    .background(Color.Black)
                    .onSizeChanged { boxSize = it }
            ) {
                Image(
                    bitmap = working.asImageBitmap(),
                    contentDescription = "待校正文档",
                    contentScale = ContentScale.FillBounds,
                    modifier = Modifier.fillMaxSize()
                )
                Canvas(Modifier.matchParentSize()) {
                    val points = corners.map { Offset(it.x * size.width, it.y * size.height) }
                    if (points.size == 4) {
                        val dimPath = Path().apply {
                            fillType = PathFillType.EvenOdd
                            addRect(Rect(0f, 0f, size.width, size.height))
                            moveTo(points[0].x, points[0].y)
                            lineTo(points[1].x, points[1].y)
                            lineTo(points[2].x, points[2].y)
                            lineTo(points[3].x, points[3].y)
                            close()
                        }
                        drawPath(dimPath, Color.Black.copy(alpha = 0.55f))
                        val edge = Path().apply {
                            moveTo(points[0].x, points[0].y)
                            lineTo(points[1].x, points[1].y)
                            lineTo(points[2].x, points[2].y)
                            lineTo(points[3].x, points[3].y)
                            close()
                        }
                        drawPath(edge, accentColor, style = Stroke(width = 2.dp.toPx()))
                        points.forEach { point ->
                            drawCircle(Color.White, radius = 9.dp.toPx(), center = point)
                            drawCircle(accentColor, radius = 5.dp.toPx(), center = point)
                        }
                    }
                }
                Box(
                    Modifier
                        .matchParentSize()
                        .pointerInput(boxSize, working) {
                            var activeIndex = -1
                            detectDragGestures(
                                onDragStart = { start ->
                                    if (boxSize.width > 0 && boxSize.height > 0) {
                                        val nx = start.x / boxSize.width
                                        val ny = start.y / boxSize.height
                                        var best = -1
                                        var bestDistance = Float.MAX_VALUE
                                        cornersState.value.forEachIndexed { index, corner ->
                                            val distance = hypot(corner.x - nx, corner.y - ny)
                                            if (distance < bestDistance) {
                                                bestDistance = distance
                                                best = index
                                            }
                                        }
                                        activeIndex = if (bestDistance < 0.18f) best else -1
                                    } else {
                                        activeIndex = -1
                                    }
                                },
                                onDrag = { change, _ ->
                                    if (activeIndex >= 0 && boxSize.width > 0 && boxSize.height > 0) {
                                        change.consume()
                                        val nx = (change.position.x / boxSize.width).coerceIn(0f, 1f)
                                        val ny = (change.position.y / boxSize.height).coerceIn(0f, 1f)
                                        val updated = cornersState.value.toMutableList()
                                        updated[activeIndex] = Offset(nx, ny)
                                        cornersState.value = updated
                                    }
                                },
                                onDragEnd = { activeIndex = -1 },
                                onDragCancel = { activeIndex = -1 }
                            )
                        }
                )
                if (detecting) {
                    Box(
                        Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.35f)),
                        contentAlignment = Alignment.Center
                    ) {
                        Column(
                            Modifier.clip(RoundedCornerShape(10.dp)).background(MTheme.panel.copy(alpha = 0.92f))
                                .padding(horizontal = 14.dp, vertical = 10.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            CircularProgressIndicator(color = MTheme.accent, strokeWidth = 2.dp, modifier = Modifier.size(18.dp))
                            Text("正在自动识别文档边缘…", color = MTheme.text, fontSize = 11.sp)
                        }
                    }
                }
            }
        }

        Column(
            Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(bottom = 18.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text(
                if (detecting) "正在自动识别边框" else "拖动四个圆点贴合文档四角，点击「下一步」自动透视矫正",
                color = MTheme.secondary,
                fontSize = 11.sp,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth()
            )
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                CropToolButton("全选", Modifier.weight(1f)) {
                    cornersState.value = listOf(
                        Offset(0f, 0f), Offset(1f, 0f), Offset(1f, 1f), Offset(0f, 1f)
                    )
                }
                CropToolButton("自动识别", Modifier.weight(1f)) { detectTrigger += 1 }
                CropToolButton("旋转", Modifier.weight(1f)) {
                    if (!processing) {
                        scope.launch {
                            processing = true
                            val rotated = withContext(Dispatchers.Default) {
                                ScanProcessor.rotateBitmap(working, 90f)
                            }
                            working = rotated
                            processing = false
                        }
                    }
                }
            }
            TextButton(
                onClick = onCancelAll,
                modifier = Modifier.align(Alignment.CenterHorizontally)
            ) {
                Text("放弃本次扫描", color = MTheme.muted, fontSize = 12.sp)
            }
        }
    }
}

@Composable
private fun CropToolButton(text: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Text(
        text,
        color = MTheme.text,
        fontSize = 12.sp,
        fontWeight = FontWeight.Medium,
        textAlign = TextAlign.Center,
        modifier = modifier
            .clip(RoundedCornerShape(10.dp))
            .background(MTheme.panel)
            .border(1.dp, MTheme.border, RoundedCornerShape(10.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 10.dp)
    )
}

// MARK: - 预览与导出页

@Composable
private fun ScanReviewScreen(
    state: AndroidState,
    pages: SnapshotStateList<ScanPageData>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    onAddPage: () -> Unit,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val defaultName = remember {
        "扫描件-" + SimpleDateFormat("yyyyMMdd-HHmm", Locale.CHINA).format(Date())
    }
    var fileName by remember { mutableStateOf(defaultName) }
    var busy by remember { mutableStateOf(false) }
    var busyText by remember { mutableStateOf("") }
    var outcome by remember { mutableStateOf<ScanSaveOutcome?>(null) }
    var errorText by remember { mutableStateOf<String?>(null) }
    val current = pages.getOrNull(selectedIndex)
    val pendingOcr = pages.count { !it.ocrDone }

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(
            title = "扫描件预览（${pages.size} 页）",
            leftText = "关闭",
            onLeftClick = onClose,
            trailing = {
                TopTextButton("添加") { onAddPage() }
            }
        )

        Column(
            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())
                .padding(horizontal = 14.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            // 当前页大图预览
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(320.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(Color.White)
                    .border(1.dp, MTheme.border, RoundedCornerShape(14.dp))
            ) {
                if (current != null) {
                    Image(
                        bitmap = current.preview.asImageBitmap(),
                        contentDescription = "扫描件预览",
                        contentScale = ContentScale.Fit,
                        modifier = Modifier.fillMaxSize().padding(6.dp)
                    )
                    Text(
                        "${selectedIndex + 1} / ${pages.size}",
                        color = Color.White,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier
                            .align(Alignment.TopEnd)
                            .padding(10.dp)
                            .clip(CircleShape)
                            .background(Color.Black.copy(alpha = 0.55f))
                            .padding(horizontal = 8.dp, vertical = 4.dp)
                    )
                }
            }

            // 滤镜
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ScanFilter.entries.forEach { filter ->
                    val selected = current?.filter == filter
                    Text(
                        filter.label,
                        color = if (selected) MTheme.onAccent else MTheme.secondary,
                        fontSize = 12.sp,
                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                        textAlign = TextAlign.Center,
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(9.dp))
                            .background(if (selected) MTheme.accent else MTheme.panel)
                            .border(1.dp, if (selected) Color.Transparent else MTheme.border, RoundedCornerShape(9.dp))
                            .clickable(enabled = current != null && current.filter != filter) {
                                val page = current ?: return@clickable
                                val index = pages.indexOfFirst { it.id == page.id }
                                if (index < 0) return@clickable
                                pages[index] = pages[index].copy(filter = filter)
                                scope.launch {
                                    val filtered = withContext(Dispatchers.Default) {
                                        ScanProcessor.applyFilter(page.source, filter)
                                    }
                                    val updatedIndex = pages.indexOfFirst { it.id == page.id }
                                    if (updatedIndex >= 0) {
                                        pages[updatedIndex] = pages[updatedIndex].copy(preview = filtered)
                                    }
                                }
                            }
                            .padding(vertical = 9.dp)
                    )
                }
            }

            // 页面缩略图
            Row(
                Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(vertical = 2.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                pages.forEachIndexed { index, page ->
                    Box {
                        Image(
                            bitmap = page.preview.asImageBitmap(),
                            contentDescription = "第 ${index + 1} 页",
                            contentScale = ContentScale.Crop,
                            modifier = Modifier
                                .size(width = 68.dp, height = 88.dp)
                                .clip(RoundedCornerShape(8.dp))
                                .background(Color.White)
                                .border(
                                    if (index == selectedIndex) 2.dp else 1.dp,
                                    if (index == selectedIndex) MTheme.accent else MTheme.border,
                                    RoundedCornerShape(8.dp)
                                )
                                .clickable { onSelect(index) }
                        )
                        Box(
                            Modifier
                                .align(Alignment.TopEnd)
                                .offset(x = 5.dp, y = (-5).dp)
                                .size(20.dp)
                                .clip(CircleShape)
                                .background(MTheme.red)
                                .clickable {
                                    pages.removeAt(index)
                                    if (pages.isEmpty()) {
                                        onClose()
                                    } else {
                                        onSelect(selectedIndex.coerceAtMost(pages.lastIndex))
                                    }
                                },
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(Icons.Rounded.Close, contentDescription = "删除", tint = Color.White, modifier = Modifier.size(12.dp))
                        }
                    }
                }
                // 加一页
                Column(
                    Modifier
                        .size(width = 68.dp, height = 88.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .background(MTheme.accent.copy(alpha = 0.12f))
                        .clickable { onAddPage() },
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center
                ) {
                    Icon(Icons.Rounded.Add, contentDescription = null, tint = MTheme.accent, modifier = Modifier.size(20.dp))
                    Text("加一页", color = MTheme.accent, fontSize = 9.sp)
                }
            }

            // 识别文字
            Column(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(MTheme.panel)
                    .border(1.dp, MTheme.border, RoundedCornerShape(12.dp)).padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("识别文字", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    Spacer(Modifier.weight(1f))
                    if (pendingOcr > 0) {
                        Text("正在识别（剩余 $pendingOcr 页）", color = MTheme.accent, fontSize = 10.sp)
                    } else if (current != null && current.text.isNotEmpty()) {
                        Text(
                            "复制",
                            color = MTheme.accent,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Medium,
                            modifier = Modifier.clip(RoundedCornerShape(6.dp)).clickable {
                                copyToClipboard(context, current.text)
                                state.showToast("已复制识别文字")
                            }.padding(horizontal = 6.dp, vertical = 3.dp)
                        )
                    }
                }
                val text = current?.text.orEmpty()
                Text(
                    when {
                        current == null -> ""
                        !current.ocrDone -> "正在识别文字，请稍候…"
                        text.isEmpty() -> "本页没有识别到文字，可切换「增强」或「黑白」滤镜"
                        else -> text
                    },
                    color = MTheme.secondary,
                    fontSize = 11.5.sp,
                    lineHeight = 17.sp
                )
            }
            Spacer(Modifier.height(8.dp))
        }

        // 底部保存栏
        Column(
            Modifier.fillMaxWidth().background(MTheme.bg).padding(horizontal = 14.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("文件名", color = MTheme.secondary, fontSize = 11.sp)
                BasicTextField(
                    value = fileName,
                    onValueChange = { fileName = it },
                    singleLine = true,
                    textStyle = TextStyle(color = MTheme.text, fontSize = 12.sp),
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(8.dp))
                        .background(MTheme.panel)
                        .border(1.dp, MTheme.border, RoundedCornerShape(8.dp))
                        .padding(horizontal = 10.dp, vertical = 8.dp),
                    decorationBox = { inner ->
                        Box {
                            if (fileName.isEmpty()) {
                                Text("扫描件", color = MTheme.muted, fontSize = 12.sp)
                            }
                            inner()
                        }
                    }
                )
                Text(".pdf", color = MTheme.muted, fontSize = 11.sp)
            }
            val hubConnected = state.currentHubClient() != null
            val buttonText = if (hubConnected) "保存 PDF 并传到 Mac（${pages.size} 页）" else "保存 PDF 到本机（${pages.size} 页）"
            Box(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(if (busy || pages.isEmpty() || pendingOcr > 0) MTheme.accent.copy(alpha = 0.5f) else MTheme.accent)
                    .clickable(enabled = !busy && pages.isNotEmpty() && pendingOcr == 0) {
                        val snapshot = pages.toList()
                        val baseName = fileName.trim().ifEmpty { defaultName }
                        busy = true
                        busyText = "正在生成 PDF…"
                        scope.launch {
                            val result = withContext(Dispatchers.IO) {
                                runCatching {
                                    val pdf = ScanProcessor.createPdf(snapshot.map { it.preview })
                                    val ocrText = snapshot.joinToString("\n\n") { it.text }
                                    val localPath = ScanStorage.save(context, baseName, pdf, ocrText)
                                    var uploaded = false
                                    var uploadMessage = ""
                                    val client = state.currentHubClient()
                                    if (client != null) {
                                        val upload = runCatching {
                                            HubApi.uploadScan(client.first, client.second, "$baseName.pdf", pdf)
                                        }.getOrNull()
                                        if (upload != null) {
                                            uploaded = upload.ok
                                            uploadMessage = if (upload.ok) {
                                                upload.fileName.ifEmpty { "$baseName.pdf" }
                                            } else {
                                                upload.message.ifEmpty { "Mac 端保存失败" }
                                            }
                                        } else {
                                            uploadMessage = "无法连接 Mac，未上传"
                                        }
                                    } else {
                                        uploadMessage = "尚未连接 Mac，未上传"
                                    }
                                    ScanSaveOutcome(
                                        pdfBytes = pdf,
                                        fileName = "$baseName.pdf",
                                        localPath = localPath,
                                        uploaded = uploaded,
                                        uploadMessage = uploadMessage,
                                    )
                                }
                            }
                            busy = false
                            busyText = ""
                            result.onSuccess { outcome = it }
                                .onFailure { errorText = "保存失败：${it.message ?: "未知错误"}" }
                        }
                    }
                    .padding(vertical = 13.dp),
                contentAlignment = Alignment.Center
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (busy) {
                        CircularProgressIndicator(color = MTheme.onAccent, strokeWidth = 2.dp, modifier = Modifier.size(16.dp))
                    }
                    Text(buttonText, color = MTheme.onAccent, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }

    if (busy) {
        Box(
            Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.35f)),
            contentAlignment = Alignment.Center
        ) {
            Column(
                Modifier.clip(RoundedCornerShape(14.dp)).background(MTheme.panel)
                    .padding(horizontal = 22.dp, vertical = 18.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                CircularProgressIndicator(color = MTheme.accent, strokeWidth = 2.5.dp, modifier = Modifier.size(28.dp))
                Text(busyText, color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.Medium)
            }
        }
    }

    outcome?.let { saved ->
        val message = buildString {
            append("已保存到本机：")
            append(saved.localPath)
            append("\n\n")
            if (saved.uploaded) {
                append("已传到 Mac 工作文档：")
                append(saved.uploadMessage)
            } else {
                append(saved.uploadMessage)
            }
        }
        AlertDialog(
            onDismissRequest = { },
            containerColor = MTheme.panel,
            title = { Text("PDF 已生成", color = MTheme.text, fontSize = 17.sp, fontWeight = FontWeight.SemiBold) },
            text = { Text(message, color = MTheme.secondary, fontSize = 13.sp, lineHeight = 19.sp) },
            confirmButton = {
                TextButton(onClick = {
                    outcome = null
                    onClose()
                }) { Text("完成", color = MTheme.accent) }
            },
            dismissButton = {
                TextButton(onClick = {
                    shareBytes(context, saved.pdfBytes, saved.fileName, "application/pdf")
                }) { Text("分享 / 导出", color = MTheme.accent) }
            }
        )
    }

    errorText?.let { message ->
        AlertDialog(
            onDismissRequest = { errorText = null },
            containerColor = MTheme.panel,
            title = { Text("保存失败", color = MTheme.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold) },
            text = { Text(message, color = MTheme.secondary, fontSize = 13.sp) },
            confirmButton = {
                TextButton(onClick = { errorText = null }) { Text("知道了", color = MTheme.accent) }
            }
        )
    }
}


// MARK: - 证件模版选择

@Composable
private fun ScanTemplatePickerDialog(
    selected: ScanDocumentTemplate?,
    onSelect: (ScanDocumentTemplate?) -> Unit,
    onDismiss: () -> Unit,
) {
    var choice by remember { mutableStateOf(selected ?: ScanDocumentTemplate.ID_CARD) }
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Column(
            Modifier.fillMaxWidth().padding(horizontal = 14.dp)
                .clip(RoundedCornerShape(18.dp)).background(MTheme.bg).padding(16.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text("扫描证件模板", color = MTheme.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                    Text("选择证件类型，按引导拍摄各面/各页，自动拼成一张标准 A4 页面", color = MTheme.secondary, fontSize = 10.5.sp, lineHeight = 14.sp)
                }
                Text("取消", color = MTheme.secondary, fontSize = 12.sp,
                    modifier = Modifier.clip(RoundedCornerShape(8.dp)).clickable(onClick = onDismiss).padding(8.dp))
            }
            Spacer(Modifier.height(12.dp))
            Column(
                Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                ScanDocumentTemplate.values().toList().chunked(2).forEach { pair ->
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        pair.forEach { tpl ->
                            val isSelected = choice == tpl
                            val previewTint = MTheme.teal
                            Column(
                                Modifier.weight(1f).clip(RoundedCornerShape(12.dp))
                                    .background(if (isSelected) MTheme.accent.copy(alpha = 0.08f) else MTheme.panel)
                                    .border(if (isSelected) 1.6.dp else 1.dp, if (isSelected) MTheme.accent.copy(alpha = 0.65f) else MTheme.border, RoundedCornerShape(12.dp))
                                    .clickable { choice = tpl }
                                    .padding(9.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(5.dp)
                            ) {
                                // A4 页面缩略示意
                                Box(
                                    Modifier.fillMaxWidth().aspectRatio(1240f / 1754f)
                                        .clip(RoundedCornerShape(7.dp)).background(Color.White)
                                        .border(1.dp, MTheme.border, RoundedCornerShape(7.dp))
                                ) {
                                    Canvas(Modifier.fillMaxSize()) {
                                        val isCard = tpl.previewStyle == "two_card"
                                        tpl.slots.forEach { slot ->
                                            val topLeft = Offset(slot.x * size.width, slot.y * size.height)
                                            val sz = Size(slot.w * size.width, slot.h * size.height)
                                            drawRoundRect(
                                                color = previewTint.copy(alpha = 0.10f),
                                                topLeft = topLeft,
                                                size = sz,
                                                cornerRadius = CornerRadius(4f, 4f)
                                            )
                                            drawRoundRect(
                                                color = previewTint.copy(alpha = 0.55f),
                                                topLeft = topLeft,
                                                size = sz,
                                                cornerRadius = CornerRadius(4f, 4f),
                                                style = Stroke(width = 1.5f)
                                            )
                                            if (isCard) {
                                                drawCircle(
                                                    color = previewTint.copy(alpha = 0.26f),
                                                    radius = min(sz.width, sz.height) * 0.18f,
                                                    center = Offset(topLeft.x + sz.width * 0.78f, topLeft.y + sz.height * 0.5f)
                                                )
                                                drawRoundRect(
                                                    color = previewTint.copy(alpha = 0.48f),
                                                    topLeft = Offset(topLeft.x + sz.width * 0.08f, topLeft.y + sz.height * 0.34f),
                                                    size = Size(sz.width * 0.42f, sz.height * 0.12f),
                                                    cornerRadius = CornerRadius(2f, 2f)
                                                )
                                                drawRoundRect(
                                                    color = previewTint.copy(alpha = 0.26f),
                                                    topLeft = Offset(topLeft.x + sz.width * 0.08f, topLeft.y + sz.height * 0.58f),
                                                    size = Size(sz.width * 0.30f, sz.height * 0.10f),
                                                    cornerRadius = CornerRadius(2f, 2f)
                                                )
                                            } else {
                                                drawRoundRect(
                                                    color = previewTint.copy(alpha = 0.52f),
                                                    topLeft = Offset(topLeft.x + sz.width * 0.08f, topLeft.y + sz.height * 0.12f),
                                                    size = Size(sz.width * 0.38f, sz.height * 0.07f),
                                                    cornerRadius = CornerRadius(2f, 2f)
                                                )
                                                for (line in 0..<3) {
                                                    drawRoundRect(
                                                        color = previewTint.copy(alpha = 0.22f),
                                                        topLeft = Offset(topLeft.x + sz.width * 0.08f, topLeft.y + sz.height * (0.30f + line * 0.16f)),
                                                        size = Size(sz.width * (if (line == 2) 0.46f else 0.72f), sz.height * 0.055f),
                                                        cornerRadius = CornerRadius(2f, 2f)
                                                    )
                                                }
                                                if (tpl.id == "business_license" || tpl.id == "property_cert") {
                                                    drawCircle(
                                                        color = previewTint.copy(alpha = 0.60f),
                                                        radius = min(sz.width, sz.height) * 0.085f,
                                                        center = Offset(topLeft.x + sz.width * 0.86f, topLeft.y + sz.height * 0.82f),
                                                        style = Stroke(width = 1.4f)
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }
                                Text(tpl.title, color = if (isSelected) MTheme.accent else MTheme.text, fontSize = 11.5.sp, fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium, maxLines = 1)
                                Text(tpl.subtitle, color = MTheme.muted, fontSize = 8.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                        if (pair.size == 1) Spacer(Modifier.weight(1f))
                    }
                }
            }
            Spacer(Modifier.height(12.dp))
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("普通文档扫描", color = MTheme.secondary, fontSize = 11.5.sp,
                    modifier = Modifier.clip(RoundedCornerShape(8.dp)).clickable { onSelect(null) }.padding(horizontal = 6.dp, vertical = 8.dp))
                Spacer(Modifier.weight(1f))
                Text("使用此模板", color = Color.White, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.clip(CircleShape).background(MTheme.accent).clickable { onSelect(choice) }.padding(horizontal = 20.dp, vertical = 10.dp))
            }
        }
    }
}
