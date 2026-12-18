package com.openlawyer.android

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.ParcelFileDescriptor
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.FileProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

// MARK: - Symbols

@Composable
fun SymbolIcon(name: String, tint: Color, size: Dp = 16.dp, modifier: Modifier = Modifier) {
    val icon: ImageVector = when {
        name.contains("sparkles") -> Icons.Rounded.AutoAwesome
        name.contains("megaphone") -> Icons.Rounded.Campaign
        name.contains("person.2") || name == "people" -> Icons.Rounded.People
        name.contains("person.crop.circle") || name == "person" -> Icons.Rounded.Person
        name.contains("person") -> Icons.Rounded.Person
        name.contains("doc.text") || name.contains("doc.richtext") -> Icons.Rounded.Description
        name.contains("calendar") -> Icons.Rounded.CalendarMonth
        name.contains("antenna") -> Icons.Rounded.Sensors
        name.contains("grid") || name.contains("square.grid") -> Icons.Rounded.GridView
        name.contains("briefcase") -> Icons.Rounded.Work
        name.contains("checkmark.shield") || name.contains("shield") -> Icons.Rounded.Verified
        name.contains("checkmark") || name.contains("check") -> Icons.Rounded.CheckCircle
        name.contains("circle") -> Icons.Rounded.RadioButtonUnchecked
        name.contains("chevron.right") -> Icons.Rounded.ChevronRight
        name.contains("chevron.left") -> Icons.Rounded.ChevronLeft
        name.contains("chevron") -> Icons.Rounded.ExpandMore
        name.contains("arrow.turn") -> Icons.Rounded.SubdirectoryArrowRight
        name.contains("arrow.up.right") || name.contains("arrow.up") -> Icons.Rounded.OpenInNew
        name.contains("arrow.left") || name.contains("arrow.back") -> Icons.Rounded.ArrowBack
        name.contains("arrow") -> Icons.Rounded.ChevronRight
        name.contains("plus") -> Icons.Rounded.Add
        name.contains("magnifyingglass") -> Icons.Rounded.Search
        name.contains("xmark") || name.contains("close") -> Icons.Rounded.Close
        name.contains("photo.on.rectangle") -> Icons.Rounded.PhotoLibrary
        name.contains("photo") || name.contains("image") -> Icons.Rounded.Image
        name.contains("envelope") || name.contains("mail") -> Icons.Rounded.Email
        name.contains("paperplane") || name.contains("send") -> Icons.Rounded.Send
        name.contains("bubble") -> Icons.Rounded.ChatBubbleOutline
        name.contains("person.3") || name.contains("group") -> Icons.Rounded.Groups
        name.contains("phone") -> Icons.Rounded.Phone
        name.contains("doc.on.doc") || name.contains("copy") -> Icons.Rounded.ContentCopy
        name.contains("gearshape") || name.contains("settings") -> Icons.Rounded.Settings
        name.contains("qrcode") -> Icons.Rounded.QrCodeScanner
        name.contains("books") || name.contains("book") -> Icons.Rounded.MenuBook
        name.contains("safari") || name.contains("globe") -> Icons.Rounded.Language
        name.contains("rectangle.on.rectangle") || name.contains("slideshow") -> Icons.Rounded.Slideshow
        name.contains("square.stack") || name.contains("square.and") -> Icons.Rounded.Layers
        name.contains("chart") -> Icons.Rounded.BarChart
        name.contains("clock") || name.contains("schedule") || name.contains("time") -> Icons.Rounded.Schedule
        name.contains("play.rectangle") || name.contains("play") -> Icons.Rounded.PlayCircleOutline
        name.contains("shippingbox") || name.contains("box") -> Icons.Rounded.Inventory2
        name.contains("terminal") || name.contains("wrench") || name.contains("build") -> Icons.Rounded.Build
        name.contains("building") -> Icons.Rounded.Business
        name.contains("list") || name.contains("square.and.pencil") -> Icons.Rounded.List
        name.contains("text.quote") || name.contains("note") -> Icons.Rounded.StickyNote2
        name.contains("paperclip") || name.contains("attach") -> Icons.Rounded.AttachFile
        name.contains("checkmark.seal") || name.contains("seal") -> Icons.Rounded.NewReleases
        name.contains("shippingbox") -> Icons.Rounded.Inventory2
        name.contains("arrow.turn") -> Icons.Rounded.SubdirectoryArrowRight
        name.contains("sun") -> Icons.Rounded.LightMode
        name.contains("moon") -> Icons.Rounded.DarkMode
        name.contains("circle.lefthalf") || name.contains("contrast") -> Icons.Rounded.Contrast
        name.contains("folder") -> Icons.Rounded.Folder
        name.contains("trash") || name.contains("delete") -> Icons.Rounded.Delete
        name.contains("arrow.up.right") -> Icons.Rounded.OpenInNew
        name.contains("arrow.up") || name.contains("up") -> Icons.Rounded.ArrowUpward
        name.contains("arrow.left") || name.contains("back") -> Icons.Rounded.ArrowBack
        name.contains("music") -> Icons.Rounded.MusicNote
        name.contains("heart") -> Icons.Rounded.FavoriteBorder
        name.contains("bolt") -> Icons.Rounded.Bolt
        name.contains("person.2.fill") -> Icons.Rounded.People
        name.contains("building.2") -> Icons.Rounded.Apartment
        name.contains("wrench.and.screwdriver") -> Icons.Rounded.Build
        name.contains("person.crop.rectangle") -> Icons.Rounded.RecentActors
        name.contains("sparkles") -> Icons.Rounded.AutoAwesome
        else -> Icons.Rounded.Circle
    }
    Icon(icon, contentDescription = null, tint = tint, modifier = modifier.size(size))
}

// MARK: - Top bar

@Composable
fun OLTopBar(
    title: String,
    onBack: (() -> Unit)? = null,
    leftText: String? = null,
    onLeftClick: (() -> Unit)? = null,
    trailing: @Composable RowScope.() -> Unit = {},
) {
    Column(
        Modifier
            .fillMaxWidth()
            .background(MTheme.bg)
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .height(44.dp)
                .padding(horizontal = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(Modifier.width(76.dp), contentAlignment = Alignment.CenterStart) {
                when {
                    leftText != null -> Text(
                        leftText,
                        color = MTheme.accent,
                        fontSize = 16.sp,
                        modifier = Modifier
                            .clip(RoundedCornerShape(6.dp))
                            .clickable(enabled = onLeftClick != null) { onLeftClick?.invoke() }
                            .padding(horizontal = 8.dp, vertical = 6.dp)
                    )
                    onBack != null -> IconButton(onClick = onBack, modifier = Modifier.size(36.dp)) {
                        Icon(Icons.Rounded.ChevronLeft, contentDescription = "返回", tint = MTheme.accent, modifier = Modifier.size(26.dp))
                    }
                }
            }
            Text(
                title,
                color = MTheme.text,
                fontSize = 17.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
                textAlign = androidx.compose.ui.text.style.TextAlign.Center
            )
            Row(
                Modifier.width(76.dp),
                horizontalArrangement = Arrangement.End,
                verticalAlignment = Alignment.CenterVertically,
                content = trailing
            )
        }
        Box(Modifier.fillMaxWidth().height(1.dp).background(MTheme.border.copy(alpha = 0.35f)))
    }
}

@Composable
fun TopTextButton(text: String, enabled: Boolean = true, onClick: () -> Unit) {
    Text(
        text,
        color = if (enabled) MTheme.accent else MTheme.muted,
        fontSize = 16.sp,
        fontWeight = FontWeight.Medium,
        modifier = Modifier
            .clip(RoundedCornerShape(6.dp))
            .clickable(enabled = enabled) { onClick() }
            .padding(horizontal = 8.dp, vertical = 6.dp)
    )
}

// MARK: - Basic cards / chips / avatar / stat

@Composable
fun MChip(text: String, tint: Color = MTheme.secondary) {
    Text(
        text,
        color = tint,
        fontSize = 9.sp,
        fontFamily = FontFamily.Monospace,
        maxLines = 1,
        modifier = Modifier
            .clip(RoundedCornerShape(4.dp))
            .background(tint.copy(alpha = 0.13f))
            .padding(horizontal = 6.dp, vertical = 3.dp)
    )
}

@Composable
fun MAvatar(assistant: Assistant, size: Dp = 30.dp) {
    val tint = mAccentForRole(assistant.roleKey)
    Box(
        Modifier
            .size(size)
            .clip(RoundedCornerShape(size * 0.28f))
            .background(tint.copy(alpha = 0.16f))
            .border(1.dp, tint.copy(alpha = 0.28f), RoundedCornerShape(size * 0.28f)),
        contentAlignment = Alignment.Center
    ) {
        SymbolIcon(assistant.symbol, tint, size * 0.46f)
    }
}

@Composable
fun MStat(value: String, label: String, symbol: String, tint: Color, modifier: Modifier = Modifier) {
    Column(
        modifier.mCard(padding = 12.dp),
    ) {
        SymbolIcon(symbol, tint, 12.dp)
        Spacer(Modifier.height(6.dp))
        Text(value, color = MTheme.text, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
        Text(label, color = MTheme.secondary, fontSize = 10.sp)
    }
}

@Composable
fun MCapsuleLabel(text: String, tint: Color = MTheme.secondary) {
    Text(
        text,
        color = tint,
        fontSize = 9.sp,
        fontFamily = FontFamily.Monospace,
        modifier = Modifier
            .clip(CircleShape)
            .background(tint.copy(alpha = 0.14f))
            .padding(horizontal = 7.dp, vertical = 3.dp)
    )
}

// MARK: - Form pieces

@Composable
fun FormSection(title: String? = null, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxWidth()) {
        if (title != null) {
            Text(
                title,
                color = MTheme.secondary,
                fontSize = 11.sp,
                modifier = Modifier.padding(start = 14.dp, bottom = 7.dp, top = 4.dp)
            )
        }
        Column(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(MTheme.panel)
                .border(1.dp, MTheme.border, RoundedCornerShape(12.dp)),
            content = content
        )
    }
}

@Composable
fun FormDivider() {
    Box(Modifier.fillMaxWidth().padding(horizontal = 14.dp).height(1.dp).background(MTheme.border.copy(alpha = 0.6f)))
}

@Composable
fun FormTextField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    singleLine: Boolean = true,
    minLines: Int = 1,
    keyboardType: KeyboardType = KeyboardType.Text,
    secure: Boolean = false,
) {
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        singleLine = singleLine,
        minLines = minLines,
        keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
        visualTransformation = if (secure) PasswordVisualTransformation() else VisualTransformation.None,
        textStyle = TextStyle(color = MTheme.text, fontSize = 13.sp),
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = 14.dp, vertical = 11.dp),
        decorationBox = { inner ->
            Box {
                if (value.isEmpty()) Text(placeholder, color = MTheme.muted, fontSize = 13.sp)
                inner()
            }
        }
    )
}

@Composable
fun FormInfoRow(label: String, value: String, valueColor: Color = MTheme.text) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(label, color = MTheme.muted, fontSize = 12.sp, modifier = Modifier.weight(1f))
        Text(
            value,
            color = valueColor,
            fontSize = 12.sp,
            maxLines = 3,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1.6f),
            textAlign = androidx.compose.ui.text.style.TextAlign.End
        )
    }
}

@Composable
fun FormActionRow(title: String, symbol: String? = null, tint: Color = MTheme.accent, onClick: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (symbol != null) {
            SymbolIcon(symbol, tint, 16.dp)
            Spacer(Modifier.width(9.dp))
        }
        Text(title, color = tint, fontSize = 13.sp, modifier = Modifier.weight(1f))
    }
}

@Composable
fun FormPicker(
    label: String?,
    selected: String,
    options: List<String>,
    modifier: Modifier = Modifier,
    onSelect: (String) -> Unit,
) {
    var expanded by remember { mutableStateOf(false) }
    Box(modifier.fillMaxWidth()) {
        Row(
            Modifier
                .fillMaxWidth()
                .clickable { expanded = true }
                .padding(horizontal = 14.dp, vertical = 11.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            if (label != null) {
                Text(label, color = MTheme.text, fontSize = 13.sp, modifier = Modifier.weight(1f))
                Text(selected, color = MTheme.accent, fontSize = 13.sp)
            } else {
                Text(selected, color = MTheme.text, fontSize = 13.sp, modifier = Modifier.weight(1f))
            }
            Spacer(Modifier.width(4.dp))
            Icon(Icons.Rounded.ExpandMore, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(18.dp))
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            options.forEach { option ->
                DropdownMenuItem(
                    text = { Text(option, color = MTheme.text, fontSize = 13.sp) },
                    onClick = {
                        expanded = false
                        onSelect(option)
                    }
                )
            }
        }
    }
}

// MARK: - Buttons

@Composable
fun PrimaryActionButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    tint: Color = MTheme.accent,
    contentColor: Color = MTheme.onAccent,
    symbol: String? = null,
) {
    Row(
        modifier
            .clip(RoundedCornerShape(10.dp))
            .background(if (enabled) tint else tint.copy(alpha = 0.45f))
            .clickable(enabled = enabled) { onClick() }
            .padding(horizontal = 14.dp, vertical = 10.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (symbol != null) {
            SymbolIcon(symbol, contentColor, 14.dp)
            Spacer(Modifier.width(6.dp))
        }
        Text(text, color = contentColor, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
fun BorderedActionButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    tint: Color = MTheme.accent,
    symbol: String? = null,
) {
    Row(
        modifier
            .clip(RoundedCornerShape(9.dp))
            .border(1.dp, if (enabled) tint.copy(alpha = 0.45f) else MTheme.border, RoundedCornerShape(9.dp))
            .clickable(enabled = enabled) { onClick() }
            .padding(horizontal = 12.dp, vertical = 9.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (symbol != null) {
            SymbolIcon(symbol, if (enabled) tint else MTheme.muted, 13.dp)
            Spacer(Modifier.width(5.dp))
        }
        Text(text, color = if (enabled) tint else MTheme.muted, fontSize = 12.sp, fontWeight = FontWeight.Medium)
    }
}

// MARK: - Sheet dialog

@Composable
fun FullScreenSheet(
    title: String,
    onDismiss: () -> Unit,
    leftText: String = "取消",
    onLeft: (() -> Unit)? = null,
    trailing: @Composable RowScope.() -> Unit = {},
    content: @Composable () -> Unit,
) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Surface(Modifier.fillMaxSize(), color = MTheme.bg) {
            Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.systemBars)) {
                OLTopBar(
                    title = title,
                    leftText = leftText,
                    onLeftClick = onLeft ?: onDismiss,
                    trailing = trailing,
                )
                Box(Modifier.fillMaxSize()) { content() }
            }
        }
    }
}

// MARK: - Remote image + viewer

object RemoteImageStore {
    private val cache = mutableMapOf<String, Bitmap>()

    fun cached(path: String): Bitmap? = cache[path]

    suspend fun load(path: String, baseURL: String, token: String): Bitmap? {
        cache[path]?.let { return it }
        return withContext(Dispatchers.IO) {
            runCatching {
                val bytes = HubApi.downloadMedia(baseURL, token, path)
                val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                if (bitmap != null) cache[path] = bitmap
                bitmap
            }.getOrNull()
        }
    }
}

@Composable
fun RemoteImage(
    path: String,
    state: AndroidState,
    modifier: Modifier = Modifier,
    width: Dp = 220.dp,
    height: Dp = 180.dp,
    onTap: ((Bitmap) -> Unit)? = null,
) {
    var bitmap by remember(path) { mutableStateOf(RemoteImageStore.cached(path)) }
    var failed by remember(path) { mutableStateOf(false) }
    LaunchedEffect(path) {
        if (bitmap != null) return@LaunchedEffect
        val client = state.currentHubClient()
        if (client != null) {
            val loaded = RemoteImageStore.load(path, client.first, client.second)
            if (loaded != null) bitmap = loaded else failed = true
        } else failed = true
    }
    Box(
        modifier
            .width(width)
            .height(height)
            .clip(RoundedCornerShape(12.dp))
            .background(MTheme.panelAlt)
            .border(1.dp, MTheme.border, RoundedCornerShape(12.dp)),
        contentAlignment = Alignment.Center
    ) {
        val bmp = bitmap
        when {
            bmp != null -> Image(
                bitmap = bmp.asImageBitmapCompat(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize().clickable { onTap?.invoke(bmp) }
            )
            failed -> Column(horizontalAlignment = Alignment.CenterHorizontally) {
                SymbolIcon("photo", MTheme.muted, 18.dp)
                Text("图片加载失败", color = MTheme.muted, fontSize = 10.sp)
            }
            else -> CircularProgressIndicator(color = MTheme.accent, strokeWidth = 2.dp, modifier = Modifier.size(22.dp))
        }
    }
}

fun Bitmap.asImageBitmapCompat() = this.asImageBitmap()

@Composable
fun ImageViewerDialog(bitmap: Bitmap, onDismiss: () -> Unit) {
    var scale by remember { mutableStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    BackHandler { onDismiss() }
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Box(
            Modifier
                .fillMaxSize()
                .background(Color.Black)
                .clickable { onDismiss() }
        ) {
            Image(
                bitmap = bitmap.asImageBitmapCompat(),
                contentDescription = null,
                contentScale = ContentScale.Fit,
                modifier = Modifier
                    .fillMaxSize()
                    .pointerInput(Unit) {
                        detectTransformGestures { _, pan, zoom, _ ->
                            scale = (scale * zoom).coerceIn(1f, 4f)
                            if (scale > 1f) offset += pan else offset = Offset.Zero
                        }
                    }
                    .graphicsLayer(
                        scaleX = scale,
                        scaleY = scale,
                        translationX = offset.x,
                        translationY = offset.y
                    )
                    .clickable(enabled = false) {}
            )
            Row(
                Modifier
                    .fillMaxWidth()
                    .statusBarsPadding()
                    .padding(16.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("点击空白处返回", color = Color.White.copy(alpha = 0.5f), fontSize = 11.sp)
                Spacer(Modifier.weight(1f))
                Box(
                    Modifier
                        .size(32.dp)
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.15f))
                        .clickable { onDismiss() },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Rounded.Close, contentDescription = "关闭", tint = Color.White, modifier = Modifier.size(18.dp))
                }
            }
        }
    }
}

// MARK: - Shared helpers

fun copyToClipboard(context: Context, text: String) {
    val manager = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
    manager.setPrimaryClip(ClipData.newPlainText("OpenLawyer", text))
}

fun shareText(context: Context, text: String) {
    val intent = Intent(Intent.ACTION_SEND).apply {
        type = "text/plain"
        putExtra(Intent.EXTRA_TEXT, text)
    }
    context.startActivity(Intent.createChooser(intent, "分享"))
}

fun shareBytes(context: Context, bytes: ByteArray, filename: String, mime: String) {
    val dir = File(context.cacheDir, "shared").apply { mkdirs() }
    val file = File(dir, filename)
    file.writeBytes(bytes)
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
    val intent = Intent(Intent.ACTION_SEND).apply {
        type = mime
        putExtra(Intent.EXTRA_STREAM, uri)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    context.startActivity(Intent.createChooser(intent, "分享或存储"))
}

fun compressImageToBase64(context: Context, uri: Uri): String? {
    return runCatching {
        val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: return null
        val original = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return null
        val maxSide = 1280f
        val scale = minOf(1f, maxSide / maxOf(original.width, original.height).toFloat())
        val width = (original.width * scale).toInt().coerceAtLeast(1)
        val height = (original.height * scale).toInt().coerceAtLeast(1)
        val scaled = Bitmap.createScaledBitmap(original, width, height, true)
        val out = java.io.ByteArrayOutputStream()
        scaled.compress(Bitmap.CompressFormat.JPEG, 70, out)
        android.util.Base64.encodeToString(out.toByteArray(), android.util.Base64.NO_WRAP)
    }.getOrNull()
}

data class PdfPreviewData(val filename: String, val bytes: ByteArray)

@Composable
fun PdfDocumentDialog(preview: PdfPreviewData, onDismiss: () -> Unit) {
    val context = LocalContext.current
    var pages by remember(preview) { mutableStateOf<List<androidx.compose.ui.graphics.ImageBitmap>?>(null) }
    var errorText by remember(preview) { mutableStateOf<String?>(null) }
    LaunchedEffect(preview) {
        val result = withContext(Dispatchers.IO) {
            runCatching {
                val file = File(context.cacheDir, "pdf_preview_${System.currentTimeMillis()}.pdf")
                file.writeBytes(preview.bytes)
                val descriptor = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
                val renderer = PdfRenderer(descriptor)
                try {
                    val out = mutableListOf<androidx.compose.ui.graphics.ImageBitmap>()
                    val count = renderer.pageCount.coerceAtMost(60)
                    val targetWidth = 1100
                    for (i in 0 until count) {
                        val page = renderer.openPage(i)
                        try {
                            val width = targetWidth
                            val height = (page.height.toFloat() / page.width.toFloat() * width).toInt().coerceAtLeast(1)
                            val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                            bitmap.eraseColor(android.graphics.Color.WHITE)
                            page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                            out.add(bitmap.asImageBitmap())
                        } finally {
                            page.close()
                        }
                    }
                    out
                } finally {
                    renderer.close()
                    descriptor.close()
                }
            }
        }
        result.onSuccess { pages = it }
        result.onFailure { errorText = it.message ?: "PDF 解析失败" }
    }
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Surface(Modifier.fillMaxSize(), color = MTheme.bg) {
            Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
                OLTopBar(
                    title = preview.filename,
                    leftText = "关闭",
                    onLeftClick = onDismiss,
                    trailing = {
                        IconButton(
                            onClick = { shareBytes(context, preview.bytes, preview.filename, "application/pdf") },
                            modifier = Modifier.size(36.dp)
                        ) {
                            Icon(Icons.Rounded.Share, contentDescription = "分享", tint = MTheme.accent, modifier = Modifier.size(18.dp))
                        }
                    }
                )
                val loaded = pages
                if (loaded == null) {
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            CircularProgressIndicator(color = MTheme.accent, strokeWidth = 2.dp, modifier = Modifier.size(24.dp))
                            Text("正在打开 PDF 文档…", color = MTheme.secondary, fontSize = 12.sp)
                        }
                    }
                } else if (loaded.isEmpty()) {
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Text(errorText ?: "无法打开这份 PDF 文档", color = MTheme.amber, fontSize = 12.sp)
                    }
                } else {
                    LazyColumn(
                        Modifier.fillMaxSize().background(Color(0xFFE9ECF2)),
                        contentPadding = PaddingValues(12.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        items(loaded.size) { index ->
                            Image(
                                bitmap = loaded[index],
                                contentDescription = "第 ${index + 1} 页",
                                contentScale = ContentScale.FillWidth,
                                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp))
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun ConfirmDialog(
    title: String,
    message: String,
    confirmText: String,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
    dismissText: String = "取消",
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = MTheme.panel,
        title = { Text(title, color = MTheme.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold) },
        text = { Text(message, color = MTheme.secondary, fontSize = 13.sp, lineHeight = 19.sp) },
        confirmButton = { TextButton(onClick = onConfirm) { Text(confirmText, color = MTheme.accent) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(dismissText, color = MTheme.secondary) } },
    )
}
