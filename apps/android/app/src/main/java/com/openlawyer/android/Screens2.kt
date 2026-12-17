package com.openlawyer.android

import android.app.DatePickerDialog
import android.app.TimePickerDialog
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import java.time.*
import java.time.format.DateTimeFormatter
import java.time.temporal.TemporalAdjusters

// MARK: - Clients

@Composable
fun ClientsScreen(state: AndroidState) {
    var showAdd by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    val filtered = state.contacts.filter {
        query.isEmpty() || it.name.contains(query, true) || it.company.contains(query, true) || it.tags.contains(query, true)
    }
    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "客户", trailing = {
            IconButton(onClick = { showAdd = true }, modifier = Modifier.size(36.dp)) {
                Icon(Icons.Rounded.Add, contentDescription = "新增客户", tint = MTheme.accent, modifier = Modifier.size(22.dp))
            }
        })
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)
                .clip(RoundedCornerShape(10.dp)).background(MTheme.panel)
                .border(1.dp, MTheme.border, RoundedCornerShape(10.dp))
                .padding(horizontal = 10.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)
        ) {
            Icon(Icons.Rounded.Search, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(16.dp))
            BasicTextField(
                value = query, onValueChange = { query = it }, singleLine = true,
                textStyle = TextStyle(color = MTheme.text, fontSize = 12.5.sp),
                modifier = Modifier.weight(1f),
                decorationBox = { inner ->
                    Box {
                        if (query.isEmpty()) Text("搜索姓名、公司、标签", color = MTheme.muted, fontSize = 12.5.sp)
                        inner()
                    }
                }
            )
        }
        if (filtered.isEmpty()) {
            Box(Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) {
                Text(if (state.contacts.isEmpty()) "还没有客户，点右上角新增" else "没有匹配的客户", color = MTheme.muted, fontSize = 12.sp)
            }
        } else {
            LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(horizontal = 14.dp, vertical = 4.dp)
            ) {
                item { Spacer(Modifier.height(4.dp)) }
                items(filtered, key = { it.id }) { contact ->
                    ClientRow(contact) { state.push(Route.ClientDetail(contact.id)) }
                }
                item { Spacer(Modifier.height(96.dp)) }
            }
        }
    }
    if (showAdd) AddContactSheet(state) { showAdd = false }
}

@Composable
private fun ClientRow(contact: Contact, onClick: () -> Unit) {
    Column(
        Modifier.fillMaxWidth().padding(vertical = 4.dp).mCard(padding = 13.dp).clickable(onClick = onClick),
        verticalArrangement = Arrangement.spacedBy(5.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(contact.name, color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.Medium)
            Text(contact.type, color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
        }
        Text(contact.displayCompany, color = MTheme.secondary, fontSize = 11.sp)
        val tags = contact.tags.split(",").map { it.trim() }.filter { it.isNotEmpty() }.take(3)
        if (tags.isNotEmpty()) {
            Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                tags.forEach { MChip(it, MTheme.accent) }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(contact.stage, color = MTheme.accent, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
            Text("每 ${contact.followupCycleDays} 天维护", color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
            contact.nextFollowupAt?.let { next ->
                Text(
                    if (contact.isFollowupDue) "已到期" else OLDateFormat.shortDate(next),
                    color = if (contact.isFollowupDue) MTheme.amber else MTheme.muted,
                    fontSize = 9.sp, fontFamily = FontFamily.Monospace
                )
            }
        }
    }
}

@Composable
private fun AddContactSheet(state: AndroidState, onDismiss: () -> Unit) {
    var name by remember { mutableStateOf("") }
    var company by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var wechat by remember { mutableStateOf("") }
    var email by remember { mutableStateOf("") }
    var tags by remember { mutableStateOf("") }
    var note by remember { mutableStateOf("") }
    var type by remember { mutableStateOf("个人客户") }
    var source by remember { mutableStateOf("手动录入") }
    var customSource by remember { mutableStateOf("") }
    var stage by remember { mutableStateOf("潜在客户") }
    var cycleDays by remember { mutableIntStateOf(30) }
    val types = listOf("个人客户", "企业客户", "同行", "其他")
    val stages = listOf("潜在客户", "在谈", "在办", "已结案", "长期维护")
    val sources = listOf("手动录入", "电子名片扫码", "抖音内容", "转介绍", "线下活动", "公众号", "其他")

    FullScreenSheet(
        title = "新增客户", onDismiss = onDismiss, leftText = "取消",
        trailing = {
            TopTextButton("保存", enabled = name.trim().isNotEmpty()) {
                state.addContact(
                    Contact(
                        name = name.trim(), company = company, phone = phone, wechat = wechat, email = email,
                        type = type, tags = tags,
                        source = if (source == "其他") customSource.trim().ifEmpty { "其他" } else source,
                        note = note, stage = stage, followupCycleDays = cycleDays.coerceAtLeast(1)
                    )
                )
                onDismiss()
            }
        }
    ) {
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            FormSection("基本信息") {
                FormTextField(name, { name = it }, "姓名")
                FormDivider()
                FormTextField(company, { company = it }, "公司")
                FormDivider()
                FormPicker("类型", type, types) { type = it }
            }
            FormSection("联系方式") {
                FormTextField(phone, { phone = it }, "电话", keyboardType = androidx.compose.ui.text.input.KeyboardType.Phone)
                FormDivider()
                FormTextField(wechat, { wechat = it }, "微信")
                FormDivider()
                FormTextField(email, { email = it }, "邮箱", keyboardType = androidx.compose.ui.text.input.KeyboardType.Email)
            }
            FormSection("维护") {
                FormPicker("客户阶段", stage, stages) { stage = it }
                FormDivider()
                Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("维护周期：每 $cycleDays 天", color = MTheme.text, fontSize = 13.sp, modifier = Modifier.weight(1f))
                    listOf(-1 to "−", 1 to "+").forEach { (delta, label) ->
                        Box(
                            Modifier.padding(start = 6.dp).size(28.dp).clip(RoundedCornerShape(7.dp)).background(MTheme.panelAlt)
                                .clickable { cycleDays = (cycleDays + delta).coerceIn(1, 3650) },
                            contentAlignment = Alignment.Center
                        ) { Text(label, color = MTheme.accent, fontSize = 15.sp, fontWeight = FontWeight.Medium) }
                    }
                }
            }
            FormSection("来源") {
                FormPicker("客户来源", source, sources) { source = it }
                if (source == "其他") {
                    FormDivider()
                    FormTextField(customSource, { customSource = it }, "自定义来源")
                }
            }
            FormSection("标签与备注") {
                FormTextField(tags, { tags = it }, "标签，逗号分隔")
                FormDivider()
                FormTextField(note, { note = it }, "备注", singleLine = false, minLines = 3)
            }
        }
    }
}

// MARK: - Client detail

@Composable
fun ClientDetailScreen(state: AndroidState, contactId: String) {
    val contact = state.contacts.firstOrNull { it.id == contactId }
    if (contact == null) {
        Column(Modifier.fillMaxSize().background(MTheme.bg)) {
            OLTopBar(title = "客户", onBack = { state.pop() })
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { Text("客户不存在", color = MTheme.muted, fontSize = 12.sp) }
        }
        return
    }
    val current = state.contacts.firstOrNull { it.id == contact.id } ?: contact
    var activities by remember { mutableStateOf<List<ClientActivity>>(emptyList()) }
    var loading by remember { mutableStateOf(false) }
    var showRecord by remember { mutableStateOf(false) }
    var recordNote by remember { mutableStateOf("") }
    var showAddMatter by remember { mutableStateOf(false) }

    LaunchedEffect(current.id, state.hubConnected) {
        if (state.hubConnected) {
            loading = true
            activities = runCatching { HubApi.activities(state.hubURL, state.hubToken, current.id) }.getOrDefault(emptyList())
            loading = false
        } else activities = emptyList()
    }

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = current.name, onBack = { state.pop() })
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            FormSection("客户") {
                FormInfoRow("姓名", current.name)
                FormDivider()
                FormInfoRow("公司", current.displayCompany)
                FormDivider()
                FormInfoRow("类型", current.type)
                FormDivider()
                FormInfoRow("阶段", current.stage)
                FormDivider()
                FormInfoRow("维护周期", "每 ${current.followupCycleDays} 天")
                FormDivider()
                FormInfoRow("上次联系", OLDateFormat.date(current.effectiveLastContact))
                FormDivider()
                FormInfoRow("下次维护", current.nextFollowupAt?.let { OLDateFormat.date(it) + if (current.isFollowupDue) " · 已到期" else "" } ?: "—")
                FormDivider()
                FormInfoRow("电话", current.phone.ifEmpty { "未填写" })
                FormDivider()
                FormInfoRow("微信", current.wechat.ifEmpty { "未填写" })
                FormDivider()
                FormInfoRow("邮箱", current.email.ifEmpty { "未填写 · 合同可下载 PDF" })
                if (current.tags.isNotEmpty()) {
                    FormDivider()
                    FormInfoRow("标签", current.tags)
                }
                if (current.note.isNotEmpty()) {
                    FormDivider()
                    Text(current.note, color = MTheme.secondary, fontSize = 11.sp, modifier = Modifier.padding(14.dp))
                }
            }
            FormSection("快捷指令") {
                FormActionRow("已联系 · 记录并顺延维护日期", "phone") { showRecord = true }
                FormDivider()
                FormActionRow("生成客户方案", "doc.text") {
                    state.send("给客户${current.name}生成一份法律服务方案，先了解需求并给出服务目标、服务内容、交付物、响应机制、报价和下一步。", contactId = current.id)
                    state.selectTab(MobileTab.CHAT)
                }
                FormDivider()
                FormActionRow("跟进与回访", "phone") {
                    state.send("帮我跟进客户${current.name}：梳理最近沟通、待办事项和下一步回访建议。", contactId = current.id)
                    state.selectTab(MobileTab.CHAT)
                }
            }
            FormSection("事项") {
                val items = state.mattersFor(current.id)
                if (items.isEmpty()) {
                    Text("还没有事项", color = MTheme.muted, fontSize = 11.sp, modifier = Modifier.padding(14.dp))
                } else {
                    items.forEachIndexed { idx, matter ->
                        Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(matter.title, color = MTheme.text, fontSize = 12.5.sp, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
                                Text(matter.stage, color = if (matter.isActive) MTheme.accent else MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                            }
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                Text(matter.category, color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                                matter.nextDeadlineAt?.let { deadline ->
                                    Text(
                                        "期限 ${OLDateFormat.shortDate(deadline)}",
                                        color = if (deadline < System.currentTimeMillis()) MTheme.red else MTheme.amber,
                                        fontSize = 9.sp, fontFamily = FontFamily.Monospace
                                    )
                                }
                            }
                            if (matter.summary.isNotEmpty()) {
                                Text(matter.summary, color = MTheme.secondary, fontSize = 10.5.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            }
                        }
                        if (idx < items.lastIndex) FormDivider()
                    }
                }
                FormDivider()
                FormActionRow("新增事项", "plus.circle") { showAddMatter = true }
            }
            FormSection("服务日志") {
                if (loading && activities.isEmpty()) {
                    Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        CircularProgressIndicator(color = MTheme.accent, strokeWidth = 2.dp, modifier = Modifier.size(14.dp))
                        Text("同步中…", color = MTheme.muted, fontSize = 11.sp)
                    }
                } else if (activities.isEmpty()) {
                    Text("还没有服务记录", color = MTheme.muted, fontSize = 11.sp, modifier = Modifier.padding(14.dp))
                } else {
                    activities.forEachIndexed { idx, activity ->
                        Row(Modifier.fillMaxWidth().padding(14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top) {
                            Box(Modifier.size(22.dp).clip(CircleShape).background(MTheme.accent.copy(alpha = 0.12f)), contentAlignment = Alignment.Center) {
                                SymbolIcon(activitySymbol(activity.kind), MTheme.accent, 12.dp)
                            }
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                Text(activity.title, color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                                if (activity.detail.isNotEmpty()) Text(activity.detail, color = MTheme.secondary, fontSize = 10.sp)
                                Text(OLDateFormat.dateTime(activity.createdAt), color = MTheme.muted, fontSize = 8.sp, fontFamily = FontFamily.Monospace)
                            }
                        }
                        if (idx < activities.lastIndex) FormDivider()
                    }
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }

    if (showRecord) {
        AlertDialog(
            onDismissRequest = { showRecord = false; recordNote = "" },
            containerColor = MTheme.panel,
            title = { Text("记录联系 · ${current.name}", color = MTheme.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("会按每 ${current.followupCycleDays} 天自动顺延下次维护日期", color = MTheme.secondary, fontSize = 12.sp)
                    FormTextField(recordNote, { recordNote = it }, "沟通内容（可选）", modifier = Modifier.clip(RoundedCornerShape(8.dp)).background(MTheme.panelAlt))
                }
            },
            confirmButton = {
                TextButton(onClick = { state.recordContact(current, recordNote); recordNote = ""; showRecord = false }) {
                    Text("记录并顺延", color = MTheme.accent)
                }
            },
            dismissButton = { TextButton(onClick = { recordNote = ""; showRecord = false }) { Text("取消", color = MTheme.secondary) } }
        )
    }
    if (showAddMatter) AddMatterSheet(state, current) { showAddMatter = false }
}

private fun activitySymbol(kind: String): String = when (kind) {
    "email" -> "envelope"; "call" -> "phone"; "meeting" -> "person.2"; "document" -> "doc.text"
    "delivery" -> "shippingbox"; "consult" -> "bubble"; "court" -> "building.columns"; else -> "note.text"
}

@Composable
private fun AddMatterSheet(state: AndroidState, contact: Contact, onDismiss: () -> Unit) {
    var title by remember { mutableStateOf("") }
    var category by remember { mutableStateOf("合同纠纷") }
    var stage by remember { mutableStateOf("在办") }
    var court by remember { mutableStateOf("") }
    var caseNo by remember { mutableStateOf("") }
    var hasDeadline by remember { mutableStateOf(false) }
    var deadline by remember { mutableLongStateOf(System.currentTimeMillis() + 7 * 86400_000L) }
    var summary by remember { mutableStateOf("") }
    val categories = listOf("合同纠纷", "劳动争议", "婚姻家事", "刑事辩护", "公司法务", "知识产权", "房产纠纷", "债权债务", "侵权", "其他")
    val stages = listOf("咨询", "在谈", "在办", "待开庭", "已结案")
    val context = LocalContext.current

    FullScreenSheet(
        title = "新增事项 · ${contact.name}", onDismiss = onDismiss, leftText = "取消",
        trailing = {
            TopTextButton("保存", enabled = title.trim().isNotEmpty()) {
                state.saveMatter(
                    Matter(
                        contactId = contact.id, title = title.trim(), category = category, stage = stage,
                        status = if (stage == "已结案") "closed" else "active",
                        court = court, caseNo = caseNo, summary = summary,
                        nextDeadlineAt = if (hasDeadline) deadline else null
                    )
                )
                onDismiss()
            }
        }
    ) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            FormSection("事项") {
                FormTextField(title, { title = it }, "事项名称")
                FormDivider()
                FormPicker("类型", category, categories) { category = it }
                FormDivider()
                FormPicker("阶段", stage, stages) { stage = it }
            }
            FormSection("案件信息") {
                FormTextField(court, { court = it }, "受理机构")
                FormDivider()
                FormTextField(caseNo, { caseNo = it }, "案号")
                FormDivider()
                Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("设置关键期限", color = MTheme.text, fontSize = 13.sp, modifier = Modifier.weight(1f))
                    Switch(checked = hasDeadline, onCheckedChange = { hasDeadline = it })
                }
                if (hasDeadline) {
                    FormDivider()
                    FormActionRow(OLDateFormat.dateTime(deadline), "calendar", MTheme.accent) {
                        pickDateTime(context, deadline) { deadline = it }
                    }
                }
                FormDivider()
                FormTextField(summary, { summary = it }, "事项摘要", singleLine = false, minLines = 2)
            }
        }
    }
}

// MARK: - Calendar

private enum class CalMode(val label: String) { MONTH("月"), WEEK("周"), DAY("日"), YEAR("年") }

@Composable
fun CalendarScreen(state: AndroidState) {
    val context = LocalContext.current
    var mode by remember { mutableStateOf(CalMode.MONTH) }
    var selectedDate by remember { mutableLongStateOf(System.currentTimeMillis()) }
    var visibleMonth by remember { mutableLongStateOf(OLDateFormat.startOfDay(System.currentTimeMillis())) }
    var showAdd by remember { mutableStateOf(false) }
    var selectedEvent by remember { mutableStateOf<WorkEvent?>(null) }
    val weekdays = listOf("日", "一", "二", "三", "四", "五", "六")
    val selectedZ = Instant.ofEpochMilli(selectedDate).atZone(ZoneId.systemDefault()).toLocalDate()

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(
            title = "日历",
            onBack = { state.pop() },
            leftText = "今天",
            onLeftClick = { selectedDate = System.currentTimeMillis(); visibleMonth = OLDateFormat.startOfDay(System.currentTimeMillis()) },
            trailing = {
                IconButton(onClick = { showAdd = true }, modifier = Modifier.size(36.dp)) {
                    Icon(Icons.Rounded.Add, contentDescription = "新增安排", tint = MTheme.accent, modifier = Modifier.size(22.dp))
                }
            }
        )
        // mode segmented
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp).clip(RoundedCornerShape(9.dp)).background(MTheme.panelAlt).padding(2.dp)
        ) {
            CalMode.entries.forEach { item ->
                val selected = mode == item
                Box(
                    Modifier.weight(1f).clip(RoundedCornerShape(7.dp)).background(if (selected) MTheme.panel else Color.Transparent)
                        .clickable { mode = item }.padding(vertical = 6.dp),
                    contentAlignment = Alignment.Center
                ) { Text(item.label, color = if (selected) MTheme.text else MTheme.secondary, fontSize = 12.sp, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal) }
            }
        }
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            when (mode) {
                CalMode.MONTH -> {
                    MonthCard(state, visibleMonth, selectedDate, weekdays, onMonthChange = { visibleMonth = it }) { date ->
                        selectedDate = date
                        visibleMonth = date
                    }
                    EventList(state, selectedZ) { selectedEvent = it }
                }
                CalMode.WEEK -> {
                    WeekCard(selectedDate, selectedZ) { selectedDate = it }
                    EventList(state, selectedZ) { selectedEvent = it }
                }
                CalMode.DAY -> {
                    Column(Modifier.fillMaxWidth().mCard(padding = 14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(OLDateFormat.monthDayWeek(selectedDate) + " · ${selectedZ.year}年", color = MTheme.text, fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
                        Text("共 ${state.events.count { OLDateFormat.isSameDay(it.start, selectedDate) }} 项安排", color = MTheme.muted, fontSize = 10.sp, fontFamily = FontFamily.Monospace)
                    }
                    EventList(state, selectedZ) { selectedEvent = it }
                }
                CalMode.YEAR -> YearCard(state, visibleMonth) { monthDate ->
                    visibleMonth = monthDate
                    selectedDate = monthDate
                    mode = CalMode.MONTH
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
    if (showAdd) AddEventSheet(state, selectedDate) { showAdd = false }
    selectedEvent?.let { event -> EventDetailDialog(state, event) { selectedEvent = null } }
}

@Composable
private fun MonthCard(state: AndroidState, visibleMonth: Long, selectedDate: Long, weekdays: List<String>, onMonthChange: (Long) -> Unit, onSelect: (Long) -> Unit) {
    val zm = Instant.ofEpochMilli(visibleMonth).atZone(ZoneId.systemDefault())
    val year = zm.year; val month = zm.monthValue
    val first = LocalDate.of(year, month, 1)
    val length = first.lengthOfMonth()
    val leading = first.dayOfWeek.value % 7
    val cells = (0 until leading).map { null as LocalDate? } + (1..length).map { LocalDate.of(year, month, it) as LocalDate? }
    val padded = cells + List((7 - cells.size % 7) % 7) { null as LocalDate? }
    Column(Modifier.fillMaxWidth().mCard(padding = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(
                Icons.Rounded.ChevronLeft, contentDescription = "上月", tint = MTheme.secondary,
                modifier = Modifier.size(22.dp).clickable {
                    onMonthChange(first.minusMonths(1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli())
                }
            )
            Text("${year}年${month}月", color = MTheme.text, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
            Icon(
                Icons.Rounded.ChevronRight, contentDescription = "下月", tint = MTheme.secondary,
                modifier = Modifier.size(22.dp).clickable {
                    onMonthChange(first.plusMonths(1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli())
                }
            )
        }
        Row(Modifier.fillMaxWidth()) {
            weekdays.forEach { d ->
                Text(d, color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace, textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
            }
        }
        padded.chunked(7).forEach { week ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                week.forEach { date ->
                    Box(Modifier.weight(1f)) {
                        if (date != null) {
                            val dateMs = date.atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()
                            val selected = OLDateFormat.isSameDay(dateMs, selectedDate)
                            val today = date == LocalDate.now()
                            val dayEvents = state.events.filter { OLDateFormat.isSameDay(it.start, dateMs) }
                            val hasEvent = dayEvents.isNotEmpty()
                            val tint = dayEvents.firstOrNull()?.let { eventTint(it.kind) } ?: MTheme.accent
                            Column(
                                Modifier.fillMaxWidth().height(34.dp).clip(RoundedCornerShape(8.dp))
                                    .background(if (selected) MTheme.accent else if (today) MTheme.panelAlt else Color.Transparent)
                                    .clickable { onSelect(dateMs) },
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.Center
                            ) {
                                Text("${date.dayOfMonth}", color = if (selected) MTheme.onAccent else MTheme.text, fontSize = 12.sp, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal)
                                Box(Modifier.padding(top = 2.dp).size(4.dp).clip(CircleShape).background(if (selected) MTheme.onAccent else if (hasEvent) tint else Color.Transparent))
                            }
                        } else Spacer(Modifier.height(34.dp))
                    }
                }
            }
        }
    }
}

@Composable
private fun WeekCard(selectedDate: Long, selectedZ: LocalDate, onSelect: (Long) -> Unit) {
    val start = selectedZ.with(TemporalAdjusters.previousOrSame(DayOfWeek.SUNDAY))
    val days = (0L..6L).map { start.plusDays(it) }
    Column(Modifier.fillMaxWidth().mCard(padding = 12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(
                Icons.Rounded.ChevronLeft, contentDescription = null, tint = MTheme.secondary,
                modifier = Modifier.size(22.dp).clickable { onSelect(start.minusWeeks(1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()) }
            )
            Text(
                "${start.monthValue}月${start.dayOfMonth}日 – ${days.last().monthValue}月${days.last().dayOfMonth}日",
                color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center, modifier = Modifier.weight(1f)
            )
            Icon(
                Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.secondary,
                modifier = Modifier.size(22.dp).clickable { onSelect(start.plusWeeks(1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()) }
            )
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            days.forEach { day ->
                val dayMs = day.atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()
                val selected = OLDateFormat.isSameDay(dayMs, selectedDate)
                Column(
                    Modifier.weight(1f).height(46.dp).clip(RoundedCornerShape(9.dp))
                        .background(if (selected) MTheme.accent else MTheme.panelAlt)
                        .clickable { onSelect(dayMs) },
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center
                ) {
                    Text(OLDateFormat.weekdayNarrow(day.dayOfWeek), color = if (selected) MTheme.onAccent else MTheme.secondary, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                    Text("${day.dayOfMonth}", color = if (selected) MTheme.onAccent else MTheme.secondary, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }
}

@Composable
private fun YearCard(state: AndroidState, visibleMonth: Long, onMonth: (Long) -> Unit) {
    val year = Instant.ofEpochMilli(visibleMonth).atZone(ZoneId.systemDefault()).year
    Column(Modifier.fillMaxWidth().mCard(padding = 12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(
                Icons.Rounded.ChevronLeft, contentDescription = null, tint = MTheme.secondary,
                modifier = Modifier.size(22.dp).clickable {
                    val next = LocalDate.of(year - 1, 1, 1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()
                    onMonth(next)
                }
            )
            Text("$year 年", color = MTheme.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
            Icon(
                Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.secondary,
                modifier = Modifier.size(22.dp).clickable {
                    val next = LocalDate.of(year + 1, 1, 1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()
                    onMonth(next)
                }
            )
        }
        (0 until 12).chunked(3).forEach { row ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                row.forEach { m ->
                    val count = state.events.count {
                        val z = Instant.ofEpochMilli(it.start).atZone(ZoneId.systemDefault())
                        z.year == year && z.monthValue == m + 1
                    }
                    Column(
                        Modifier.weight(1f).clip(RoundedCornerShape(10.dp)).background(MTheme.panelAlt)
                            .clickable {
                                onMonth(LocalDate.of(year, m + 1, 1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli())
                            }.padding(vertical = 14.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        Text("${m + 1}月", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                        Text(if (count == 0) "无安排" else "$count 项", color = if (count == 0) MTheme.muted else MTheme.accent, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                    }
                }
            }
        }
    }
}

@Composable
private fun EventList(state: AndroidState, selectedZ: LocalDate, onSelect: (WorkEvent) -> Unit) {
    val dayEvents = state.events.filter { OLDateFormat.isSameDay(it.start, selectedZ.atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()) }.sortedBy { it.start }
    Column(Modifier.fillMaxWidth().mCard(padding = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("${selectedZ.monthValue}月${selectedZ.dayOfMonth}日 ${OLDateFormat.weekdayWide(selectedZ.dayOfWeek)} 的安排", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            Text("${dayEvents.size} 项", color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
        }
        if (dayEvents.isEmpty()) {
            Text("这一天没有安排", color = MTheme.muted, fontSize = 11.sp, modifier = Modifier.padding(vertical = 10.dp))
        } else {
            dayEvents.forEach { event ->
                Row(
                    Modifier.fillMaxWidth().clickable { onSelect(event) }.padding(vertical = 5.dp),
                    horizontalArrangement = Arrangement.spacedBy(9.dp), verticalAlignment = Alignment.Top
                ) {
                    Column(Modifier.width(44.dp), horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(OLDateFormat.time(event.start), color = MTheme.text, fontSize = 10.sp, fontFamily = FontFamily.Monospace)
                        Text(OLDateFormat.time(event.end), color = MTheme.muted, fontSize = 8.sp, fontFamily = FontFamily.Monospace)
                    }
                    Box(Modifier.width(2.dp).height(36.dp).clip(RoundedCornerShape(1.dp)).background(eventTint(event.kind)))
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(event.title, color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                        if (event.detail.isNotEmpty()) Text(event.detail, color = MTheme.secondary, fontSize = 10.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
        }
    }
}

@Composable
private fun EventDetailDialog(state: AndroidState, event: WorkEvent, onDismiss: () -> Unit) {
    val current = state.events.firstOrNull { it.id == event.id } ?: event
    val assistant = state.assistants.firstOrNull { it.id == current.assistantId }
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Surface(Modifier.fillMaxSize(), color = MTheme.bg) {
            Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
                OLTopBar(title = "安排详情", leftText = "关闭", onLeftClick = onDismiss)
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        MCapsuleLabel(eventKindLabel(current.kind), eventTint(current.kind))
                        Spacer(Modifier.weight(1f))
                        Text(OLDateFormat.monthDayWeek(current.start), color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                    }
                    Text(current.title, color = MTheme.text, fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        SymbolIcon("clock", MTheme.secondary, 12.dp)
                        Text("${OLDateFormat.time(current.start)} – ${OLDateFormat.time(current.end)}", color = MTheme.secondary, fontSize = 10.sp, fontFamily = FontFamily.Monospace)
                    }
                    state.contacts.firstOrNull { it.id == current.contactId }?.let { contact ->
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            SymbolIcon("person", MTheme.secondary, 12.dp)
                            Text(contact.name, color = MTheme.secondary, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                        }
                    }
                    if (current.detail.isNotEmpty()) Text(current.detail, color = MTheme.secondary, fontSize = 13.sp, lineHeight = 20.sp)
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            if (current.isDone) "恢复待办" else "标记完成", color = MTheme.accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
                            modifier = Modifier.clickable {
                                state.updateEvent(current.copy(status = if (current.isDone) "scheduled" else "done"))
                            }.padding(vertical = 4.dp)
                        )
                        Spacer(Modifier.weight(1f))
                        Text(
                            "删除", color = MTheme.red, fontSize = 12.sp, fontWeight = FontWeight.Medium,
                            modifier = Modifier.clickable { state.deleteEvent(current); onDismiss() }.padding(vertical = 4.dp)
                        )
                    }
                    Box(Modifier.fillMaxWidth().height(1.dp).background(MTheme.border))
                    if (assistant != null) {
                        Row(
                            Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(MTheme.panel).padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            MAvatar(assistant, 32.dp)
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(assistant.name, color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                                Text("负责这件事的助理", color = MTheme.muted, fontSize = 10.sp)
                            }
                            Text(
                                "和它对话", color = MTheme.accent, fontSize = 11.sp, fontWeight = FontWeight.Medium,
                                modifier = Modifier.clickable {
                                    onDismiss()
                                    state.pop()
                                    state.openChat(assistant.id)
                                }.padding(4.dp)
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AddEventSheet(state: AndroidState, date: Long, onDismiss: () -> Unit) {
    val context = LocalContext.current
    var title by remember { mutableStateOf("") }
    var detail by remember { mutableStateOf("") }
    var kind by remember { mutableStateOf("schedule") }
    var startTime by remember { mutableLongStateOf(combineDateAndNow(date)) }
    var duration by remember { mutableIntStateOf(60) }
    var contactId by remember { mutableStateOf("") }
    val kinds = listOf("schedule", "client", "document", "content", "intel")
    val durations = listOf(30, 60, 90, 120)

    FullScreenSheet(
        title = "新增安排", onDismiss = onDismiss, leftText = "取消",
        trailing = {
            TopTextButton("保存", enabled = title.trim().isNotEmpty()) {
                val start = startTime
                val event = WorkEvent(
                    title = title, detail = detail, kind = kind,
                    assistantId = if (kind == "content") "content" else if (kind == "client") "client" else "schedule",
                    start = start, end = start + duration * 60_000L, contactId = contactId, source = "manual"
                )
                state.addEvent(event)
                onDismiss()
            }
        }
    ) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            FormSection("安排") {
                FormTextField(title, { title = it }, "标题")
                FormDivider()
                FormTextField(detail, { detail = it }, "说明", singleLine = false, minLines = 2)
                FormDivider()
                FormPicker("类型", eventKindLabel(kind), kinds.map { eventKindLabel(it) }) { label ->
                    kind = kinds.first { eventKindLabel(it) == label }
                }
            }
            FormSection("时间") {
                FormActionRow(OLDateFormat.dateTime(startTime), "calendar", MTheme.accent) {
                    pickDateTime(context, startTime) { startTime = it }
                }
                FormDivider()
                FormPicker("时长", "$duration 分钟", durations.map { "$it 分钟" }) { duration = it.substringBefore(" ").toIntOrNull() ?: 60 }
            }
            if (state.contacts.isNotEmpty()) {
                FormSection("关联") {
                    val items = listOf("" to "不关联") + state.contacts.map { it.id to it.name }
                    FormPicker("客户", items.firstOrNull { it.first == contactId }?.second ?: "不关联", items.map { it.second }) { label ->
                        contactId = items.first { it.second == label }.first
                    }
                }
            }
        }
    }
}

private fun combineDateAndNow(dateMs: Long): Long {
    val date = Instant.ofEpochMilli(dateMs).atZone(ZoneId.systemDefault()).toLocalDate()
    val now = LocalTime.now()
    return date.atTime(now.hour, now.minute).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
}

fun pickDateTime(context: Context, initialMs: Long, onPicked: (Long) -> Unit) {
    val z = Instant.ofEpochMilli(initialMs).atZone(ZoneId.systemDefault())
    DatePickerDialog(context, { _, year, month, day ->
        TimePickerDialog(context, { _, hour, minute ->
            onPicked(LocalDateTime.of(year, month + 1, day, hour, minute).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli())
        }, z.hour, z.minute, true).show()
    }, z.year, z.monthValue - 1, z.dayOfMonth).show()
}

// MARK: - Work timeline

@Composable
fun WorkTimelineScreen(state: AndroidState) {
    val grouped = state.events.sortedBy { it.start }.groupBy { OLDateFormat.startOfDay(it.start) }.toSortedMap()
    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "工作安排", leftText = "关闭", onLeftClick = { state.pop() })
        if (grouped.isEmpty()) {
            Box(Modifier.fillMaxSize().padding(30.dp), contentAlignment = Alignment.Center) { Text("还没有工作安排", color = MTheme.muted, fontSize = 12.sp) }
        } else {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
                grouped.forEach { (day, events) ->
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(OLDateFormat.monthDayWeek(day), color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                        events.forEach { event ->
                            Row(
                                Modifier.fillMaxWidth().mCard(padding = 11.dp),
                                horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.Top
                            ) {
                                Column(Modifier.width(48.dp), horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(OLDateFormat.time(event.start), color = MTheme.text, fontSize = 10.sp, fontFamily = FontFamily.Monospace)
                                    Text(OLDateFormat.time(event.end), color = MTheme.muted, fontSize = 8.sp, fontFamily = FontFamily.Monospace)
                                }
                                Box(Modifier.width(2.dp).height(38.dp).clip(RoundedCornerShape(1.dp)).background(eventTint(event.kind)))
                                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(event.title, color = MTheme.text, fontSize = 12.5.sp, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
                                        MCapsuleLabel(eventKindLabel(event.kind), eventTint(event.kind))
                                    }
                                    if (event.detail.isNotEmpty()) Text(event.detail, color = MTheme.secondary, fontSize = 10.5.sp, lineHeight = 15.sp)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
