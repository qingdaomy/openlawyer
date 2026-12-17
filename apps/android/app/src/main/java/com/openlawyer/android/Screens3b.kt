package com.openlawyer.android

import android.content.Context
import androidx.compose.foundation.Image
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch

// MARK: - Contracts

@Composable
fun ContractsScreen(state: AndroidState) {
    var query by remember { mutableStateOf("") }
    LaunchedEffect(Unit) { state.loadContracts() }
    val filtered = state.contractTemplates.filter {
        query.isEmpty() || it.name.contains(query, true) || it.category.contains(query, true) || it.summary.contains(query, true)
    }
    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "合同", onBack = { state.pop() })
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp)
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
                        if (query.isEmpty()) Text("搜索合同配方", color = MTheme.muted, fontSize = 12.5.sp)
                        inner()
                    }
                }
            )
        }
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            if (!state.hubConnected) {
                Column(Modifier.fillMaxWidth().mCard(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("未连接 Mac", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    Text("合同配方和远程生成需要 Mac 在线。请到设置重新连接。", color = MTheme.secondary, fontSize = 10.5.sp)
                }
            }
            filtered.forEach { template ->
                Column(
                    Modifier.fillMaxWidth().mCard().clickable { state.push(Route.ContractDetail(template)) },
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(template.name, color = MTheme.text, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                        MChip(template.category, MTheme.purple)
                    }
                    Text(template.summary, color = MTheme.secondary, fontSize = 10.5.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text("${template.sections.size} 条", color = MTheme.muted, fontSize = 8.sp, fontFamily = FontFamily.Monospace)
                        Text("${template.fields.size} 项", color = MTheme.muted, fontSize = 8.sp, fontFamily = FontFamily.Monospace)
                        Spacer(Modifier.weight(1f))
                        Text(template.source, color = MTheme.muted, fontSize = 8.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
            if (filtered.isEmpty() && state.hubConnected) {
                Box(Modifier.fillMaxWidth().height(160.dp), contentAlignment = Alignment.Center) {
                    Text("Mac 上还没有合同配方，可在知识库批量导入合同。", color = MTheme.muted, fontSize = 11.sp)
                }
            }
            Spacer(Modifier.height(20.dp))
        }
    }
}

@Composable
fun ContractDetailScreen(state: AndroidState, template: HubContractTemplate) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var instruction by remember { mutableStateOf("") }
    var clientId by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf("") }
    var showConfirm by remember { mutableStateOf(false) }
    val selectedClient = state.contacts.firstOrNull { it.id == clientId }

    fun recipeText(): String {
        var text = template.recipeText
        selectedClient?.let { client ->
            var line = "本次服务客户：${client.name}"
            if (client.company.isNotEmpty()) line += "（${client.company}）"
            if (client.email.isNotEmpty()) line += " · ${client.email}"
            text += "\n\n$line"
        }
        val extra = instruction.trim()
        if (extra.isNotEmpty()) text += "\n\n律师补充要求：\n$extra"
        return text
    }

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "合同配方", leftText = "关闭", onLeftClick = { state.pop() })
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Column(Modifier.fillMaxWidth().mCard(), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Text(template.name, color = MTheme.text, fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
                Text("${template.category} · ${template.sections.size} 条 · ${template.source}", color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                Text(template.summary, color = MTheme.secondary, fontSize = 11.sp)
            }
            Column(Modifier.fillMaxWidth().mCard(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("服务客户", color = MTheme.text, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold)
                if (state.contacts.isEmpty()) {
                    Text("还没有客户，请先在客户页添加。", color = MTheme.amber, fontSize = 10.sp)
                } else {
                    FormPicker(
                        label = null,
                        selected = selectedClient?.let { if (it.company.isEmpty()) it.name else "${it.name} · ${it.company}" } ?: "请选择客户",
                        options = state.contacts.map { if (it.company.isEmpty()) it.name else "${it.name} · ${it.company}" }
                    ) { label ->
                        clientId = state.contacts.firstOrNull { (if (it.company.isEmpty()) it.name else "${it.name} · ${it.company}") == label }?.id ?: ""
                    }
                    if (selectedClient != null) {
                        Text("合同任务和结果会记录到 ${selectedClient!!.name} 的客户时间线。", color = MTheme.muted, fontSize = 9.5.sp)
                    }
                }
            }
            Column(Modifier.fillMaxWidth().mCard(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("条款结构", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                template.sections.forEachIndexed { index, section ->
                    Row(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.Top) {
                        Text("${index + 1}", color = MTheme.accent, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(section.heading, color = MTheme.text, fontSize = 11.5.sp, fontWeight = FontWeight.Medium)
                            Text(section.guidance, color = MTheme.muted, fontSize = 10.sp)
                        }
                    }
                }
            }
            Column(Modifier.fillMaxWidth().mCard(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("交给小文的修改要求", color = MTheme.text, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold)
                BasicTextField(
                    value = instruction, onValueChange = { instruction = it },
                    textStyle = TextStyle(color = MTheme.text, fontSize = 11.sp, lineHeight = 16.sp),
                    modifier = Modifier.fillMaxWidth().height(110.dp).clip(RoundedCornerShape(8.dp)).background(MTheme.panelAlt)
                        .border(1.dp, MTheme.border, RoundedCornerShape(8.dp)).padding(8.dp),
                    decorationBox = { inner ->
                        Box {
                            if (instruction.isEmpty()) Text("补充你的具体要求…", color = MTheme.muted, fontSize = 11.sp)
                            inner()
                        }
                    }
                )
            }
            if (busy) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    CircularProgressIndicator(color = MTheme.accent, strokeWidth = 2.dp, modifier = Modifier.size(14.dp))
                    Text(status.ifEmpty { "处理中…" }, color = MTheme.accent, fontSize = 10.5.sp)
                }
            } else if (status.isNotEmpty()) {
                Text(status, color = MTheme.secondary, fontSize = 10.5.sp)
            }
            val disabled = busy || !state.hubConnected
            PrimaryActionButton(text = "交给小文生成", onClick = {
                if (!state.hubConnected) return@PrimaryActionButton
                if (selectedClient == null) { state.showToast("请先选择服务客户"); return@PrimaryActionButton }
                busy = true
                status = "已发送给小文，正在生成…"
                val text = recipeText()
                scope.launch {
                    try {
                        HubApi.send(state.hubURL, state.hubToken, text, assistantId = null, threadId = "group", contactId = selectedClient!!.id)
                        state.endAllThinking()
                        status = "小文已生成，可在群聊查看。"
                        busy = false
                        state.refreshFromHub()
                        state.selectTab(MobileTab.CHAT)
                    } catch (e: Exception) {
                        busy = false
                        status = "发送失败：${e.message ?: "未知错误"}"
                    }
                }
            }, modifier = Modifier.fillMaxWidth(), enabled = !disabled, symbol = "paperplane")
            BorderedActionButton("生成并发送给客户", {
                if (selectedClient == null) { state.showToast("请先选择服务客户") } else showConfirm = true
            }, Modifier.fillMaxWidth(), enabled = !disabled, symbol = "envelope")
            BorderedActionButton("复制配方", {
                copyToClipboard(context, template.recipeText)
                state.showToast("配方已复制")
            }, Modifier.fillMaxWidth(), enabled = !disabled, symbol = "doc.on.doc")
            Spacer(Modifier.height(20.dp))
        }
    }

    if (showConfirm && selectedClient != null) {
        val contact = selectedClient!!
        ConfirmDialog(
            title = "确认发送",
            message = if (contact.email.isEmpty()) "${contact.name} 没有邮箱，将生成 PDF 供你下载或分享。"
            else "将《${template.name}》作为 PDF 附件发送给 ${contact.name}（${contact.email}）？",
            confirmText = if (contact.email.isNotEmpty()) "确认发送" else "下载 PDF",
            onConfirm = {
                showConfirm = false
                busy = true
                status = "小文正在按配方生成合同…"
                val text = recipeText()
                scope.launch {
                    try {
                        val response = HubApi.send(state.hubURL, state.hubToken, text, assistantId = null, threadId = "group", contactId = contact.id)
                        if (contact.email.contains("@")) {
                            status = "正在通过 Mac 发送邮件…"
                            val result = HubApi.sendContract(
                                state.hubURL, state.hubToken,
                                recipient = contact.email, recipientName = contact.name,
                                title = template.name, body = response.text, reference = "",
                                subject = "《${template.name}》请查收",
                                message = "${contact.name}您好：\n\n附件为《${template.name}》，请查收。如有疑问，随时联系。\n\n${state.settings.lawyerName}",
                                contactId = contact.id
                            )
                            busy = false
                            status = if (result.ok) "已发送给 ${contact.name}" else result.message
                            state.showToast(status)
                        } else {
                            status = "正在生成 PDF…"
                            val bytes = HubApi.contractPDF(state.hubURL, state.hubToken, template.name, response.text, "", contact.id)
                            busy = false
                            status = "客户没有邮箱，PDF 已生成，可直接分享或存储。"
                            shareBytes(context, bytes, "${template.name}-${System.currentTimeMillis() / 1000}.pdf", "application/pdf")
                        }
                    } catch (e: Exception) {
                        busy = false
                        status = "生成失败：${e.message ?: "未知错误"}"
                    }
                }
            },
            onDismiss = { showConfirm = false }
        )
    }
}

// MARK: - Social metrics

private data class MetricPlatform(
    val id: String,
    val name: String,
    val symbol: String,
    val tint: Color,
    val metrics: List<String>,
)

fun platformLogoRes(platform: String): Int? = when (platform) {
    "douyin" -> R.drawable.platform_douyin
    "wechat" -> R.drawable.platform_wechat
    "xiaohongshu" -> R.drawable.platform_xiaohongshu
    "kuaishou" -> R.drawable.platform_kuaishou
    else -> null
}

@Composable
fun PlatformLogo(platform: String, size: Int = 20) {
    val res = platformLogoRes(platform)
    if (res != null) {
        Image(
            painter = painterResource(res), contentDescription = null,
            contentScale = ContentScale.Fit,
            modifier = Modifier.size(size.dp).clip(RoundedCornerShape((size * 0.22f).dp))
        )
    } else {
        SymbolIcon("play.rectangle", MTheme.secondary, size.dp)
    }
}

@Composable
fun SocialMetricsScreen(state: AndroidState) {
    var selected by remember { mutableStateOf("douyin") }
    val platformsMeta = listOf(
        MetricPlatform("douyin", "抖音", "music.note", MTheme.green, listOf("播放", "评论", "点赞", "收藏", "分享")),
        MetricPlatform("wechat", "视频号", "play.rectangle", MTheme.green, listOf("播放", "推荐", "评论", "点赞", "转发")),
        MetricPlatform("xiaohongshu", "小红书", "book.closed", MTheme.red, listOf("曝光", "阅读", "点赞", "收藏", "评论")),
        MetricPlatform("kuaishou", "快手", "bolt", MTheme.amber, listOf("播放", "点赞", "评论", "分享", "粉丝")),
    )
    val current = platformsMeta.firstOrNull { it.id == selected } ?: platformsMeta[0]
    val payload = state.socialMetrics
    val snapshot = payload?.byPlatform?.get(selected) ?: if (selected == "douyin") payload?.latest else null
    val platforms = payload?.platforms ?: emptyList()
    val bound = platforms.any { it.platform == selected }
    val session = payload?.sessions?.firstOrNull { it.platform == selected }
    val loggedIn = session?.loggedIn ?: bound
    val totalPlays = snapshot?.items?.sumOf { it.stats.playCount } ?: 0
    val totalComments = snapshot?.items?.sumOf { it.stats.commentCount } ?: 0
    val totalLikes = snapshot?.items?.sumOf { it.stats.diggCount } ?: 0

    LaunchedEffect(Unit) { state.loadMetrics() }

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "新媒体数据", onBack = { state.pop() })
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(
                Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                platformsMeta.forEach { platform ->
                    val isSelected = selected == platform.id
                    Row(
                        Modifier.clip(CircleShape)
                            .background(if (isSelected) platform.tint.copy(alpha = 0.16f) else MTheme.panel)
                            .border(1.dp, if (isSelected) platform.tint.copy(alpha = 0.45f) else MTheme.border, CircleShape)
                            .clickable { selected = platform.id }
                            .padding(horizontal = 10.dp, vertical = 7.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)
                    ) {
                        PlatformLogo(platform.id, 18)
                        Text(platform.name, color = if (isSelected) MTheme.text else MTheme.secondary, fontSize = 11.sp, fontWeight = FontWeight.Medium)
                    }
                }
            }

            if (selected == "douyin" || snapshot != null) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(9.dp)) {
                    MStat("$totalPlays", "播放", "play.rectangle", MTheme.accent, Modifier.weight(1f))
                    MStat("$totalComments", "评论", "bubble", MTheme.teal, Modifier.weight(1f))
                    MStat("$totalLikes", "点赞", "heart", MTheme.red, Modifier.weight(1f))
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("${current.name}作品", color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                    if (snapshot != null) {
                        Text(OLDateFormat.time(snapshot.ts), color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace, modifier = Modifier.padding(start = 6.dp))
                    }
                }
                if (snapshot != null && snapshot.items.isNotEmpty()) {
                    snapshot.items.forEach { item ->
                        Column(Modifier.fillMaxWidth().mCard(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(item.desc.ifEmpty { item.awemeId }, color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.Medium, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            if (item.createTime > 0) {
                                Text(OLDateFormat.dateTime(item.createTime), color = MTheme.muted, fontSize = 8.sp, fontFamily = FontFamily.Monospace)
                            }
                            Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                MetricValue("播放", item.stats.playCount)
                                MetricValue("评论", item.stats.commentCount)
                                MetricValue("点赞", item.stats.diggCount)
                                MetricValue("收藏", item.stats.collectCount)
                                MetricValue("分享", item.stats.shareCount)
                            }
                        }
                    }
                } else {
                    Box(Modifier.fillMaxWidth().height(120.dp).mCard(), contentAlignment = Alignment.Center) {
                        Text("还没有采集到${current.name}数据。Mac 每小时采集一次，稍后下拉刷新。", color = MTheme.muted, fontSize = 11.sp)
                    }
                }
            } else {
                val statusSubtitle = when {
                    !state.hubConnected -> "未连接 Mac · 无法同步登录状态"
                    session == null -> "等待 Mac 完成登录检测"
                    session.loggedIn -> "已登录 · 发布已接入"
                    session.reason == "browser_unavailable" -> "浏览器未启动"
                    session.reason == "creator_ui_not_ready" -> "创作者页面未就绪"
                    else -> "登录已失效"
                }
                val emptyDataText = when {
                    !state.hubConnected -> "未连接 Mac，暂时无法读取账号状态。"
                    session == null -> "等待 Mac 完成登录检测。"
                    session.loggedIn -> "账号已登录，当前还没有采集到数据。"
                    session.reason == "browser_unavailable" -> "Mac 上的浏览器未启动。"
                    else -> "账号未登录，当前没有数据。"
                }
                Row(
                    Modifier.fillMaxWidth().mCard(),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Box(Modifier.size(44.dp).clip(CircleShape).background(current.tint.copy(alpha = 0.13f)), contentAlignment = Alignment.Center) {
                        SymbolIcon(current.symbol, current.tint, 19.dp)
                    }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(current.name, color = MTheme.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                        Text(statusSubtitle, color = if (loggedIn) MTheme.green else MTheme.amber, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                    }
                    MCapsuleLabel(if (loggedIn) "已登录" else "待检测", if (bound) MTheme.amber else MTheme.accent)
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    CapabilityCard("发布", if (loggedIn) "已登录 · 可发布" else "待登录", if (loggedIn) MTheme.green else MTheme.amber, Modifier.weight(1f))
                    CapabilityCard("数据", if (loggedIn) "待采集" else "待接入", if (loggedIn) MTheme.amber else MTheme.muted, Modifier.weight(1f))
                }
                Column(Modifier.fillMaxWidth().mCard(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("数据指标", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    current.metrics.chunked(2).forEach { row ->
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            row.forEach { label ->
                                Row(
                                    Modifier.weight(1f).clip(RoundedCornerShape(7.dp)).background(MTheme.panelAlt).padding(horizontal = 8.dp, vertical = 8.dp),
                                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)
                                ) {
                                    Box(Modifier.size(5.dp).clip(CircleShape).background(current.tint))
                                    Text(label, color = MTheme.secondary, fontSize = 10.5.sp, modifier = Modifier.weight(1f))
                                    Text("--", color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                                }
                            }
                            if (row.size < 2) Spacer(Modifier.weight(1f))
                        }
                    }
                }
                Text(emptyDataText, color = if (loggedIn) MTheme.secondary else MTheme.amber, fontSize = 10.5.sp, modifier = Modifier.fillMaxWidth().mCard(padding = 12.dp))
                Text("没有数据时显示 --。", color = MTheme.muted, fontSize = 9.5.sp)
            }
            Spacer(Modifier.height(20.dp))
        }
    }
}

@Composable
private fun MetricValue(label: String, value: Int) {
    Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
        Text("$value", color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        Text(label, color = MTheme.muted, fontSize = 8.sp, fontFamily = FontFamily.Monospace)
    }
}

@Composable
private fun CapabilityCard(label: String, value: String, tint: Color, modifier: Modifier = Modifier) {
    Row(
        modifier.clip(RoundedCornerShape(7.dp)).background(MTheme.panel).padding(horizontal = 9.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Text(label, color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
        Text(value, color = tint, fontSize = 10.sp, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}
