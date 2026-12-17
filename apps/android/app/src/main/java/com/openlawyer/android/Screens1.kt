package com.openlawyer.android

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.hardware.Camera
import android.net.Uri
import android.os.Handler
import android.os.HandlerThread
import android.view.SurfaceHolder
import android.view.SurfaceView
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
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
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.MultiFormatReader
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.common.HybridBinarizer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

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

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "工作台")
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp)
                .padding(top = 8.dp, bottom = 96.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Text("今日工作入口", color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                DashboardEntryCard(
                    symbol = "calendar",
                    tint = MTheme.teal,
                    title = "今日日程",
                    detail = nextEvent?.let { "${OLDateFormat.time(it.start)} · ${it.title}" }
                        ?: "今天没有安排，点开查看完整日历",
                    badge = "${todayEvents.size} 项",
                    onClick = { state.push(Route.Calendar) }
                )
                DashboardEntryCard(
                    symbol = "person.crop.circle.badge.clock",
                    tint = if (maintenance.any { it.isFollowupDue }) MTheme.amber else MTheme.green,
                    title = "本周待维护客户",
                    detail = maintenance.firstOrNull()?.let {
                        "${it.name} · 下次 ${it.nextFollowupAt?.let { ms -> OLDateFormat.shortDate(ms) } ?: "—"}"
                    } ?: "本周没有到期维护",
                    badge = "${maintenance.size} 位",
                    onClick = { state.selectTab(MobileTab.CLIENTS) }
                )
                DashboardEntryCard(
                    symbol = "briefcase",
                    tint = MTheme.accent,
                    title = "在办事项",
                    detail = activeMatters.firstOrNull()?.title ?: "暂无在办事项，在客户页建立",
                    badge = "${activeMatters.size} 件",
                    onClick = { state.selectTab(MobileTab.CLIENTS) }
                )
                DashboardEntryCard(
                    symbol = "checkmark.shield",
                    tint = MTheme.amber,
                    title = "待处理事项",
                    detail = pending.firstOrNull()?.title ?: "没有待处理事项",
                    badge = "${pending.size} 条",
                    onClick = { state.push(Route.Approvals) }
                )
            }

            if (todayEvents.isNotEmpty()) {
                Text("今日日程", color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 2.dp))
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    todayEvents.forEach { event ->
                        Row(
                            Modifier.fillMaxWidth().mCard(padding = 11.dp),
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                            verticalAlignment = Alignment.Top
                        ) {
                            Box(
                                Modifier.size(22.dp).clickable {
                                    state.updateEvent(event.copy(status = if (event.isDone) "scheduled" else "done"))
                                },
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    if (event.isDone) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked,
                                    contentDescription = null,
                                    tint = if (event.isDone) MTheme.green else MTheme.muted,
                                    modifier = Modifier.size(17.dp)
                                )
                            }
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                Text(
                                    event.title,
                                    color = if (event.isDone) MTheme.muted else MTheme.text,
                                    fontSize = 12.5.sp,
                                    fontWeight = FontWeight.Medium,
                                    textDecoration = if (event.isDone) androidx.compose.ui.text.style.TextDecoration.LineThrough else null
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
                Text("本周待维护", color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 2.dp))
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    maintenance.take(6).forEach { contact ->
                        Row(
                            Modifier.fillMaxWidth().mCard(padding = 11.dp),
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(contact.name, color = MTheme.text, fontSize = 12.5.sp, fontWeight = FontWeight.Medium)
                                Text(
                                    "每 ${contact.followupCycleDays} 天维护 · ${if (contact.isFollowupDue) "已到期" else contact.nextFollowupAt?.let { OLDateFormat.shortDate(it) } ?: "—"}",
                                    color = if (contact.isFollowupDue) MTheme.amber else MTheme.muted,
                                    fontSize = 9.sp,
                                    fontFamily = FontFamily.Monospace
                                )
                            }
                            Text(
                                "已联系",
                                color = MTheme.accent,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Medium,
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
}

@Composable
fun DashboardEntryCard(symbol: String, tint: Color, title: String, detail: String, badge: String, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().mCard(padding = 13.dp).clickable(onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(11.dp)
    ) {
        Box(
            Modifier.size(38.dp).clip(CircleShape).background(tint.copy(alpha = 0.13f)),
            contentAlignment = Alignment.Center
        ) { SymbolIcon(symbol, tint, 17.dp) }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(title, color = MTheme.text, fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold)
            Text(detail, color = MTheme.secondary, fontSize = 10.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Text(badge, color = tint, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(12.dp))
    }
}

// MARK: - Approvals

@Composable
fun ApprovalsScreen(state: AndroidState) {
    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "待审批", onBack = { state.pop() })
        ApprovalsContent(state)
    }
}

@Composable
private fun ApprovalsContent(state: AndroidState) {
    var selected by remember { mutableStateOf<Approval?>(null) }
    val pending = state.approvals.filter { it.isPending }
    val handled = state.approvals.filter { !it.isPending }.take(12)
    LazyColumn(
        Modifier.fillMaxSize(),
        contentPadding = PaddingValues(14.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        if (pending.isEmpty()) {
            item {
                Box(Modifier.fillMaxWidth().height(120.dp).mCard(), contentAlignment = Alignment.Center) {
                    Text("没有待审批事项", color = MTheme.muted, fontSize = 12.sp)
                }
            }
        } else {
            items(pending, key = { it.id }) { approval -> ApprovalRow(approval) { selected = approval } }
        }
        if (handled.isNotEmpty()) {
            item {
                Text("最近处理", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 4.dp))
            }
            items(handled, key = { it.id }) { approval -> ApprovalRow(approval) { selected = approval } }
        }
    }
    selected?.let { approval ->
        ApprovalDetailDialog(state, approval) { selected = null }
    }
}

@Composable
private fun ApprovalRow(approval: Approval, onClick: () -> Unit) {
    val tint = if (approval.isPending) MTheme.amber else MTheme.muted
    val symbol = when (approval.kind) {
        "email" -> "envelope"; "publish" -> "paperplane"; "message" -> "bubble"; else -> "checkmark.shield"
    }
    Row(
        Modifier.fillMaxWidth().mCard(padding = 12.dp).clickable(onClick = onClick),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.Top
    ) {
        Box(
            Modifier.size(24.dp).clip(CircleShape).background(tint.copy(alpha = 0.12f)),
            contentAlignment = Alignment.Center
        ) { SymbolIcon(symbol, tint, 13.dp) }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(approval.title, color = MTheme.text, fontSize = 12.5.sp, fontWeight = FontWeight.Medium)
            Text(approval.detail, color = MTheme.secondary, fontSize = 11.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(
                "完成时间：${OLDateFormat.dateTime(approval.createdAt)}",
                color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace
            )
        }
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(12.dp).padding(top = 4.dp))
    }
}

@Composable
private fun ApprovalDetailDialog(state: AndroidState, approval: Approval, onDismiss: () -> Unit) {
    val kindLabel = when (approval.kind) {
        "email" -> "邮件"; "publish" -> "发布"; "message" -> "消息"; else -> "动作"
    }
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Surface(Modifier.fillMaxSize(), color = MTheme.bg) {
            Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
                OLTopBar(title = "审批详情", leftText = "关闭", onLeftClick = onDismiss)
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        MCapsuleLabel(kindLabel, MTheme.amber)
                        Spacer(Modifier.weight(1f))
                        Text("完成时间：${OLDateFormat.dateTime(approval.createdAt)}", color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                    }
                    Text(approval.title, color = MTheme.text, fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
                    Text(approval.detail, color = MTheme.secondary, fontSize = 13.sp, lineHeight = 20.sp)
                    Box(Modifier.fillMaxWidth().height(1.dp).background(MTheme.border))
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text("处理说明", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                        Text("批准后由对应助理执行；驳回后动作不会发生。所有决定都会写入审计记录。", color = MTheme.secondary, fontSize = 11.sp, lineHeight = 17.sp)
                    }
                    Text(
                        if (state.hubConnected) "当前连接：Mac Hub" else "未连接 Mac，决定仅保存在本机",
                        color = if (state.hubConnected) MTheme.green else MTheme.muted,
                        fontSize = 9.sp, fontFamily = FontFamily.Monospace
                    )
                }
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Box(
                        Modifier.weight(1f).clip(RoundedCornerShape(11.dp)).background(MTheme.red.copy(alpha = 0.14f))
                            .clickable { state.decide(approval, "rejected"); onDismiss() }.padding(vertical = 13.dp),
                        contentAlignment = Alignment.Center
                    ) { Text("驳回", color = MTheme.red, fontSize = 14.sp, fontWeight = FontWeight.Medium) }
                    Box(
                        Modifier.weight(1f).clip(RoundedCornerShape(11.dp)).background(MTheme.accent)
                            .clickable { state.decide(approval, "approved"); onDismiss() }.padding(vertical = 13.dp),
                        contentAlignment = Alignment.Center
                    ) { Text("批准", color = MTheme.onAccent, fontSize = 14.sp, fontWeight = FontWeight.SemiBold) }
                }
            }
        }
    }
}

// MARK: - Team

@Composable
fun TeamScreen(state: AndroidState) {
    var showManage by remember { mutableStateOf(false) }
    var showScanner by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "对话")
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 96.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            if (!state.hubConnected) {
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                        .background(MTheme.accent.copy(alpha = 0.08f))
                        .border(1.dp, MTheme.accent.copy(alpha = 0.24f), RoundedCornerShape(12.dp))
                        .clickable { showScanner = true }.padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    SymbolIcon("qrcode.viewfinder", MTheme.accent, 20.dp)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text("未连接 Mac", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    }
                    if (state.hubStatus == "连接中…") {
                        CircularProgressIndicator(color = MTheme.accent, strokeWidth = 2.dp, modifier = Modifier.size(16.dp))
                    } else {
                        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(12.dp))
                    }
                }
            }

            val chief = state.assistants.firstOrNull { it.roleKey == "chief" }
            if (chief != null) {
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(MTheme.panel)
                        .border(1.dp, MTheme.accent.copy(alpha = 0.22f), RoundedCornerShape(12.dp))
                        .clickable { state.openChat("group") }.padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Box(
                        Modifier.size(36.dp).clip(RoundedCornerShape(10.dp)).background(MTheme.accent.copy(alpha = 0.14f)),
                        contentAlignment = Alignment.Center
                    ) { Icon(Icons.Rounded.ChatBubbleOutline, contentDescription = null, tint = MTheme.accent, modifier = Modifier.size(19.dp)) }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text("群聊 · 总控", color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                        Text("所有助理都在，总控统一跟进", color = MTheme.muted, fontSize = 10.sp)
                    }
                    if (state.unreadThreads.contains("group")) {
                        Box(Modifier.size(7.dp).clip(CircleShape).background(MTheme.red))
                    }
                    Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(12.dp))
                }
            }

            if (!state.teamConfigured) {
                Column(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                        .background(MTheme.accent.copy(alpha = 0.08f))
                        .border(1.dp, MTheme.accent.copy(alpha = 0.25f), RoundedCornerShape(14.dp))
                        .padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        SymbolIcon("sparkles", MTheme.accent, 14.dp)
                        Text("助理团队还未设置", color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                    }
                    Text("先为每位助理选择工作方式：协助（出草稿等你确认）或自动（按你设定的节奏执行）。设置一次即可，之后不用每次再选。", color = MTheme.secondary, fontSize = 11.sp, lineHeight = 17.sp)
                    Box(
                        Modifier.clip(RoundedCornerShape(9.dp)).background(MTheme.accent).clickable { showManage = true }
                            .padding(horizontal = 14.dp, vertical = 8.dp)
                    ) { Text("开始设置", color = MTheme.onAccent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold) }
                }
            }

            state.assistants.forEach { assistant ->
                AssistantCard(state, assistant) { state.openChat(assistant.id) }
            }

            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(MTheme.panel)
                    .border(1.dp, MTheme.border, RoundedCornerShape(10.dp)).clickable { showManage = true }
                    .padding(horizontal = 12.dp, vertical = 11.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                SymbolIcon("gearshape", MTheme.secondary, 12.dp)
                Text("助理设置", color = MTheme.secondary, fontSize = 11.sp, modifier = Modifier.weight(1f))
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.secondary, modifier = Modifier.size(11.dp))
            }
        }
    }

    if (showManage) {
        TeamManageSheet(state) { showManage = false }
    }
    if (showScanner) {
        QRScannerSheet(onDismiss = { showScanner = false }) { code ->
            showScanner = false
            state.pair(code)
        }
    }
}

@Composable
private fun AssistantCard(state: AndroidState, assistant: Assistant, onClick: () -> Unit) {
    Column(
        Modifier.fillMaxWidth().mCard(padding = 13.dp).clickable(onClick = onClick),
        verticalArrangement = Arrangement.spacedBy(11.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            MAvatar(assistant, 36.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    Text(assistant.name, color = MTheme.text, fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold)
                    if (state.unreadThreads.contains(assistant.id)) {
                        Box(Modifier.size(7.dp).clip(CircleShape).background(MTheme.red))
                    }
                    Text("AI", color = MTheme.muted, fontSize = 8.sp, fontFamily = FontFamily.Monospace)
                }
                Text(roleLabel(assistant.roleKey), color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
            }
            MCapsuleLabel(assistant.trustLabel, if (assistant.trustLevel == "assist") MTheme.accent else MTheme.green)
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(12.dp))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top) {
            Box(Modifier.padding(top = 5.dp).size(5.dp).clip(CircleShape).background(if (assistant.enabled) MTheme.green else MTheme.muted))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("正在做", color = MTheme.muted, fontSize = 8.sp, fontFamily = FontFamily.Monospace)
                Text(assistant.currentTask.ifEmpty { "待命中" }, color = MTheme.text, fontSize = 11.5.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top) {
            SymbolIcon("arrow.turn.down.right", MTheme.muted, 10.dp, Modifier.padding(top = 3.dp))
            Text(
                "接下来：${assistant.nextTask.ifEmpty { "等待你的指令" }}",
                color = MTheme.secondary, fontSize = 11.sp, maxLines = 2, overflow = TextOverflow.Ellipsis
            )
        }
        if (assistant.trustLevel == "auto") {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                SymbolIcon("clock", MTheme.green, 10.dp)
                Text(assistant.autoWindowLabel, color = MTheme.green, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
            }
        }
    }
}

@Composable
private fun TeamManageSheet(state: AndroidState, onDismiss: () -> Unit) {
    val draft = remember { mutableStateListOf<Assistant>().apply { addAll(state.assistants) } }
    val days = listOf("工作日", "每天", "仅周末")
    val cadences = listOf("每小时", "每 2 小时", "每天一次", "手动")
    val times = (6..23).map { "%02d:00".format(it) }
    FullScreenSheet(
        title = "统一管理",
        onDismiss = onDismiss,
        leftText = "取消",
        trailing = {
            TopTextButton("保存") {
                state.saveTeam(draft.toList())
                onDismiss()
            }
        }
    ) {
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text("设置一次即可。选择「自动」后设定节奏；「协助」只出草稿，等你确认。", color = MTheme.secondary, fontSize = 11.sp)
            draft.forEachIndexed { index, assistant ->
                Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
                    Text(roleLabel(assistant.roleKey), color = MTheme.secondary, fontSize = 11.sp, modifier = Modifier.padding(start = 4.dp))
                    FormSection {
                        Row(Modifier.padding(horizontal = 14.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            MAvatar(assistant, 28.dp)
                            BasicTextField(
                                value = assistant.name,
                                onValueChange = { draft[index] = draft[index].copy(name = it) },
                                singleLine = true,
                                textStyle = TextStyle(color = MTheme.text, fontSize = 13.sp),
                                modifier = Modifier.weight(1f)
                            )
                        }
                        FormDivider()
                        Row(Modifier.padding(horizontal = 14.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text("模式", color = MTheme.text, fontSize = 13.sp, modifier = Modifier.weight(1f))
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                listOf("assist" to "协助", "auto" to "自动").forEach { (value, label) ->
                                    val selected = assistant.trustLevel == value
                                    Text(
                                        label,
                                        color = if (selected) MTheme.onAccent else MTheme.secondary,
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Medium,
                                        modifier = Modifier.clip(RoundedCornerShape(7.dp))
                                            .background(if (selected) MTheme.accent else MTheme.panelAlt)
                                            .clickable { draft[index] = draft[index].copy(trustLevel = value) }
                                            .padding(horizontal = 12.dp, vertical = 5.dp)
                                    )
                                }
                            }
                        }
                        if (assistant.trustLevel == "auto") {
                            FormDivider()
                            FormPicker("适用日期", assistant.autoDays, days) { draft[index] = draft[index].copy(autoDays = it) }
                            FormDivider()
                            FormPicker("开始", assistant.autoStart, times) { draft[index] = draft[index].copy(autoStart = it) }
                            FormDivider()
                            FormPicker("结束", assistant.autoEnd, times) { draft[index] = draft[index].copy(autoEnd = it) }
                            FormDivider()
                            FormPicker("执行节奏", assistant.autoCadence, cadences) { draft[index] = draft[index].copy(autoCadence = it) }
                        }
                    }
                    if (assistant.trustLevel == "auto") {
                        Text("自动只覆盖读资讯、拉评论、生成草稿；发送、发布、交付仍需你确认。", color = MTheme.muted, fontSize = 10.sp, modifier = Modifier.padding(horizontal = 4.dp))
                    }
                }
            }
        }
    }
}

// MARK: - Chat

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ChatScreen(state: AndroidState, assistantId: String, isGroup: Boolean) {
    val thread = if (isGroup) "group" else assistantId
    val assistant = state.assistants.firstOrNull { it.id == assistantId }
        ?: state.assistants.firstOrNull()
        ?: Assistant("chief", "chief", "小律", "sparkles", "接指令 · 分派 · 汇总")
    var input by remember { mutableStateOf("") }
    var activeSkill by remember { mutableStateOf<ChatComposerSeed?>(null) }
    var skillTaskId by remember { mutableStateOf<String?>(null) }
    var selectedMessage by remember { mutableStateOf<ChatMessage?>(null) }
    var showAssistants by remember { mutableStateOf(false) }
    var previewBitmap by remember { mutableStateOf<Bitmap?>(null) }
    var imageBase64 by remember { mutableStateOf<String?>(null) }
    var imagePreview by remember { mutableStateOf<Bitmap?>(null) }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val listState = rememberLazyListState()

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) {
            val encoded = compressImageToBase64(context, uri)
            if (encoded != null) {
                imageBase64 = encoded
                imagePreview = runCatching {
                    val bytes = android.util.Base64.decode(encoded, android.util.Base64.DEFAULT)
                    BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                }.getOrNull()
            }
        }
    }

    LaunchedEffect(assistantId, isGroup) {
        state.chatThread = thread
        state.selectedAssistantID = assistantId
    }
    LaunchedEffect(state.chatThread) {
        val skill = activeSkill
        if (skill != null && skill.threadId != state.chatThread) {
            activeSkill = null
            skillTaskId = null
        }
    }
    LaunchedEffect(state.chatSeed?.id, state.chatThread) {
        val seed = state.chatSeed
        if (seed != null && seed.threadId == state.chatThread) {
            state.chatSeed = null
            activeSkill = seed
            skillTaskId = newId()
        }
    }

    val threadMessages = state.messages.filter { it.threadId == thread }
    val activeTask = ChatTaskResolver.activeTask(threadMessages)
    val quickReplies = if (activeTask != null && !activeTask.isAwaitingReply) {
        val last = activeTask.lastReply
        if (last != null) {
            val role = state.assistants.firstOrNull { it.id == last.assistantId }?.roleKey
            ChatQuickReplies.suggestionsFor(last, role)
        } else emptyList()
    } else emptyList()

    LaunchedEffect(threadMessages.size, state.isThinkingIn(thread)) {
        if (threadMessages.isNotEmpty()) listState.animateScrollToItem(threadMessages.lastIndex)
    }

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(
            title = if (isGroup) "群聊 · 总控" else assistant.name,
            onBack = { state.chatThread = "group"; state.pop() },
            trailing = {
                if (isGroup) {
                    IconButton(onClick = { showAssistants = true }, modifier = Modifier.size(36.dp)) {
                        Icon(Icons.Rounded.Groups, contentDescription = "助理", tint = MTheme.accent, modifier = Modifier.size(20.dp))
                    }
                }
            }
        )
        // status strip
        Row(
            Modifier.fillMaxWidth().background(MTheme.panel).padding(horizontal = 14.dp, vertical = 8.dp),
            verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            MAvatar(assistant, 22.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("正在做 · ${assistant.currentTask.ifEmpty { "待命中" }}", color = MTheme.text, fontSize = 11.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text("接下来：${assistant.nextTask.ifEmpty { "等待你的指令" }}", color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            if (assistant.trustLevel == "auto") {
                MCapsuleLabel("自动", MTheme.green)
            }
        }
        Box(Modifier.fillMaxWidth().height(1.dp).background(MTheme.border))

        LazyColumn(
            state = listState,
            modifier = Modifier.weight(1f).fillMaxWidth(),
            contentPadding = PaddingValues(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            items(threadMessages, key = { it.id }) { message ->
                ChatRow(
                    state = state,
                    message = message,
                    threadMessages = threadMessages,
                    onTap = { selectedMessage = message },
                    onLongPress = {
                        copyToClipboard(context, message.text)
                        state.showToast("已复制")
                    },
                    onImageTap = { previewBitmap = it },
                    onFile = { path ->
                        scope.launch {
                            val client = state.currentHubClient()
                            if (client != null) {
                                val bytes = runCatching { HubApi.downloadMedia(client.first, client.second, path) }.getOrNull()
                                if (bytes != null) {
                                    val ext = path.substringAfterLast('.', "bin")
                                    shareBytes(context, bytes, "chat-${System.currentTimeMillis()}.$ext", if (ext == "pdf") "application/pdf" else "application/octet-stream")
                                } else state.showToast("文件下载失败")
                            }
                        }
                    },
                    onVideo = { path ->
                        scope.launch {
                            val client = state.currentHubClient()
                            if (client != null) {
                                val bytes = runCatching { HubApi.downloadMedia(client.first, client.second, path) }.getOrNull()
                                if (bytes != null) {
                                    val dir = File(context.cacheDir, "shared").apply { mkdirs() }
                                    val file = File(dir, "preview.mp4")
                                    file.writeBytes(bytes)
                                    val uri = androidx.core.content.FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
                                    val intent = Intent(Intent.ACTION_VIEW).apply {
                                        setDataAndType(uri, "video/mp4")
                                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    }
                                    runCatching { context.startActivity(intent) }.onFailure { state.showToast("没有可用的视频播放器") }
                                } else state.showToast("成片下载失败")
                            }
                        }
                    }
                )
            }
            if (state.isThinkingIn(thread)) {
                item(key = "thinking") {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                        CircularProgressIndicator(color = MTheme.accent, strokeWidth = 2.dp, modifier = Modifier.size(14.dp))
                        Text("${assistant.name} 正在处理当前任务…", color = MTheme.secondary, fontSize = 11.sp)
                    }
                }
            }
        }

        // Composer
        Column(Modifier.fillMaxWidth().background(MTheme.bg).padding(top = 6.dp, bottom = 8.dp)) {
            if (quickReplies.isNotEmpty()) {
                Row(
                    Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 14.dp),
                    horizontalArrangement = Arrangement.spacedBy(7.dp)
                ) {
                    quickReplies.forEach { prompt ->
                        Text(
                            prompt, color = MTheme.secondary, fontSize = 11.sp,
                            modifier = Modifier.clip(CircleShape).background(MTheme.panel)
                                .border(1.dp, MTheme.border, CircleShape)
                                .clickable {
                                    val taskId = ChatTaskResolver.activeTask(state.messages.filter { it.threadId == state.chatThread })?.taskId
                                    state.send(prompt, taskId = taskId)
                                }
                                .padding(horizontal = 10.dp, vertical = 6.dp)
                        )
                    }
                }
                Spacer(Modifier.height(8.dp))
            }
            activeSkill?.let { skill ->
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 14.dp).clip(RoundedCornerShape(9.dp))
                        .background(MTheme.accent.copy(alpha = 0.10f))
                        .border(1.dp, MTheme.accent.copy(alpha = 0.24f), RoundedCornerShape(9.dp))
                        .padding(horizontal = 10.dp, vertical = 7.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)
                ) {
                    SymbolIcon(if (skill.skillKind == "expert") "person.crop.rectangle.stack.fill" else "sparkles", MTheme.accent, 12.dp)
                    Text("正在使用${if (skill.skillKind == "expert") "专家" else "技能"}：${skill.skillName}", color = MTheme.text, fontSize = 11.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                    Box(
                        Modifier.size(22.dp).clip(CircleShape).background(MTheme.panelAlt).clickable {
                            activeSkill = null; skillTaskId = null
                        },
                        contentAlignment = Alignment.Center
                    ) { Icon(Icons.Rounded.Close, contentDescription = null, tint = MTheme.secondary, modifier = Modifier.size(11.dp)) }
                }
                Spacer(Modifier.height(8.dp))
            }
            imagePreview?.let { bmp ->
                Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Image(bmp.asImageBitmap(), contentDescription = null, modifier = Modifier.size(64.dp).clip(RoundedCornerShape(10.dp)))
                    Text("移除图片", color = MTheme.red, fontSize = 10.sp, modifier = Modifier.clickable {
                        imageBase64 = null; imagePreview = null
                    }.padding(4.dp))
                }
                Spacer(Modifier.height(6.dp))
            }
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 14.dp),
                verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Box(
                    Modifier.size(32.dp).clip(CircleShape).background(MTheme.panel).clickable {
                        picker.launch(androidx.activity.result.PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                    },
                    contentAlignment = Alignment.Center
                ) { Icon(Icons.Rounded.Image, contentDescription = "图片", tint = MTheme.accent, modifier = Modifier.size(16.dp)) }

                BasicTextField(
                    value = input,
                    onValueChange = { input = it },
                    textStyle = TextStyle(color = MTheme.text, fontSize = 12.5.sp, lineHeight = 18.sp),
                    modifier = Modifier.weight(1f).heightIn(min = 38.dp, max = 110.dp)
                        .clip(RoundedCornerShape(11.dp)).background(MTheme.panel)
                        .border(1.dp, MTheme.border, RoundedCornerShape(11.dp))
                        .padding(horizontal = 12.dp, vertical = 9.dp),
                    decorationBox = { inner ->
                        Box {
                            if (input.isEmpty()) {
                                Text(
                                    activeSkill?.let { "描述你要「${it.skillName}」处理的具体需求…" } ?: "告诉${assistant.name}你要做什么…",
                                    color = MTheme.muted, fontSize = 12.5.sp
                                )
                            }
                            inner()
                        }
                    }
                )
                val canSend = input.trim().isNotEmpty() || imageBase64 != null || activeSkill != null
                Box(
                    Modifier.size(34.dp).clip(CircleShape).background(MTheme.accent.copy(alpha = if (canSend) 1f else 0.45f))
                        .clickable(enabled = canSend) {
                            val text = input
                            val image = imageBase64
                            val skill = activeSkill
                            input = ""
                            imageBase64 = null
                            imagePreview = null
                            if (skill != null && image == null) {
                                activeSkill = null
                                val taskId = skillTaskId ?: newId()
                                skillTaskId = taskId
                                state.send(
                                    LegalSkillCodec.encode(skill.skillKind, skill.skillId, skill.skillName, text),
                                    imageBase64 = null,
                                    taskId = taskId,
                                )
                            } else {
                                activeSkill = null
                                skillTaskId = null
                                state.send(text, imageBase64 = image)
                            }
                        },
                    contentAlignment = Alignment.Center
                ) { Icon(Icons.Rounded.ArrowUpward, contentDescription = "发送", tint = MTheme.onAccent, modifier = Modifier.size(17.dp)) }
            }
        }
    }

    if (showAssistants) {
        AssistantListSheet(state) { showAssistants = false }
    }
    previewBitmap?.let { bmp ->
        ImageViewerDialog(bitmap = bmp, onDismiss = { previewBitmap = null })
    }
    selectedMessage?.let { msg ->
        MessageDetailSheet(state, msg) { selectedMessage = null }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ChatRow(
    state: AndroidState,
    message: ChatMessage,
    threadMessages: List<ChatMessage>,
    onTap: () -> Unit,
    onLongPress: () -> Unit,
    onImageTap: (Bitmap) -> Unit,
    onFile: (String) -> Unit,
    onVideo: (String) -> Unit,
) {
    if (message.role == "user") {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
            Text(
                message.text, color = MTheme.text, fontSize = 12.5.sp, lineHeight = 19.sp,
                modifier = Modifier.padding(start = 40.dp).clip(RoundedCornerShape(12.dp))
                    .background(MTheme.accent.copy(alpha = 0.17f))
                    .combinedClickable(onClick = onTap, onLongClick = onLongPress)
                    .padding(horizontal = 12.dp, vertical = 8.dp)
            )
        }
        return
    }
    val author = state.assistants.firstOrNull { it.id == message.assistantId }
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top) {
        if (author != null) MAvatar(author, 24.dp)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(author?.name ?: "助理", color = MTheme.secondary, fontSize = 10.sp, fontWeight = FontWeight.SemiBold)
            val ctx = requestContext(message, threadMessages)
            if (ctx != null) {
                Text("回复：$ctx", color = MTheme.accent.copy(alpha = 0.9f), fontSize = 9.5.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Text(
                message.text, color = MTheme.text, fontSize = 12.5.sp, lineHeight = 20.sp,
                modifier = Modifier.clip(RoundedCornerShape(12.dp)).background(MTheme.panel)
                    .border(1.dp, MTheme.border, RoundedCornerShape(12.dp))
                    .combinedClickable(onClick = onTap, onLongClick = onLongPress)
                    .padding(horizontal = 12.dp, vertical = 9.dp)
            )
            val path = message.mediaPath
            if (path != null && message.mediaKind == "image") {
                RemoteImage(path = path, state = state, width = 220.dp, height = 180.dp, onTap = onImageTap)
            } else if (path != null && message.mediaKind == "file") {
                MediaActionChip("file", "打开 / 分享文件") { onFile(path) }
            } else if (path != null && message.mediaKind == "video") {
                MediaActionChip("video", "预览成片") { onVideo(path) }
            }
        }
        Spacer(Modifier.width(30.dp))
    }
}

@Composable
private fun MediaActionChip(kind: String, label: String, onClick: () -> Unit) {
    Row(
        Modifier.clip(CircleShape).background(MTheme.accent.copy(alpha = 0.12f)).clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        SymbolIcon(if (kind == "video") "play.rectangle" else "doc.richtext", MTheme.accent, 13.dp)
        Text(label, color = MTheme.accent, fontSize = 11.sp, fontWeight = FontWeight.Medium)
    }
}

private fun requestContext(message: ChatMessage, list: List<ChatMessage>): String? {
    if (message.role != "assistant") return null
    val index = list.indexOfFirst { it.id == message.id }
    if (index < 0) return null
    var nearestUser: ChatMessage? = null
    for (i in index - 1 downTo 0) {
        if (list[i].role == "user") { nearestUser = list[i]; break }
    }
    val taskId = ChatTaskResolver.resolvedTaskId(message, list)
    val nearestTask = nearestUser?.let { ChatTaskResolver.resolvedTaskId(it, list) }
    if (nearestTask == taskId) return null
    val snapshot = ChatTaskResolver.task(taskId, list) ?: return null
    val flat = snapshot.request.text.replace("\n", " ").trim()
    if (flat.isEmpty()) return null
    return if (flat.length > 26) flat.take(26) + "…" else flat
}

@Composable
private fun MessageDetailSheet(state: AndroidState, message: ChatMessage, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val assistant = state.assistants.firstOrNull { it.id == message.assistantId }
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Surface(Modifier.fillMaxSize(), color = MTheme.bg) {
            Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
                OLTopBar(
                    title = "消息详情", leftText = "关闭", onLeftClick = onDismiss,
                    trailing = {
                        IconButton(onClick = { shareText(context, message.text) }, modifier = Modifier.size(36.dp)) {
                            Icon(Icons.Rounded.Share, contentDescription = "分享", tint = MTheme.accent, modifier = Modifier.size(18.dp))
                        }
                    }
                )
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        if (assistant != null) MAvatar(assistant, 32.dp)
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(assistant?.name ?: if (message.role == "user") "我" else "助理", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                            Text(OLDateFormat.dateTime(message.createdAt), color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                        }
                        Text(if (message.role == "user") "我的输入" else "助理输出", color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                    }
                    Box(Modifier.fillMaxWidth().height(1.dp).background(MTheme.border))
                    Text(message.text, color = MTheme.text, fontSize = 13.sp, lineHeight = 21.sp)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        BorderedActionButton("复制", {
                            copyToClipboard(context, message.text)
                            state.showToast("已复制")
                        }, symbol = "doc.on.doc")
                        BorderedActionButton("分享", { shareText(context, message.text) }, symbol = "square.and.arrow.up")
                    }
                }
            }
        }
    }
}

@Composable
private fun AssistantListSheet(state: AndroidState, onDismiss: () -> Unit) {
    FullScreenSheet(title = "助理", onDismiss = onDismiss, leftText = "关闭") {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(state.assistants, key = { it.id }) { assistant ->
                Row(
                    Modifier.fillMaxWidth().mCard(padding = 11.dp).clickable {
                        onDismiss()
                        if (state.tab == MobileTab.CHAT) state.openChat(assistant.id)
                    },
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    MAvatar(assistant, 30.dp)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(assistant.name, color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                        Text(assistant.currentTask.ifEmpty { assistant.tagline }, color = MTheme.muted, fontSize = 10.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Text(assistant.trustLabel, color = MTheme.secondary, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                }
            }
        }
    }
}

// MARK: - QR Scanner

@Composable
fun QRScannerSheet(onDismiss: () -> Unit, onResult: (String) -> Unit) {
    val context = LocalContext.current
    var hasPermission by remember {
        mutableStateOf(
            context.checkSelfPermission(android.Manifest.permission.CAMERA) == android.content.pm.PackageManager.PERMISSION_GRANTED
        )
    }
    val permissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        hasPermission = granted
    }
    LaunchedEffect(Unit) {
        if (!hasPermission) permissionLauncher.launch(android.Manifest.permission.CAMERA)
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Surface(Modifier.fillMaxSize(), color = Color.Black) {
            Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
                Row(
                    Modifier.fillMaxWidth().background(MTheme.bg).padding(horizontal = 8.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("取消", color = MTheme.accent, fontSize = 16.sp, modifier = Modifier.clip(RoundedCornerShape(6.dp)).clickable(onClick = onDismiss).padding(horizontal = 10.dp, vertical = 6.dp))
                    Text("连接 Mac", color = MTheme.text, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f), textAlign = TextAlign.Center)
                    Spacer(Modifier.width(60.dp))
                }
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    if (hasPermission) {
                        QRScannerCamera(
                            modifier = Modifier.fillMaxSize(),
                            onCode = { code -> onResult(code) }
                        )
                        Text(
                            "对准桌面端的绑定二维码",
                            color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Medium,
                            modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 40.dp)
                                .clip(CircleShape).background(Color.Black.copy(alpha = 0.55f))
                                .padding(horizontal = 14.dp, vertical = 8.dp)
                        )
                    } else {
                        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(24.dp)) {
                            Text("需要相机权限才能扫描二维码", color = Color.White, fontSize = 13.sp)
                            BorderedActionButton("授予相机权限", { permissionLauncher.launch(android.Manifest.permission.CAMERA) }, tint = MTheme.accent)
                            Text("也可以在「我的 → 设置」手动输入地址与令牌。", color = Color.White.copy(alpha = 0.6f), fontSize = 11.sp, textAlign = TextAlign.Center)
                        }
                    }
                }
            }
        }
    }
}

@SuppressLint("MissingPermission")
@Composable
private fun QRScannerCamera(modifier: Modifier, onCode: (String) -> Unit) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val handled = remember { booleanArrayOf(false) }
    val reader = remember { MultiFormatReader().apply { setHints(mapOf(DecodeHintType.TRY_HARDER to true)) } }
    val decoderThread = remember { HandlerThread("qr-decode").apply { start() } }
    val decodeHandler = remember { Handler(decoderThread.looper) }
    var camera by remember { mutableStateOf<Camera?>(null) }
    var decodeBusy = remember { booleanArrayOf(false) }
    var previewSize by remember { mutableStateOf<Pair<Int, Int>?>(null) }

    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) camera?.startPreview()
            if (event == Lifecycle.Event.ON_PAUSE) camera?.stopPreview()
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            camera?.setPreviewCallback(null)
            camera?.stopPreview()
            camera?.release()
            camera = null
            decoderThread.quitSafely()
        }
    }

    AndroidView(
        modifier = modifier,
        factory = { ctx ->
            val surfaceView = SurfaceView(ctx)
            surfaceView.holder.addCallback(object : SurfaceHolder.Callback {
                override fun surfaceCreated(holder: SurfaceHolder) {
                    try {
                        val cam = Camera.open() ?: return
                        camera = cam
                        val params = cam.parameters
                        val size = params.supportedPreviewSizes.firstOrNull { it.width <= 1280 && it.width >= 640 } ?: params.supportedPreviewSizes.firstOrNull()
                        if (size != null) {
                            previewSize = size.width to size.height
                            params.setPreviewSize(size.width, size.height)
                        }
                        if (params.supportedFocusModes?.contains(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE) == true) {
                            params.focusMode = Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE
                        }
                        cam.parameters = params
                        cam.setDisplayOrientation(90)
                        cam.setPreviewDisplay(holder)
                        cam.setPreviewCallback { data, _ ->
                            val dims = previewSize
                            if (handled[0] || decodeBusy[0] || data == null || dims == null) return@setPreviewCallback
                            decodeBusy[0] = true
                            val w = dims.first
                            val h = dims.second
                            decodeHandler.post {
                                try {
                                    val found = runCatching {
                                        val copy = data.copyOf()
                                        val source = PlanarYUVLuminanceSource(copy, w, h, 0, 0, w, h, false)
                                        val rotated = source.rotateCounterClockwise()
                                        reader.decodeWithState(BinaryBitmap(HybridBinarizer(rotated))).text
                                    }.getOrNull() ?: runCatching {
                                        val copy = data.copyOf()
                                        val source = PlanarYUVLuminanceSource(copy, w, h, 0, 0, w, h, false)
                                        reader.decodeWithState(BinaryBitmap(HybridBinarizer(source))).text
                                    }.getOrNull()
                                    reader.reset()
                                    if (found != null && !handled[0]) {
                                        handled[0] = true
                                        decodeHandler.post {
                                            decodeBusy[0] = false
                                            runCatching { camera?.stopPreview() }
                                            onCode(found)
                                        }
                                    } else {
                                        decodeBusy[0] = false
                                    }
                                } catch (_: Exception) {
                                    decodeBusy[0] = false
                                }
                            }
                        }
                        cam.startPreview()
                    } catch (_: Exception) {
                        camera = null
                    }
                }
                override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {}
                override fun surfaceDestroyed(holder: SurfaceHolder) {
                    runCatching { camera?.stopPreview() }
                }
            })
            surfaceView
        }
    )
}
