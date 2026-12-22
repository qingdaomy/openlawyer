package com.openlawyer.android

import androidx.compose.foundation.Image
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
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
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import java.util.Calendar

// MARK: - Greeting & section title

private fun greetingText(state: AndroidState): String {
    val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
    val greeting = when (hour) {
        in 5..10 -> "上午好"
        in 11..12 -> "中午好"
        in 13..17 -> "下午好"
        in 18..22 -> "晚上好"
        else -> "夜深了"
    }
    val name = state.settings.lawyerName.trim().ifEmpty { "律师" }
    return "$greeting，$name"
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun SectionTitle(title: String, symbol: String, tint: Color, onLongPress: () -> Unit = {}) {
    Row(
        Modifier.fillMaxWidth().padding(top = 4.dp).clip(RoundedCornerShape(6.dp))
            .combinedClickable(onClick = {}, onLongClick = onLongPress).padding(vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(7.dp)
    ) {
        SymbolIcon(symbol, tint, 14.dp)
        Text(title, color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
    }
}

// MARK: - Dashboard

@Composable
fun DashboardScreen(state: AndroidState) {
    val todayEvents = state.events
        .filter { !it.isCancelled && OLDateFormat.isToday(it.start) }
        .sortedBy { it.start }
    val now = System.currentTimeMillis()
    val nextEvent = state.events.filter { !it.isCancelled && it.end >= now }.sortedBy { it.start }.firstOrNull()
    val weekEnd = OLDateFormat.startOfDay(now) + 7 * 86400_000L
    val maintenance = state.contacts
        .filter { (it.nextFollowupAt ?: Long.MAX_VALUE) <= weekEnd }
        .sortedBy { it.nextFollowupAt ?: Long.MAX_VALUE }
    val activeMatters = state.matters.filter { it.isActive }
    val pending = state.approvals.filter { it.isPending }
    val context = LocalContext.current
    var quickEntryIds by remember { mutableStateOf(MobileQuickEntryStore.load(context)) }
    var showQuickEntryEditor by remember { mutableStateOf(false) }
    var showAddContact by remember { mutableStateOf(false) }
    var showOrderEditor by remember { mutableStateOf(false) }
    var showScanMenu by remember { mutableStateOf(false) }
    var showDocumentScanner by remember { mutableStateOf(false) }
    var showQrScanner by remember { mutableStateOf(false) }
    var showRecordModeMenu by remember { mutableStateOf(false) }
    var recordingMode by remember {
        mutableStateOf(
            RecordingStore.state.mode?.takeIf {
                RecordingStore.state.recording || RecordingStore.state.finishing || RecordingStore.state.savedAudioPath != null
            }
        )
    }

    LaunchedEffect(Unit) {
        state.loadMetrics()
        state.loadDeliverables()
        state.loadContracts()
        state.loadAvatarFromHub()
    }

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp)
                .padding(top = 14.dp, bottom = 104.dp),
            verticalArrangement = Arrangement.spacedBy(22.dp)
        ) {
            GreetingHeader(state, onAdd = { showScanMenu = true })
            QuickEntriesRow(
                state = state,
                entries = quickEntryIds,
                onMore = { showQuickEntryEditor = true },
            )

            state.workbenchSections.forEach { section ->
                when (section) {
                    WorkbenchSection.SMART_SEARCH -> {
                        MobileSmartSearchSection(state = state, onLongPress = { showOrderEditor = true })
                    }
                    WorkbenchSection.OVERVIEW -> OverviewSection(
                        state = state,
                        todayEvents = todayEvents,
                        nextEvent = nextEvent,
                        maintenance = maintenance,
                        activeMatters = activeMatters,
                        pending = pending,
                        onLongPress = { showOrderEditor = true },
                    )
                    WorkbenchSection.CONTENT -> ContentSection(
                        state = state,
                        onAddContact = { showAddContact = true },
                        onLongPress = { showOrderEditor = true },
                    )
                    WorkbenchSection.KNOWLEDGE -> KnowledgeSection(
                        state = state,
                        onLongPress = { showOrderEditor = true },
                    )
                    WorkbenchSection.SCHEDULE -> {
                        if (todayEvents.isNotEmpty() || maintenance.isNotEmpty()) {
                            ScheduleSection(
                                state = state,
                                todayEvents = todayEvents,
                                maintenance = maintenance,
                                onLongPress = { showOrderEditor = true },
                            )
                        }
                    }
                }
            }
        }
    }

    if (showQuickEntryEditor) {
        MobileQuickEntryEditorDialog(
            selection = quickEntryIds,
            onDismiss = { showQuickEntryEditor = false },
            onChange = { updated ->
                quickEntryIds = updated
                MobileQuickEntryStore.save(context, updated)
                showQuickEntryEditor = false
            },
        )
    }
    if (showAddContact) {
        AddContactSheet(state) { showAddContact = false }
    }
    if (showOrderEditor) {
        WorkbenchOrderDialog(state) { showOrderEditor = false }
    }
    if (showScanMenu) {
        ScanActionMenu(
            onDismiss = { showScanMenu = false },
            onScan = {
                showScanMenu = false
                showDocumentScanner = true
            },
            onQr = {
                showScanMenu = false
                showQrScanner = true
            },
            onRecord = {
                showScanMenu = false
                showRecordModeMenu = true
            },
        )
    }
    if (showRecordModeMenu) {
        RecordModeChooserDialog(
            onDismiss = { showRecordModeMenu = false },
            onSelect = { mode ->
                showRecordModeMenu = false
                recordingMode = mode
            },
        )
    }
    recordingMode?.let { mode ->
        RecordingDialog(
            state = state,
            mode = mode,
            onClose = { recordingMode = null },
        )
    }
    if (showDocumentScanner) {
        DocumentScannerDialog(state) { showDocumentScanner = false }
    }
    if (showQrScanner) {
        QRScannerSheet(onDismiss = { showQrScanner = false }) { code ->
            showQrScanner = false
            state.pair(code)
        }
    }
}

@Composable
private fun OverviewSection(
    state: AndroidState,
    todayEvents: List<WorkEvent>,
    nextEvent: WorkEvent?,
    maintenance: List<Contact>,
    activeMatters: List<Matter>,
    pending: List<Approval>,
    onLongPress: () -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SectionTitle("今日概览", "square.grid.2x2.fill", MTheme.teal, onLongPress)
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            DashboardStatTile(
                symbol = "calendar", tint = MTheme.teal,
                value = "${todayEvents.size}", title = "今日日程",
                detail = nextEvent?.let { "下一项 ${OLDateFormat.time(it.start)}" } ?: "暂无安排",
                modifier = Modifier.weight(1f)
            ) { state.push(Route.Calendar) }
            DashboardStatTile(
                symbol = "person.crop.circle.badge.clock",
                tint = if (maintenance.any { it.isFollowupDue }) MTheme.amber else MTheme.green,
                value = "${maintenance.size}", title = "本周待维护",
                detail = if (maintenance.isEmpty()) "暂无到期" else "位客户",
                modifier = Modifier.weight(1f)
            ) { state.selectTab(MobileTab.CLIENTS) }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            DashboardStatTile(
                symbol = "briefcase", tint = MTheme.accent,
                value = "${activeMatters.size}", title = "在办事项",
                detail = activeMatters.firstOrNull()?.title ?: "暂无",
                modifier = Modifier.weight(1f)
            ) { state.selectTab(MobileTab.CLIENTS) }
            DashboardStatTile(
                symbol = "checkmark.shield", tint = MTheme.amber,
                value = "${pending.size}", title = "待审批",
                detail = pending.firstOrNull()?.title ?: "没有待处理",
                modifier = Modifier.weight(1f)
            ) { state.push(Route.Approvals) }
        }
    }
}

@Composable
private fun ContentSection(state: AndroidState, onAddContact: () -> Unit, onLongPress: () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        SectionTitle("内容获客", "megaphone.fill", MTheme.amber, onLongPress)
        MediaDataCard(state)
        TopicsCard(state)
        LeadsCard(state) { onAddContact() }
    }
}

@Composable
private fun KnowledgeSection(state: AndroidState, onLongPress: () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        SectionTitle("知识与技能", "books.vertical.fill", MTheme.teal, onLongPress)
        KnowledgeSearchCard(state)
        CommonSkillsCard(state)
    }
}

@Composable
private fun ScheduleSection(
    state: AndroidState,
    todayEvents: List<WorkEvent>,
    maintenance: List<Contact>,
    onLongPress: () -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SectionTitle("今日安排", "calendar.badge.clock", MTheme.teal, onLongPress)
        if (todayEvents.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                todayEvents.forEach { event ->
                    Row(
                        Modifier.fillMaxWidth().mCard(padding = 13.dp),
                        horizontalArrangement = Arrangement.spacedBy(11.dp),
                        verticalAlignment = Alignment.Top
                    ) {
                        Box(
                            Modifier.size(22.dp).clickable {
                                state.updateEvent(event.copy(status = if (event.isDone) "scheduled" else "done"))
                            },
                            contentAlignment = Alignment.Center
                        ) {
                            SymbolIcon(
                                if (event.isDone) "checkmark.circle.fill" else "circle",
                                if (event.isDone) MTheme.green else MTheme.muted, 17.dp
                            )
                        }
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Text(
                                event.title,
                                color = if (event.isDone) MTheme.muted else MTheme.text,
                                fontSize = 12.5.sp, fontWeight = FontWeight.Medium
                            )
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    "${OLDateFormat.time(event.start)}–${OLDateFormat.time(event.end)}",
                                    color = MTheme.secondary, fontSize = 9.sp, fontFamily = FontFamily.Monospace
                                )
                                state.contacts.firstOrNull { it.id == event.contactId }?.let { contact ->
                                    Text(contact.name, color = MTheme.accent, fontSize = 10.sp)
                                }
                            }
                        }
                    }
                }
            }
        }
        if (maintenance.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                maintenance.take(6).forEach { contact ->
                    Row(
                        Modifier.fillMaxWidth().mCard(padding = 13.dp),
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(contact.name, color = MTheme.text, fontSize = 12.5.sp, fontWeight = FontWeight.Medium)
                            Text(
                                "每 ${contact.followupCycleDays} 天维护 · ${if (contact.isFollowupDue) "已到期" else contact.nextFollowupAt?.let { OLDateFormat.shortDate(it) } ?: "—"}",
                                color = if (contact.isFollowupDue) MTheme.amber else MTheme.muted,
                                fontSize = 9.sp, fontFamily = FontFamily.Monospace
                            )
                        }
                        Text(
                            "已联系", color = MTheme.accent, fontSize = 11.sp, fontWeight = FontWeight.Medium,
                            modifier = Modifier.clip(RoundedCornerShape(6.dp)).clickable {
                                state.recordContact(contact, note = "手机端快捷记录")
                            }.padding(6.dp)
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun WorkbenchOrderDialog(state: AndroidState, onDismiss: () -> Unit) {
    Dialog(onDismissRequest = onDismiss) {
        Column(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(MTheme.panel).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text("调整工作台顺序", color = MTheme.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                    Text("用右侧箭头移动整个区域，顺序仅保存在本机", color = MTheme.muted, fontSize = 10.sp)
                }
                Text(
                    "完成", color = MTheme.accent, fontSize = 13.sp, fontWeight = FontWeight.Medium,
                    modifier = Modifier.clip(RoundedCornerShape(6.dp)).clickable(onClick = onDismiss).padding(8.dp)
                )
            }
            state.workbenchSections.forEachIndexed { index, section ->
                val tint = when (section) {
                    WorkbenchSection.SMART_SEARCH -> MTheme.accent
                    WorkbenchSection.OVERVIEW -> MTheme.teal
                    WorkbenchSection.CONTENT -> MTheme.amber
                    WorkbenchSection.KNOWLEDGE -> MTheme.teal
                    WorkbenchSection.SCHEDULE -> MTheme.teal
                }
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                        .background(MTheme.panelAlt.copy(alpha = 0.72f))
                        .padding(horizontal = 10.dp, vertical = 7.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Box(
                        Modifier.size(28.dp).clip(RoundedCornerShape(8.dp)).background(tint.copy(alpha = 0.14f)),
                        contentAlignment = Alignment.Center
                    ) { SymbolIcon(section.symbol, tint, 14.dp) }
                    Text(section.label, color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
                    IconButton(
                        onClick = { state.moveWorkbenchSection(index, index - 1) },
                        enabled = index > 0,
                        modifier = Modifier.size(32.dp)
                    ) {
                        Icon(
                            Icons.Rounded.KeyboardArrowUp,
                            contentDescription = "上移",
                            tint = if (index > 0) MTheme.accent else MTheme.muted.copy(alpha = 0.35f),
                            modifier = Modifier.size(20.dp)
                        )
                    }
                    IconButton(
                        onClick = { state.moveWorkbenchSection(index, index + 1) },
                        enabled = index < state.workbenchSections.lastIndex,
                        modifier = Modifier.size(32.dp)
                    ) {
                        Icon(
                            Icons.Rounded.KeyboardArrowDown,
                            contentDescription = "下移",
                            tint = if (index < state.workbenchSections.lastIndex) MTheme.accent else MTheme.muted.copy(alpha = 0.35f),
                            modifier = Modifier.size(20.dp)
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun GreetingHeader(state: AndroidState, onAdd: () -> Unit) {
    val dateText = OLDateFormat.monthDayWeek(System.currentTimeMillis())
    val name = state.settings.lawyerName.trim().ifEmpty { "律师" }
    Row(
        modifier = Modifier.fillMaxWidth().padding(top = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Box(
            Modifier.size(48.dp).clip(CircleShape).background(MTheme.accentSoft)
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
                Text(name.take(1), color = MTheme.accent, fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(greetingText(state), color = MTheme.text, fontSize = 23.sp, fontWeight = FontWeight.SemiBold)
            Text(dateText, color = MTheme.secondary, fontSize = 11.5.sp)
        }
        Spacer(Modifier.weight(1f))
        Box(
            Modifier
                .size(38.dp)
                .clip(CircleShape)
                .background(MTheme.panel)
                .border(1.dp, MTheme.border, CircleShape)
                .clickable(onClick = onAdd),
            contentAlignment = Alignment.Center
        ) {
            Icon(Icons.Rounded.Add, contentDescription = "添加", tint = MTheme.accent, modifier = Modifier.size(20.dp))
        }
    }
}

@Composable
private fun QuickEntriesRow(
    state: AndroidState,
    entries: List<MobileQuickEntry>,
    onMore: () -> Unit,
) {
    Row(
        Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        entries.forEach { entry ->
            val tint = mobileQuickEntryTint(entry)
            Column(
                Modifier.width(70.dp).clip(RoundedCornerShape(10.dp)).clickable {
                    when (entry) {
                        MobileQuickEntry.ASK -> state.openChat("group")
                        MobileQuickEntry.CLIENTS -> state.selectTab(MobileTab.CLIENTS)
                        MobileQuickEntry.CALENDAR -> state.push(Route.Calendar)
                        MobileQuickEntry.PRACTICE -> state.push(Route.Practice)
                        MobileQuickEntry.KNOWLEDGE -> state.push(Route.Knowledge())
                        MobileQuickEntry.CONTENT -> {
                            val contentId = state.assistants.firstOrNull { it.roleKey == "content" }?.id ?: "content"
                            state.selectedAssistantID = contentId
                            state.openChat(contentId)
                        }
                        MobileQuickEntry.CONTRACTS -> state.push(Route.Contracts)
                        MobileQuickEntry.WORK_DIRECTORY -> state.push(Route.WorkDirectory)
                        MobileQuickEntry.DELIVERABLES -> state.push(Route.Deliverables)
                        MobileQuickEntry.METRICS -> state.push(Route.Metrics)
                    }
                }.padding(vertical = 8.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Box(
                    Modifier.size(34.dp).clip(CircleShape).background(tint.copy(alpha = 0.12f)),
                    contentAlignment = Alignment.Center
                ) { SymbolIcon(entry.symbol, tint, 16.dp) }
                Text(
                    entry.title,
                    color = MTheme.text,
                    fontSize = 10.5.sp,
                    fontWeight = FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center
                )
            }
        }
        Column(
            Modifier.width(70.dp).clip(RoundedCornerShape(10.dp)).clickable { onMore() }.padding(vertical = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Box(
                Modifier.size(34.dp).clip(CircleShape).background(MTheme.panelAlt).border(1.dp, MTheme.border, CircleShape),
                contentAlignment = Alignment.Center
            ) { SymbolIcon("ellipsis", MTheme.secondary, 17.dp) }
            Text("更多", color = MTheme.secondary, fontSize = 10.5.sp, fontWeight = FontWeight.Medium, maxLines = 1)
        }
    }
}

@Composable
private fun DashboardStatTile(
    symbol: String,
    tint: Color,
    value: String,
    title: String,
    detail: String,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    Column(
        modifier.height(98.dp).mCard(padding = 12.dp).clickable(onClick = onClick),
        verticalArrangement = Arrangement.spacedBy(7.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(
                Modifier.size(30.dp).clip(CircleShape).background(tint.copy(alpha = 0.13f)),
                contentAlignment = Alignment.Center
            ) { SymbolIcon(symbol, tint, 15.dp) }
            Spacer(Modifier.weight(1f))
            Text(value, color = MTheme.text, fontSize = 21.sp, fontWeight = FontWeight.SemiBold)
        }
        Text(title, color = MTheme.secondary, fontSize = 11.sp, fontWeight = FontWeight.Medium, maxLines = 1)
        Text(detail, color = MTheme.muted, fontSize = 9.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

// MARK: - Media data card

private data class AndroidMetricPlatform(val id: String, val name: String, val tint: Color)

@Composable
private fun MediaDataCard(state: AndroidState) {
    val platforms = listOf(
        AndroidMetricPlatform("douyin", "抖音", MTheme.green),
        AndroidMetricPlatform("wechat", "视频号", MTheme.green),
        AndroidMetricPlatform("xiaohongshu", "小红书", MTheme.red),
        AndroidMetricPlatform("kuaishou", "快手", MTheme.amber),
    )
    var selected by remember { mutableStateOf("douyin") }
    val current = platforms.firstOrNull { it.id == selected } ?: platforms[0]
    val payload = state.socialMetrics
    val snapshot = payload?.byPlatform?.get(selected) ?: if (selected == "douyin") payload?.latest else null
    val bound = payload?.platforms?.any { it.platform == selected } ?: false
    val session = payload?.sessions?.firstOrNull { it.platform == selected }
    val statusText = when {
        session != null && session.loggedIn -> "已登录"
        session?.reason == "browser_unavailable" -> "浏览器未启动"
        session?.reason == "creator_ui_not_ready" -> "页面未就绪"
        session != null -> "登录失效"
        bound -> "已绑定"
        else -> "待绑定"
    }
    val statusTint = when {
        session != null -> if (session.loggedIn) MTheme.green else MTheme.amber
        bound -> current.tint
        else -> MTheme.muted
    }
    val plays = snapshot?.items?.sumOf { it.stats.playCount }
    val comments = snapshot?.items?.sumOf { it.stats.commentCount }
    val likes = snapshot?.items?.sumOf { it.stats.diggCount }
    val collects = snapshot?.items?.sumOf { it.stats.collectCount }
    val shares = snapshot?.items?.sumOf { it.stats.shareCount }
    val metrics = listOf(
        Triple("播放", plays?.let { shortMetric(it) } ?: "--", MTheme.accent),
        Triple("评论", comments?.let { shortMetric(it) } ?: "--", MTheme.teal),
        Triple("点赞", likes?.let { shortMetric(it) } ?: "--", MTheme.red),
        Triple("收藏", collects?.let { shortMetric(it) } ?: "--", MTheme.purple),
        Triple("分享", shares?.let { shortMetric(it) } ?: "--", MTheme.green),
    )

    Column(
        Modifier.fillMaxWidth().mCard(padding = 16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(
                Modifier.size(34.dp).clip(RoundedCornerShape(10.dp)).background(MTheme.amber.copy(alpha = 0.14f)),
                contentAlignment = Alignment.Center
            ) { SymbolIcon("megaphone.fill", MTheme.amber, 16.dp) }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("新媒体运营 · 拓展客户", color = MTheme.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                Text("平台数据与账号状态", color = MTheme.muted, fontSize = 10.5.sp)
            }
            Box(
                Modifier.size(30.dp).clip(RoundedCornerShape(8.dp)).background(MTheme.panelAlt)
                    .clickable { state.loadMetrics() },
                contentAlignment = Alignment.Center
            ) { SymbolIcon("arrow.clockwise", MTheme.secondary, 14.dp) }
        }

        Row(
            Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            platforms.forEach { platform ->
                val isSelected = selected == platform.id
                Row(
                    Modifier.clip(CircleShape)
                        .background(if (isSelected) platform.tint.copy(alpha = 0.16f) else MTheme.panelAlt)
                        .border(1.dp, if (isSelected) platform.tint.copy(alpha = 0.45f) else MTheme.border, CircleShape)
                        .clickable { selected = platform.id }
                        .padding(horizontal = 10.dp, vertical = 7.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    PlatformLogo(platform.id, 17)
                    Text(platform.name, color = if (isSelected) MTheme.text else MTheme.secondary, fontSize = 11.sp, fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium)
                }
            }
        }

        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(7.dp)) {
            metrics.forEach { (label, value, tint) ->
                Column(
                    Modifier.weight(1f).clip(RoundedCornerShape(9.dp)).background(MTheme.panelAlt)
                        .border(1.dp, tint.copy(alpha = if (value == "--") 0.08f else 0.22f), RoundedCornerShape(9.dp))
                        .padding(horizontal = 8.dp, vertical = 9.dp),
                    verticalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Text(label, color = MTheme.muted, fontSize = 8.5.sp, fontFamily = FontFamily.Monospace)
                    Text(
                        value,
                        color = if (value == "--") MTheme.muted else MTheme.text,
                        fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
                        maxLines = 1, overflow = TextOverflow.Ellipsis
                    )
                }
            }
        }

        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
            Box(Modifier.size(5.dp).clip(CircleShape).background(statusTint))
            Text("${current.name} · $statusText", color = statusTint, fontSize = 10.5.sp)
            val updateText = if (snapshot == null) {
                if (state.hubConnected) "暂无采集数据" else "未连接 Mac"
            } else {
                "更新于 ${OLDateFormat.time(snapshot.ts)}"
            }
            Text(updateText, color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            Row(
                Modifier.clip(RoundedCornerShape(6.dp)).clickable { state.push(Route.Metrics) }.padding(4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                Text("全部数据", color = MTheme.accent, fontSize = 11.sp, fontWeight = FontWeight.Medium)
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.accent, modifier = Modifier.size(12.dp))
            }
        }
    }
}

private fun shortMetric(value: Int): String {
    if (value >= 10000) return String.format("%.1f万", value / 10000.0)
    return "$value"
}

// MARK: - Today topics card

@Composable
private fun TopicsCard(state: AndroidState) {
    val contentId = state.assistants.firstOrNull { it.roleKey == "content" }?.id ?: "content"
    val contentName = state.assistants.firstOrNull { it.roleKey == "content" }?.name ?: "内容助理"
    var showTopicsDialog by remember { mutableStateOf(false) }
    var pendingTopicsDialog by remember { mutableStateOf(false) }
    val clipboard = LocalClipboardManager.current
    val topicPrompt = "基于我刚生成的今日选题继续帮我：\n\n${state.contentDraft.trim()}\n\n请先帮我比较这 3 个选题，再挑一个最适合拍的，直接写成 60 秒可拍口播文案。"
    LaunchedEffect(state.topicsGenerating) {
        if (state.topicsGenerating) {
            pendingTopicsDialog = true
        } else if (pendingTopicsDialog) {
            pendingTopicsDialog = false
            if (state.contentDraft.isNotBlank()) showTopicsDialog = true
        }
    }
    Column(
        Modifier.fillMaxWidth().mCard(padding = 16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(
                Modifier.size(34.dp).clip(RoundedCornerShape(10.dp)).background(MTheme.accent.copy(alpha = 0.13f)),
                contentAlignment = Alignment.Center
            ) { SymbolIcon("sparkles", MTheme.accent, 16.dp) }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("今日选题", color = MTheme.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                Text("按 Mac 设置方向抓取热点，直接给 3 个选题", color = MTheme.muted, fontSize = 10.5.sp)
            }
            if (state.contentDraft.isNotBlank()) {
                Text(
                    "预览", color = MTheme.accent, fontSize = 11.sp, fontWeight = FontWeight.Medium,
                    modifier = Modifier.clip(RoundedCornerShape(7.dp)).background(MTheme.panelAlt)
                        .clickable { showTopicsDialog = true }.padding(horizontal = 8.dp, vertical = 6.dp)
                )
            }
            val generating = state.topicsGenerating
            Text(
                if (generating) "生成中…" else if (state.contentDraft.isEmpty()) "生成选题" else "换一批",
                color = MTheme.onAccent, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.clip(RoundedCornerShape(8.dp))
                    .background(MTheme.accent.copy(alpha = if (generating) 0.45f else 1f))
                    .clickable(enabled = !generating) { state.generateTopics() }
                    .padding(horizontal = 12.dp, vertical = 7.dp)
            )
        }

        if (state.hotTopics.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
                Text("当前热点", color = MTheme.secondary, fontSize = 10.5.sp, fontWeight = FontWeight.Medium)
                Row(
                    Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    state.hotTopics.forEach { item ->
                        Text(
                            item.title, color = MTheme.text, fontSize = 11.sp, fontWeight = FontWeight.Medium,
                            maxLines = 3, overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.width(180.dp).clip(RoundedCornerShape(9.dp))
                                .background(MTheme.panelAlt.copy(alpha = 0.8f))
                                .border(1.dp, MTheme.border.copy(alpha = 0.8f), RoundedCornerShape(9.dp))
                                .padding(9.dp)
                        )
                    }
                }
            }
        }

        if (state.contentDraft.isEmpty()) {
            Column(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(MTheme.panelAlt.copy(alpha = 0.72f)).padding(13.dp),
                verticalArrangement = Arrangement.spacedBy(5.dp)
            ) {
                Text("还没有今日选题", color = MTheme.secondary, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                Text("点右上角「生成选题」，${contentName}会按 Mac 设置里的热点方向抓取当前热点，直接给 3 个选题。", color = MTheme.muted, fontSize = 10.5.sp, lineHeight = 16.sp)
            }
        } else {
            Text(
                state.contentDraft, color = MTheme.text, fontSize = 12.sp, lineHeight = 19.sp,
                maxLines = 16, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                    .background(MTheme.panelAlt.copy(alpha = 0.72f))
                    .border(1.dp, MTheme.border.copy(alpha = 0.75f), RoundedCornerShape(10.dp))
                    .clickable { showTopicsDialog = true }
                    .padding(13.dp)
            )
        }

        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(
                Modifier.clip(RoundedCornerShape(8.dp)).background(MTheme.panelAlt)
                    .clickable {
                        val draft = state.contentDraft.trim()
                        if (draft.isEmpty()) {
                            state.openChat(contentId)
                        } else {
                            state.openChatWithDraft(contentId, topicPrompt)
                        }
                    }.padding(horizontal = 10.dp, vertical = 7.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(5.dp)
            ) {
                SymbolIcon("bubble", MTheme.secondary, 13.dp)
                Text("问${contentName}", color = MTheme.text, fontSize = 11.sp, fontWeight = FontWeight.Medium)
            }
            Row(
                Modifier.clip(RoundedCornerShape(8.dp)).background(MTheme.panelAlt)
                    .clickable { state.push(Route.Deliverables) }.padding(horizontal = 10.dp, vertical = 7.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(5.dp)
            ) {
                SymbolIcon("square.stack.3d.up", MTheme.secondary, 13.dp)
                Text("交付物", color = MTheme.text, fontSize = 11.sp, fontWeight = FontWeight.Medium)
            }
        }

        if (showTopicsDialog) {
            Dialog(onDismissRequest = { showTopicsDialog = false }) {
                Column(
                    Modifier.fillMaxWidth().fillMaxHeight(0.78f).clip(RoundedCornerShape(16.dp))
                        .background(MTheme.panel).padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text("今日选题阅读", color = MTheme.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                            Text("可关闭继续留在工作台，也可以转给${contentName}比较并写口播文案", color = MTheme.muted, fontSize = 10.sp)
                        }
                        Text("关闭", color = MTheme.secondary, fontSize = 12.sp, fontWeight = FontWeight.Medium,
                            modifier = Modifier.clip(RoundedCornerShape(7.dp)).background(MTheme.panelAlt)
                                .clickable { showTopicsDialog = false }.padding(horizontal = 10.dp, vertical = 7.dp))
                    }
                    Box(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())) {
                        Text(state.contentDraft, color = MTheme.text, fontSize = 13.sp, lineHeight = 21.sp)
                    }
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text("复制全部", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.Medium,
                            modifier = Modifier.clip(RoundedCornerShape(9.dp)).background(MTheme.panelAlt)
                                .clickable { clipboard.setText(AnnotatedString(state.contentDraft)); state.showToast("选题已复制") }
                                .padding(horizontal = 12.dp, vertical = 9.dp))
                        Spacer(Modifier.weight(1f))
                        Text("转${contentName}", color = MTheme.onAccent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
                            modifier = Modifier.clip(RoundedCornerShape(9.dp)).background(MTheme.accent)
                                .clickable(enabled = state.contentDraft.isNotBlank()) {
                                    showTopicsDialog = false
                                    state.openChatWithDraft(contentId, topicPrompt)
                                }.padding(horizontal = 14.dp, vertical = 9.dp))
                    }
                }
            }
        }
    }
}

// MARK: - Leads card

@Composable
private fun LeadsCard(state: AndroidState, onAddContact: () -> Unit) {
    val leads = state.contacts
        .filter { it.stage == "潜在客户" || it.stage == "在谈" }
        .sortedByDescending { it.updatedAt ?: it.createdAt }
    Column(
        Modifier.fillMaxWidth().mCard(padding = 16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(
                Modifier.size(34.dp).clip(RoundedCornerShape(10.dp)).background(MTheme.green.copy(alpha = 0.13f)),
                contentAlignment = Alignment.Center
            ) { SymbolIcon("person.crop.circle.badge.plus", MTheme.green, 16.dp) }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("拓展客户", color = MTheme.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                Text("把内容带来的咨询沉淀为客户", color = MTheme.muted, fontSize = 10.5.sp)
            }
            Text(
                "潜在 / 在谈 ${leads.size}", color = MTheme.green, fontSize = 9.sp,
                fontFamily = FontFamily.Monospace,
                modifier = Modifier.clip(CircleShape).background(MTheme.green.copy(alpha = 0.13f)).padding(horizontal = 7.dp, vertical = 3.dp)
            )
        }

        if (leads.isEmpty()) {
            Text(
                "有咨询进来时，把潜在客户和在谈客户接下来。", color = MTheme.muted, fontSize = 10.5.sp,
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                    .background(MTheme.panelAlt.copy(alpha = 0.65f)).padding(13.dp)
            )
        } else {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                leads.take(3).forEach { contact ->
                    Row(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(9.dp))
                            .background(MTheme.panelAlt.copy(alpha = 0.65f))
                            .clickable { state.push(Route.ClientDetail(contact.id)) }
                            .padding(horizontal = 10.dp, vertical = 9.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Box(
                            Modifier.size(28.dp).clip(CircleShape).background(MTheme.accentSoft),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(contact.name.take(1), color = MTheme.accent, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                        }
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(contact.name, color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.Medium, maxLines = 1)
                            Text(
                                if (contact.displayCompany == "—") contact.source else contact.displayCompany,
                                color = MTheme.muted, fontSize = 10.sp, maxLines = 1, overflow = TextOverflow.Ellipsis
                            )
                        }
                        Text(contact.stage, color = if (contact.stage == "在谈") MTheme.amber else MTheme.green, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(12.dp))
                    }
                }
            }
        }

        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(
                Modifier.clip(RoundedCornerShape(8.dp)).background(MTheme.accent.copy(alpha = 0.11f))
                    .clickable(onClick = onAddContact).padding(horizontal = 10.dp, vertical = 7.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(5.dp)
            ) {
                SymbolIcon("plus", MTheme.accent, 13.dp)
                Text("新增客户", color = MTheme.accent, fontSize = 11.sp, fontWeight = FontWeight.Medium)
            }
            Text(
                "全部客户", color = MTheme.accent, fontSize = 11.sp, fontWeight = FontWeight.Medium,
                modifier = Modifier.clip(RoundedCornerShape(6.dp)).clickable { state.selectTab(MobileTab.CLIENTS) }.padding(4.dp)
            )
        }
    }
}

// MARK: - Knowledge search card

@Composable
private fun KnowledgeSearchCard(state: AndroidState) {
    var query by remember { mutableStateOf("") }
    val trimmed = query.trim()
    val quickQueries = listOf("竞业限制", "合同审查", "劳动争议", "民间借贷", "律师函")
    val skillMatches = if (trimmed.isEmpty()) emptyList() else LegalLibrary.searchSkills(trimmed).take(4)
    val expertMatches = if (trimmed.isEmpty()) emptyList() else LegalLibrary.searchExperts(trimmed).take(3)
    val contractMatches = if (trimmed.isEmpty()) emptyList() else state.contractTemplates.filter {
        it.name.contains(trimmed, true) || it.category.contains(trimmed, true) || it.summary.contains(trimmed, true)
    }.take(3)
    val hasLocalMatches = skillMatches.isNotEmpty() || expertMatches.isNotEmpty() || contractMatches.isNotEmpty()

    Column(
        Modifier.fillMaxWidth().mCard(padding = 16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(
                Modifier.size(34.dp).clip(RoundedCornerShape(10.dp)).background(MTheme.teal.copy(alpha = 0.14f)),
                contentAlignment = Alignment.Center
            ) { SymbolIcon("books.vertical.fill", MTheme.teal, 16.dp) }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("知识搜索", color = MTheme.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                Text("技能、专家、法规、合同一站直达", color = MTheme.muted, fontSize = 10.5.sp)
            }
            Row(
                Modifier.clip(RoundedCornerShape(6.dp)).clickable { state.push(Route.Knowledge()) }.padding(4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                Text("知识库", color = MTheme.accent, fontSize = 11.sp, fontWeight = FontWeight.Medium)
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.accent, modifier = Modifier.size(12.dp))
            }
        }

        Row(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(MTheme.bg.copy(alpha = 0.8f))
                .border(1.dp, MTheme.border, RoundedCornerShape(10.dp))
                .padding(horizontal = 12.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Icon(Icons.Rounded.Search, contentDescription = null, tint = MTheme.teal, modifier = Modifier.size(16.dp))
            BasicTextField(
                value = query, onValueChange = { query = it }, singleLine = true,
                textStyle = TextStyle(color = MTheme.text, fontSize = 12.5.sp),
                modifier = Modifier.weight(1f),
                decorationBox = { inner ->
                    Box {
                        if (query.isEmpty()) Text("搜索技能、专家、法规、合同…", color = MTheme.muted, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        inner()
                    }
                }
            )
            if (query.isNotEmpty()) {
                Icon(
                    Icons.Rounded.Close, contentDescription = "清空", tint = MTheme.muted,
                    modifier = Modifier.size(16.dp).clickable { query = "" }
                )
            }
        }

        if (trimmed.isEmpty()) {
            Row(
                Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(7.dp)
            ) {
                Text("试试", color = MTheme.muted, fontSize = 10.sp)
                quickQueries.forEach { item ->
                    Text(
                        item, color = MTheme.secondary, fontSize = 10.5.sp, fontWeight = FontWeight.Medium,
                        modifier = Modifier.clip(CircleShape).background(MTheme.panelAlt).border(1.dp, MTheme.border, CircleShape)
                            .clickable { query = item }.padding(horizontal = 9.dp, vertical = 6.dp)
                    )
                }
            }

            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                KnowledgeStatTile("技能", "${LegalLibrary.skills.size}", "sparkles", MTheme.accent, Modifier.weight(1f)) {
                    state.push(Route.Knowledge())
                }
                KnowledgeStatTile("专家", "${LegalLibrary.experts.size}", "person.crop.rectangle.stack.fill", MTheme.purple, Modifier.weight(1f)) {
                    state.push(Route.Knowledge(mode = "experts"))
                }
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                KnowledgeStatTile("法规", "检索", "books.vertical.fill", MTheme.teal, Modifier.weight(1f)) {
                    state.push(Route.Knowledge(mode = "laws"))
                }
                KnowledgeStatTile("合同", "${state.contractTemplates.size}", "signature", MTheme.amber, Modifier.weight(1f)) {
                    state.push(Route.Contracts)
                }
            }
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(9.dp)).background(MTheme.panelAlt.copy(alpha = 0.72f))
                    .border(1.dp, MTheme.border.copy(alpha = 0.75f), RoundedCornerShape(9.dp))
                    .clickable { state.push(Route.Knowledge(mode = "cases")) }
                    .padding(horizontal = 10.dp, vertical = 9.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(9.dp)
            ) {
                Box(
                    Modifier.size(28.dp).clip(RoundedCornerShape(8.dp)).background(MTheme.amber.copy(alpha = 0.13f)),
                    contentAlignment = Alignment.Center
                ) { SymbolIcon("building.columns.fill", MTheme.amber, 14.dp) }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                    Text("裁判文书网案例检索", color = MTheme.text, fontSize = 11.5.sp, fontWeight = FontWeight.Medium)
                    Text("多选案例交给小文分析", color = MTheme.muted, fontSize = 9.5.sp)
                }
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(12.dp))
            }
        } else {
            if (!hasLocalMatches) {
                Column(
                    Modifier.fillMaxWidth().padding(vertical = 12.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    SymbolIcon("magnifyingglass", MTheme.muted, 22.dp)
                    Text("技能、专家与合同里没有匹配项", color = MTheme.secondary, fontSize = 11.5.sp, fontWeight = FontWeight.Medium)
                    Text("可以继续在法规库里搜索，或换个关键词", color = MTheme.muted, fontSize = 10.sp)
                }
            }
            if (skillMatches.isNotEmpty()) {
                SearchResultHeader("技能", skillMatches.size, "sparkles", MTheme.accent)
                skillMatches.forEach { skill ->
                    SearchResultRow("sparkles", MTheme.accent, skill.name, skill.summary, skill.categoryName) {
                        state.push(Route.LegalDetail("skill", skill.id))
                    }
                }
            }
            if (expertMatches.isNotEmpty()) {
                SearchResultHeader("专家", expertMatches.size, "person.crop.rectangle.stack.fill", MTheme.purple)
                expertMatches.forEach { expert ->
                    SearchResultRow("person.crop.rectangle.stack.fill", MTheme.purple, expert.name, expert.summary, expert.categoryName) {
                        state.push(Route.LegalDetail("expert", expert.id))
                    }
                }
            }
            if (contractMatches.isNotEmpty()) {
                SearchResultHeader("合同", contractMatches.size, "signature", MTheme.amber)
                contractMatches.forEach { template ->
                    SearchResultRow("signature", MTheme.amber, template.name, template.summary, template.category) {
                        state.push(Route.Contracts)
                    }
                }
            }
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(9.dp)).background(MTheme.teal.copy(alpha = 0.08f))
                    .border(1.dp, MTheme.teal.copy(alpha = 0.25f), RoundedCornerShape(9.dp))
                    .clickable { state.push(Route.Knowledge(mode = "laws", query = trimmed)) }
                    .padding(horizontal = 10.dp, vertical = 9.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(9.dp)
            ) {
                SymbolIcon("books.vertical.fill", MTheme.teal, 14.dp)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text("在法规库搜索「$trimmed」", color = MTheme.text, fontSize = 11.5.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(if (state.hubConnected) "查询 Mac 上的离线法规库" else "连接 Mac 后可查询法规", color = MTheme.muted, fontSize = 9.5.sp)
                }
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(12.dp))
            }
        }
    }
}

@Composable
private fun KnowledgeStatTile(title: String, value: String, symbol: String, tint: Color, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Column(
        modifier.clip(RoundedCornerShape(10.dp)).background(MTheme.panelAlt.copy(alpha = 0.72f))
            .border(1.dp, MTheme.border.copy(alpha = 0.75f), RoundedCornerShape(10.dp))
            .clickable(onClick = onClick).padding(horizontal = 10.dp, vertical = 9.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        SymbolIcon(symbol, tint, 13.dp)
        Text(value, color = MTheme.text, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
        Text(title, color = MTheme.secondary, fontSize = 10.sp)
    }
}

@Composable
private fun SearchResultHeader(title: String, count: Int, symbol: String, tint: Color) {
    Row(Modifier.fillMaxWidth().padding(top = 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        SymbolIcon(symbol, tint, 12.dp)
        Text(title, color = MTheme.text, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold)
        Text("$count", color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
    }
}

@Composable
private fun SearchResultRow(symbol: String, tint: Color, title: String, subtitle: String, tag: String, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(9.dp)).background(MTheme.panelAlt.copy(alpha = 0.62f))
            .clickable(onClick = onClick).padding(horizontal = 10.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(9.dp),
        verticalAlignment = Alignment.Top
    ) {
        Box(
            Modifier.size(24.dp).clip(RoundedCornerShape(6.dp)).background(tint.copy(alpha = 0.12f)),
            contentAlignment = Alignment.Center
        ) { SymbolIcon(symbol, tint, 13.dp) }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(subtitle, color = MTheme.muted, fontSize = 10.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        Text(
            tag, color = tint, fontSize = 8.5.sp, fontFamily = FontFamily.Monospace,
            modifier = Modifier.clip(CircleShape).background(tint.copy(alpha = 0.11f)).padding(horizontal = 6.dp, vertical = 3.dp)
        )
    }
}

// MARK: - Common skills card

@Composable
private fun CommonSkillsCard(state: AndroidState) {
    val ids = listOf(
        "nonlit-review-contract", "contract-comment-review", "legal-lawyer-letter", "lit-build-evidence-list",
        "util-legal-calculator", "lit-case-intake", "util-anonymize", "legal-deadline-extractor",
    )
    val skills = ids.mapNotNull { LegalLibrary.skill(it) }
    Column(
        Modifier.fillMaxWidth().mCard(padding = 16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(
                Modifier.size(34.dp).clip(RoundedCornerShape(10.dp)).background(MTheme.purple.copy(alpha = 0.13f)),
                contentAlignment = Alignment.Center
            ) { SymbolIcon("sparkles", MTheme.purple, 16.dp) }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("常用技能", color = MTheme.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                Text("点开看规范，右侧箭头直接交给助理", color = MTheme.muted, fontSize = 10.5.sp)
            }
            Row(
                Modifier.clip(RoundedCornerShape(6.dp)).clickable { state.push(Route.Knowledge()) }.padding(4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                Text("全部", color = MTheme.accent, fontSize = 11.sp, fontWeight = FontWeight.Medium)
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.accent, modifier = Modifier.size(12.dp))
            }
        }

        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            skills.chunked(2).forEach { row ->
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    row.forEach { skill ->
                        Row(
                            Modifier.weight(1f).heightIn(min = 52.dp).clip(RoundedCornerShape(9.dp))
                                .background(MTheme.panelAlt.copy(alpha = 0.72f))
                                .border(1.dp, MTheme.border.copy(alpha = 0.75f), RoundedCornerShape(9.dp))
                                .padding(start = 9.dp, end = 4.dp, top = 6.dp, bottom = 6.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(
                                Modifier.weight(1f).clickable {
                                    state.push(Route.LegalDetail("skill", skill.id))
                                },
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                SymbolIcon("sparkles", MTheme.accent, 12.dp)
                                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                                    Text(skill.name, color = MTheme.text, fontSize = 11.5.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text(skill.categoryName, color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace, maxLines = 1)
                                }
                            }
                            Box(
                                Modifier.size(30.dp).clip(CircleShape).clickable {
                                    state.useLegalSkill("skill", skill.id, skill.name)
                                },
                                contentAlignment = Alignment.Center
                            ) { SymbolIcon("arrow.up.right", MTheme.accent, 16.dp) }
                        }
                    }
                    if (row.size < 2) Spacer(Modifier.weight(1f))
                }
            }
        }
    }
}
