package com.openlawyer.android

import android.content.Intent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import android.net.Uri
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch

// MARK: - Me

@Composable
fun MeScreen(state: AndroidState) {
    val assistantNames = remember { mutableStateMapOf<String, String>().apply { state.assistants.forEach { put(it.id, it.name) } } }
    val context = LocalContext.current
    val avatarPicker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) {
            val bytes = runCatching { context.contentResolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull()
            if (bytes != null) state.updateAvatar(bytes) else state.showToast("读取图片失败")
        }
    }
    val displayName = state.settings.lawyerName.trim().ifEmpty { "律师" }
    val displayFirm = state.settings.firmName.trim().ifEmpty { "未填写律所" }
    val practiceAreas = (state.settings.practiceAreas ?: emptyList()).sorted()

    LaunchedEffect(Unit) { state.loadAvatarFromHub() }

    LaunchedEffect(state.assistants.size) {
        state.assistants.forEach { if (!assistantNames.containsKey(it.id)) assistantNames[it.id] = it.name }
    }

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "我的", trailing = {
            TopTextButton("保存") {
                state.assistants.forEach { assistant ->
                    val name = (assistantNames[assistant.id] ?: assistant.name).trim()
                    if (name.isNotEmpty() && name != assistant.name) state.renameAssistant(assistant, name)
                }
            }
        })
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(
                Modifier.fillMaxWidth().mCard(padding = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Box(
                    Modifier.size(58.dp).clickable { avatarPicker.launch("image/*") },
                    contentAlignment = Alignment.Center
                ) {
                    Box(
                        Modifier.size(54.dp).clip(CircleShape).background(MTheme.accentSoft)
                            .border(1.dp, MTheme.border, CircleShape),
                        contentAlignment = Alignment.Center
                    ) {
                        val bmp = state.avatarBitmap
                        if (bmp != null) {
                            Image(
                                bitmap = bmp.asImageBitmapCompat(),
                                contentDescription = "律师头像",
                                contentScale = ContentScale.Crop,
                                modifier = Modifier.fillMaxSize()
                            )
                        } else {
                            Text(displayName.take(1), color = MTheme.accent, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
                Row(
                    Modifier.weight(1f).clip(RoundedCornerShape(8.dp))
                        .clickable { state.push(Route.ProfileEdit) }.padding(vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(displayName, color = MTheme.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                        Text(displayFirm, color = MTheme.secondary, fontSize = 11.sp)
                        Text(
                            if (practiceAreas.isEmpty()) "未选择执业方向" else practiceAreas.joinToString(" · "),
                            color = MTheme.purple, fontSize = 9.sp, maxLines = 1, overflow = TextOverflow.Ellipsis
                        )
                    }
                    Icon(Icons.Rounded.ChevronRight, contentDescription = "个人资料", tint = MTheme.muted, modifier = Modifier.size(16.dp))
                }
            }

            FormSection("我的助理") {
                state.assistants.forEachIndexed { idx, assistant ->
                    Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        MAvatar(assistant, 30.dp)
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            BasicTextField(
                                value = assistantNames[assistant.id] ?: assistant.name,
                                onValueChange = { assistantNames[assistant.id] = it },
                                singleLine = true,
                                textStyle = TextStyle(color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.Medium),
                                modifier = Modifier.fillMaxWidth()
                            )
                            Text(roleTitle(assistant.roleKey), color = MTheme.muted, fontSize = 9.sp)
                        }
                    }
                    if (idx < state.assistants.lastIndex) FormDivider()
                }
            }

            FormSection("律师工作") {
                FormActionRow("海报 / PPT / 对外 H5", "square.stack.3d.up", MTheme.text) { state.push(Route.Deliverables) }
                FormDivider()
                FormActionRow("法律知识库", "books.vertical", MTheme.text) { state.push(Route.Knowledge()) }
                FormDivider()
                FormActionRow("合同配方与远程起草", "doc.text", MTheme.text) { state.push(Route.Contracts) }
                FormDivider()
                FormActionRow("日程与安排", "calendar", MTheme.text) { state.push(Route.Calendar) }
                FormDivider()
                FormActionRow("客户与交付", "person.2", MTheme.text) { state.selectTab(MobileTab.CLIENTS) }
                FormDivider()
                FormActionRow("新媒体数据", "chart.bar", MTheme.text) { state.push(Route.Metrics) }
            }

            FormSection("系统") {
                FormActionRow("设置", "gearshape", MTheme.text) { state.push(Route.Settings) }
                FormDivider()
                Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 11.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Mac Hub", color = MTheme.text, fontSize = 13.sp, modifier = Modifier.weight(1f))
                    Text(if (state.hubConnected) "已连接" else "未连接", color = if (state.hubConnected) MTheme.green else MTheme.amber, fontSize = 12.sp)
                }
                FormDivider()
                Text("OpenLawyer v0.1.0 · Apache-2.0", color = MTheme.muted, fontSize = 10.sp, modifier = Modifier.padding(14.dp))
            }
            Spacer(Modifier.height(20.dp))
        }
    }
}

// MARK: - Settings

@Composable
fun SettingsScreen(state: AndroidState) {
    var showScanner by remember { mutableStateOf(false) }
    var showManual by remember { mutableStateOf(false) }
    val s = state.settings
    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "设置", onBack = { state.pop() }, trailing = {
            TopTextButton("保存") { state.saveSettings() }
        })
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            FormSection("个人资料") {
                FormTextField(s.lawyerName, { state.settings = state.settings.copy(lawyerName = it) }, "称呼")
                FormDivider()
                FormTextField(s.firmName, { state.settings = state.settings.copy(firmName = it) }, "律所 / 团队")
            }

            FormSection("外观") {
                AppAppearance.entries.forEachIndexed { idx, option ->
                    val selected = state.appearance == option
                    Row(
                        Modifier.fillMaxWidth().clickable { state.changeAppearance(option) }.padding(horizontal = 14.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(11.dp)
                    ) {
                        Box(
                            Modifier.size(30.dp).clip(RoundedCornerShape(7.dp)).background(if (selected) MTheme.accent.copy(alpha = 0.18f) else MTheme.panelAlt),
                            contentAlignment = Alignment.Center
                        ) { SymbolIcon(if (option == AppAppearance.LIGHT) "sun" else if (option == AppAppearance.DARK) "moon" else "circle.lefthalf", if (selected) MTheme.accent else MTheme.secondary, 14.dp) }
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(option.title, color = MTheme.text, fontSize = 13.sp, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium)
                            Text(option.detail, color = MTheme.muted, fontSize = 10.sp)
                        }
                        Icon(
                            if (selected) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked,
                            contentDescription = null,
                            tint = if (selected) MTheme.accent else MTheme.muted.copy(alpha = 0.55f),
                            modifier = Modifier.size(17.dp)
                        )
                    }
                    if (idx < AppAppearance.entries.lastIndex) FormDivider()
                }
                FormDivider()
                Text("外观仅保存在本机，更改立即生效。", color = MTheme.muted, fontSize = 10.sp, modifier = Modifier.padding(14.dp))
            }

            FormSection("案例检索") {
                FormActionRow("打开中国裁判文书网登录", "building.columns.fill", MTheme.text) {
                    state.openCaseSearchLogin()
                }
                FormDivider()
                FormActionRow("去对话里查", "bubble.left.and.bubble.right.fill", MTheme.text) {
                    state.openChat("group")
                }
                FormDivider()
                Text("案例检索通过 Mac 上你本人已登录的浏览器会话进行（浏览器可在 Mac 设置 → 案例检索中选择），不保存本地案例库。", color = MTheme.muted, fontSize = 10.sp, modifier = Modifier.padding(14.dp))
            }

            FormSection("连接 Mac") {
                if (state.hubConnected) {
                    Row(Modifier.fillMaxWidth().padding(14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Box(Modifier.size(6.dp).clip(CircleShape).background(MTheme.green))
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text("已连接 Mac", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                            Text(state.hubURL, color = MTheme.muted, fontSize = 8.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                    }
                    FormDivider()
                    FormActionRow("重新同步", null, MTheme.accent) {
                        state.scopeRefresh()
                    }
                    FormDivider()
                    FormActionRow("断开连接", null, MTheme.red) { state.disconnectHub() }
                } else {
                    Row(
                        Modifier.fillMaxWidth().clickable { showScanner = true }.padding(14.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        SymbolIcon("qrcode.viewfinder", MTheme.accent, 22.dp)
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text("连接 Mac", color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                            Text("扫描桌面端「绑定手机」二维码", color = MTheme.muted, fontSize = 10.sp)
                        }
                        if (state.hubStatus == "连接中…") CircularProgressIndicator(color = MTheme.accent, strokeWidth = 2.dp, modifier = Modifier.size(16.dp))
                        else Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(12.dp))
                    }
                    FormDivider()
                    if (state.hubStatus == "连接中…") {
                        Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                            CircularProgressIndicator(color = MTheme.accent, strokeWidth = 2.dp, modifier = Modifier.size(14.dp))
                            Text("正在连接…", color = MTheme.secondary, fontSize = 11.sp)
                        }
                    } else {
                        Text("扫码后会自动连接。连不上会直接显示原因。", color = MTheme.muted, fontSize = 10.sp, modifier = Modifier.padding(14.dp))
                    }
                    FormDivider()
                    Row(
                        Modifier.fillMaxWidth().clickable { showManual = !showManual }.padding(14.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text("手动输入地址与令牌", color = MTheme.text, fontSize = 13.sp, modifier = Modifier.weight(1f))
                        Icon(if (showManual) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(18.dp))
                    }
                    if (showManual) {
                        FormDivider()
                        FormTextField(state.hubURL, { state.hubURL = it }, "http://100.x.x.x:8787", keyboardType = KeyboardType.Uri)
                        FormDivider()
                        FormTextField(state.hubToken, { state.hubToken = it }, "配对令牌", secure = true)
                        FormDivider()
                        FormActionRow("连接", null, MTheme.accent) { state.connectHub() }
                    }
                }
                FormDivider()
                Text("手机与 Mac 需在同一 Tailscale 网络或同一局域网。", color = MTheme.muted, fontSize = 10.sp, modifier = Modifier.padding(14.dp))
            }

            FormSection("自动化") {
                Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("新媒体发布通道", color = MTheme.text, fontSize = 13.sp, modifier = Modifier.weight(1f))
                    Switch(checked = s.autoPublish, onCheckedChange = { state.settings = state.settings.copy(autoPublish = it) })
                }
                FormDivider()
                Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("每日资讯上限：${s.dailyIntelLimit} 条", color = MTheme.text, fontSize = 13.sp, modifier = Modifier.weight(1f))
                    listOf(-1 to "−", 1 to "+").forEach { (delta, label) ->
                        Box(
                            Modifier.padding(start = 6.dp).size(28.dp).clip(RoundedCornerShape(7.dp)).background(MTheme.panelAlt).clickable {
                                state.settings = state.settings.copy(dailyIntelLimit = (s.dailyIntelLimit + delta).coerceIn(1, 20))
                            },
                            contentAlignment = Alignment.Center
                        ) { Text(label, color = MTheme.accent, fontSize = 15.sp, fontWeight = FontWeight.Medium) }
                    }
                }
                FormDivider()
                Text("发送、发布、交付始终需要你确认。", color = MTheme.muted, fontSize = 10.sp, modifier = Modifier.padding(14.dp))
            }

            FormSection("数据") {
                Text("本地优先 · 数据保存在本机", color = MTheme.secondary, fontSize = 11.sp, modifier = Modifier.padding(14.dp))
            }
            FormSection("关于") {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("OpenLawyer v0.1.0 · Apache-2.0", color = MTheme.text, fontSize = 11.sp)
                    Text("总控、内容、客户、文书、日程、资讯六位助理。", color = MTheme.muted, fontSize = 10.sp)
                }
            }
            Spacer(Modifier.height(20.dp))
        }
    }
    if (showScanner) {
        QRScannerSheet(onDismiss = { showScanner = false }) { code ->
            showScanner = false
            state.pair(code)
        }
    }
}

private fun AndroidState.scopeRefresh() {
    refreshOrReload()
}

// MARK: - Deliverables

@Composable
fun DeliverablesScreen(state: AndroidState) {
    LaunchedEffect(Unit) { state.loadDeliverables() }
    val items = state.deliverables
    val posterCount = items.count { it.type == "poster" }
    val pptCount = items.count { it.type == "ppt" }
    val h5Count = items.count { it.type == "h5" }
    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "交付物", onBack = { state.pop() }, trailing = {
            TopTextButton("刷新") { state.loadDeliverables(force = true) }
        })
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Column(Modifier.fillMaxWidth().mCard(), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Text("让小媒直接做", color = MTheme.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                Text("不用填表。直接告诉小媒要什么，它会用你的资料生成，并把结果发回对话。", color = MTheme.secondary, fontSize = 10.5.sp, lineHeight = 16.sp)
            }
            val enabled = state.hubConnected
            DeliverableAction("photo.on.rectangle", MTheme.purple, "做一张专属海报", "用当前内容标题或律师资料生成竖版海报", enabled, 0.35f) {
                askDeliverable(state, "帮我做一张律师个人专属海报，用我的姓名、律所和执业方向，风格专业克制。")
            }
            DeliverableAction("rectangle.on.rectangle", MTheme.accent, "做一份介绍 PPT", "用个人资料生成 16:9 律师介绍演示文稿", enabled, 0.35f) {
                askDeliverable(state, "帮我做一份律师个人介绍 PPT，用我的姓名、律所、执业方向和服务内容。")
            }
            DeliverableAction("safari", MTheme.green, "做一个对外展示 H5", "生成 Tailscale 公网 HTTPS 页面，并配一张带二维码的海报", enabled, 0.35f) {
                askDeliverable(state, "帮我做一个对外展示的律师个人 H5 页面，带服务方向、服务流程和联系方式。")
            }

            Row(
                Modifier.fillMaxWidth().mCard(padding = 14.dp).clickable { state.push(Route.DeliverablesList) },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(11.dp)
            ) {
                Box(
                    Modifier.size(38.dp).clip(CircleShape).background(MTheme.accent.copy(alpha = 0.13f)),
                    contentAlignment = Alignment.Center
                ) { SymbolIcon("square.stack.3d.up.fill", MTheme.accent, 17.dp) }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                        Text("已生成", color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                        Text(
                            "${items.size} 项", color = MTheme.accent, fontSize = 9.sp,
                            fontFamily = FontFamily.Monospace,
                            modifier = Modifier.clip(CircleShape).background(MTheme.accent.copy(alpha = 0.12f)).padding(horizontal = 6.dp, vertical = 2.dp)
                        )
                    }
                    Text(
                        if (items.isEmpty()) "按海报、PPT、H5 分类查看"
                        else "全部 ${items.size} · 海报 $posterCount · PPT $pptCount · H5 $h5Count",
                        color = MTheme.secondary, fontSize = 10.sp, maxLines = 1, overflow = TextOverflow.Ellipsis
                    )
                }
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(12.dp))
            }
            Text("生成结果会回到群聊或小媒对话，并在「已生成」里按海报、PPT、H5 分类汇总。", color = MTheme.muted, fontSize = 9.5.sp)
            Spacer(Modifier.height(20.dp))
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DeliverablesListScreen(state: AndroidState) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var filter by remember { mutableStateOf("all") }
    val filters = listOf("all" to "全部", "poster" to "海报", "ppt" to "PPT", "h5" to "H5")
    val sorted = state.deliverables.sortedByDescending { it.createdAt }
    val filtered = sorted.filter { filter == "all" || it.type == filter }

    LaunchedEffect(Unit) { state.loadDeliverables() }

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "已生成", onBack = { state.pop() }, trailing = {
            TopTextButton("刷新") { state.loadDeliverables(force = true) }
        })
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(
                Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                filters.forEach { (key, label) ->
                    val selected = filter == key
                    val count = if (key == "all") sorted.size else sorted.count { it.type == key }
                    val tint = when (key) {
                        "poster" -> MTheme.purple
                        "ppt" -> MTheme.accent
                        "h5" -> MTheme.green
                        else -> MTheme.accent
                    }
                    Row(
                        Modifier.clip(CircleShape)
                            .background(if (selected) tint.copy(alpha = 0.16f) else MTheme.panel)
                            .border(1.dp, if (selected) tint.copy(alpha = 0.45f) else MTheme.border, CircleShape)
                            .clickable { filter = key }
                            .padding(horizontal = 11.dp, vertical = 7.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(5.dp)
                    ) {
                        Text(label, color = if (selected) MTheme.text else MTheme.secondary, fontSize = 11.5.sp, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium)
                        Text("$count", color = tint.copy(alpha = 0.9f), fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                    }
                }
            }

            if (filtered.isEmpty()) {
                Column(
                    Modifier.fillMaxWidth().mCard(padding = 18.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    SymbolIcon("square.stack.3d.up", MTheme.muted, 24.dp)
                    Text(
                        if (filter == "all") "还没有交付物" else "还没有${filters.first { it.first == filter }.second}",
                        color = MTheme.secondary, fontSize = 12.sp, fontWeight = FontWeight.Medium
                    )
                    Text("在对话里让小媒生成海报、PPT 或 H5，完成后会自动出现在这里", color = MTheme.muted, fontSize = 10.5.sp)
                }
            } else {
                filtered.forEach { item ->
                    DeliverableListRow(state, item, context, scope) { state.deleteDeliverable(item) }
                }
            }
            Spacer(Modifier.height(20.dp))
        }
    }

}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun DeliverableListRow(
    state: AndroidState,
    item: DeliverableItem,
    context: android.content.Context,
    scope: kotlinx.coroutines.CoroutineScope,
    onDelete: () -> Unit,
) {
    val path = item.path
    val url = item.url
    var menuOpen by remember { mutableStateOf(false) }
    Box(Modifier.fillMaxWidth()) {
    Row(
        Modifier.fillMaxWidth().mCard(padding = 11.dp).combinedClickable(onClick = {}, onLongClick = { menuOpen = true }),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        val isImageDeliverable = (item.type == "poster" || item.type == "h5") && !path.isNullOrEmpty()
        if (isImageDeliverable) {
            RemoteImage(path = path!!, state = state, width = 54.dp, height = 68.dp)
        } else {
            Box(
                Modifier.size(38.dp).clip(CircleShape).background(MTheme.accent.copy(alpha = 0.10f)),
                contentAlignment = Alignment.Center
            ) {
                SymbolIcon(
                    when (item.type) {
                        "poster" -> "photo.on.rectangle"
                        "ppt" -> "rectangle.on.rectangle"
                        "h5" -> "safari"
                        else -> "doc.richtext"
                    },
                    MTheme.accent, 18.dp
                )
            }
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(item.title, color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.Medium, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(
                "${when (item.type) { "poster" -> "海报"; "ppt" -> "PPT"; "h5" -> "H5"; else -> "文件" }} · ${OLDateFormat.dateTime(item.createdAt)}",
                color = MTheme.muted, fontSize = 8.sp, fontFamily = FontFamily.Monospace
            )
            if (!url.isNullOrEmpty()) {
                Text(url, color = MTheme.accent, fontSize = 8.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            if (!url.isNullOrEmpty()) {
                Text("打开 H5", color = MTheme.accent, fontSize = 10.sp, modifier = Modifier.clickable {
                    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }.onFailure { state.showToast("无法打开链接") }
                }.padding(4.dp))
            }
            if (!path.isNullOrEmpty()) {
                BorderedActionButton(if (item.type == "h5") "海报" else "下载", {
                    scope.launch {
                        val client = state.currentHubClient() ?: return@launch
                        val bytes = runCatching { HubApi.downloadMedia(client.first, client.second, path) }.getOrNull()
                        if (bytes == null) state.showToast("下载失败")
                        else {
                            val ext = path.substringAfterLast('.', "bin")
                            val mime = when (ext.lowercase()) {
                                "png" -> "image/png"
                                "jpg", "jpeg" -> "image/jpeg"
                                "pdf" -> "application/pdf"
                                else -> "application/octet-stream"
                            }
                            shareBytes(context, bytes, "deliverable-${System.currentTimeMillis()}.$ext", mime)
                        }
                    }
                }, tint = MTheme.accent)
            }
        }
    }
    DropdownMenu(
        expanded = menuOpen,
        onDismissRequest = { menuOpen = false },
        containerColor = MTheme.panel
    ) {
        DropdownMenuItem(
            text = { Text("删除", color = MTheme.red, fontSize = 14.sp) },
            leadingIcon = {
                Icon(Icons.Rounded.Delete, contentDescription = null, tint = MTheme.red, modifier = Modifier.size(18.dp))
            },
            onClick = {
                menuOpen = false
                onDelete()
            }
        )
    }
    }
}

private fun askDeliverable(state: AndroidState, text: String) {
    state.send(text)
    state.selectTab(MobileTab.CHAT)
}

@Composable
private fun DeliverableAction(symbol: String, tint: Color, title: String, detail: String, enabled: Boolean, alpha: Float, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().mCard(padding = 13.dp).clickable(enabled = enabled, onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(11.dp)
    ) {
        Box(Modifier.size(38.dp).clip(CircleShape).background(tint.copy(alpha = if (enabled) 0.13f else 0.06f)), contentAlignment = Alignment.Center) {
            SymbolIcon(symbol, if (enabled) tint else tint.copy(alpha = 0.5f), 17.dp)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(title, color = if (enabled) MTheme.text else MTheme.muted, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            Text(detail, color = if (enabled) MTheme.secondary else MTheme.muted, fontSize = 10.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(12.dp))
    }
}
