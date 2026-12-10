package com.openlawyer.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Email
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Star
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch

// MARK: - Palette

object OL {
    val Bg = Color(0xFF0C0D10)
    val Sidebar = Color(0xFF101216)
    val Panel = Color(0xFF15181E)
    val PanelAlt = Color(0xFF1A1E26)
    val Border = Color(0xFF242A34)
    val Text = Color(0xFFE7EAF0)
    val Secondary = Color(0xFF8D95A5)
    val Muted = Color(0xFF5C6474)
    val Accent = Color(0xFF8B9DFF)
    val Green = Color(0xFF6FD39A)
    val Amber = Color(0xFFE3B341)
    val Red = Color(0xFFF0736A)
    val Purple = Color(0xFFB49BFF)
}

// MARK: - Models

data class Assistant(
    val id: String,
    val name: String,
    val role: String,
    val tagline: String,
    val trust: String = "协助",
    val accent: Color
)

data class Contact(
    val id: String,
    val name: String,
    val company: String,
    val tags: String,
    val source: String
)

data class Approval(
    val id: String,
    val title: String,
    val detail: String,
    val kind: String
)

data class BriefSection(val title: String, val body: String, val accent: Color)

data class Msg(val id: String, val fromUser: Boolean, val author: String, val text: String)

private val demoAssistants = listOf(
    Assistant("chief", "小律", "总控 · Chief of Staff", "接指令 · 分派 · 汇总", accent = OL.Accent),
    Assistant("content", "小媒", "内容 · Content", "选题 · 文案 · 成片 · 发布", accent = OL.Amber),
    Assistant("client", "小客", "客户 · CRM", "名片 · 线索 · 跟进 · 交付", accent = OL.Green),
    Assistant("document", "小文", "文书 · Documents", "风格 · 配方 · 出稿 · 校验", accent = OL.Purple),
    Assistant("schedule", "小程", "日程 · Scheduling", "预约 · 提醒 · 晨报", accent = Color(0xFF5FC8C2)),
    Assistant("intel", "小讯", "资讯 · Intelligence", "新规 · 案例 · 行业热度", accent = OL.Red)
)

private val demoContacts = listOf(
    Contact("1", "张伟", "杭州某科技有限公司", "劳动纠纷, 仲裁, 重点客户", "电子名片扫码"),
    Contact("2", "李娜", "个人客户", "婚姻家事, 咨询", "抖音内容"),
    Contact("3", "陈建国", "陈氏餐饮管理有限公司", "合同纠纷, 餐饮, 年度顾问", "转介绍")
)

private val demoApprovals = listOf(
    Approval("a1", "发送邮件：劳动仲裁材料", "收件人 张伟 · 附件 2 份 · 使用「律师函 · 催收」配方生成", "email"),
    Approval("a2", "发布今日视频：调岗降薪，员工能拒绝吗", "图文 + TTS 成片 · 已通过合规检查 · 建议 12:30 发布", "publish"),
    Approval("a3", "客户跟进：李娜 3 天未回复", "建议发送一条面谈邀约，附预约链接", "message")
)

private val demoBrief = listOf(
    BriefSection("今日日程", "09:30  客户面谈 · 张伟（劳动仲裁）\n14:00  合同审查 · 陈氏餐饮\n16:30  内容选题确认\n18:30  日终总结", Color(0xFF5FC8C2)),
    BriefSection("客户与线索", "客户 3 位 · 知识文档 2 份 · 交付配方 3 个\n最近：陈建国 · 李娜 · 张伟\n本周新增线索 2 条，其中 1 条来自抖音内容。", OL.Green),
    BriefSection("资讯简报", "· 最高法发布劳动争议司法解释（二）答记者问\n· 某地法院：外卖骑手劳动关系认定案一审宣判\n· 市场监管总局就直播带货新规征求意见", OL.Red),
    BriefSection("今日内容", "选题：待确认（3 个候选）\n文案：10:00 生成\n成片：12:00 待审\n发布：确认后 12:30 定时", OL.Accent),
    BriefSection("目标进度", "本月获客 4 / 10 · 涨粉 120 / 500 · 发布 9 / 20\n内容带来扫码 6 次，留资 3 条，转化咨询 2 次。", OL.Purple)
)

private fun accentFor(roleKey: String): Color = when (roleKey) {
    "chief" -> OL.Accent
    "content" -> OL.Amber
    "client" -> OL.Green
    "document" -> OL.Purple
    "schedule" -> Color(0xFF5FC8C2)
    "intel" -> OL.Red
    else -> OL.Secondary
}

private fun roleLabel(roleKey: String): String = when (roleKey) {
    "chief" -> "总控 · Chief of Staff"
    "content" -> "内容 · Content"
    "client" -> "客户 · CRM"
    "document" -> "文书 · Documents"
    "schedule" -> "日程 · Scheduling"
    "intel" -> "资讯 · Intelligence"
    else -> roleKey
}

// MARK: - Activity

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            OpenLawyerTheme {
                App()
            }
        }
    }
}

@Composable
private fun OpenLawyerTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = OL.Accent,
            onPrimary = Color(0xFF0B0D12),
            background = OL.Bg,
            onBackground = OL.Text,
            surface = OL.Panel,
            onSurface = OL.Text,
            surfaceVariant = OL.PanelAlt,
            onSurfaceVariant = OL.Secondary
        ),
        content = content
    )
}

// MARK: - App shell

@Composable
private fun App() {
    var tab by remember { mutableIntStateOf(0) }
    var hubConnected by remember { mutableStateOf(false) }
    var hubURL by remember { mutableStateOf("") }
    var hubToken by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    val assistants = remember { mutableStateListOf<Assistant>().apply { addAll(demoAssistants) } }
    val contacts = remember { mutableStateListOf<Contact>().apply { addAll(demoContacts) } }
    val approvals = remember { mutableStateListOf<Approval>().apply { addAll(demoApprovals) } }
    val messages = remember {
        mutableStateListOf(
            Msg(
                "m0", false, "小律",
                "早上好。我是小律，你的总控助理。\n\n今天有 3 件事等你确认：劳动仲裁材料发送、今日视频发布、李娜的跟进消息。\n\n你可以直接告诉我：「把张总的材料发过去」「今天讲调岗降薪」「约李娜周四面谈」。"
            )
        )
    }

    Scaffold(
        containerColor = OL.Bg,
        bottomBar = {
            NavigationBar(containerColor = OL.Sidebar, tonalElevation = 0.dp) {
                NavigationBarItem(
                    selected = tab == 0,
                    onClick = { tab = 0 },
                    icon = { Icon(Icons.Filled.Home, contentDescription = null) },
                    label = { Text("工作台", fontSize = 10.sp) },
                    colors = navColors()
                )
                NavigationBarItem(
                    selected = tab == 1,
                    onClick = { tab = 1 },
                    icon = { Icon(Icons.Filled.Person, contentDescription = null) },
                    label = { Text("团队", fontSize = 10.sp) },
                    colors = navColors()
                )
                NavigationBarItem(
                    selected = tab == 2,
                    onClick = { tab = 2 },
                    icon = { Icon(Icons.Filled.Email, contentDescription = null) },
                    label = { Text("对话", fontSize = 10.sp) },
                    colors = navColors()
                )
                NavigationBarItem(
                    selected = tab == 3,
                    onClick = { tab = 3 },
                    icon = { Icon(Icons.Filled.Star, contentDescription = null) },
                    label = { Text("客户", fontSize = 10.sp) },
                    colors = navColors()
                )
                NavigationBarItem(
                    selected = tab == 4,
                    onClick = { tab = 4 },
                    icon = { Icon(Icons.Filled.Settings, contentDescription = null) },
                    label = { Text("设置", fontSize = 10.sp) },
                    colors = navColors()
                )
            }
        }
    ) { padding ->
        Box(
            Modifier
                .padding(padding)
                .fillMaxSize()
                .background(OL.Bg)
        ) {
            when (tab) {
                0 -> Dashboard(approvals) { id, status ->
                    approvals.removeAll { it.id == id }
                    if (hubConnected) {
                        scope.launch { runCatching { HubApi.decide(hubURL, hubToken, id, status) } }
                    }
                }
                1 -> Team(assistants)
                2 -> Chat(messages, hubConnected, hubURL, hubToken)
                3 -> Clients(contacts)
                else -> Settings { url, token, data ->
                    hubURL = url
                    hubToken = token
                    hubConnected = true
                    assistants.clear()
                    data.assistants.forEach {
                        assistants.add(
                            Assistant(
                                it.id, it.name, roleLabel(it.roleKey), it.tagline,
                                if (it.trustLevel == "auto") "自动" else "协助",
                                accentFor(it.roleKey)
                            )
                        )
                    }
                    contacts.clear()
                    data.contacts.forEach { contacts.add(Contact(it.id, it.name, it.company, it.tags, it.source)) }
                    approvals.clear()
                    data.approvals.forEach { approvals.add(Approval(it.id, it.title, it.detail, it.kind)) }
                    messages.clear()
                    data.messages.forEach { message ->
                        val name = assistants.firstOrNull { it.id == message.assistantId }?.name ?: "小律"
                        messages.add(
                            Msg(
                                message.id,
                                message.role == "user",
                                if (message.role == "user") "你" else name,
                                message.text
                            )
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun navColors() = NavigationBarItemDefaults.colors(
    selectedIconColor = OL.Accent,
    selectedTextColor = OL.Accent,
    indicatorColor = OL.Accent.copy(alpha = 0.14f),
    unselectedIconColor = OL.Muted,
    unselectedTextColor = OL.Muted
)

// MARK: - Dashboard

@Composable
private fun Dashboard(approvals: List<Approval>, onDecide: (String, String) -> Unit) {
    LazyColumn(
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            Column {
                Text("12 月 10 日 星期四", color = OL.Muted, fontSize = 10.sp)
                Text("早上好，律师", color = OL.Text, fontSize = 24.sp, fontWeight = FontWeight.SemiBold)
                Text("今天有 ${approvals.size} 件事等你确认", color = OL.Secondary, fontSize = 12.sp)
            }
        }

        item {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Stat("${approvals.size}", "待你审批", OL.Amber, Modifier.weight(1f))
                Stat("3", "客户", OL.Green, Modifier.weight(1f))
            }
        }

        item {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Stat("6", "助理", OL.Accent, Modifier.weight(1f))
                Stat("5", "资讯上限", OL.Red, Modifier.weight(1f))
            }
        }

        items(demoBrief) { section ->
            Box(
                Modifier
                    .fillMaxWidth()
                    .background(OL.Panel, RoundedCornerShape(14.dp))
                    .border(1.dp, OL.Border, RoundedCornerShape(14.dp))
                    .padding(14.dp)
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            Modifier
                                .size(5.dp)
                                .background(section.accent, CircleShape)
                        )
                        Spacer(Modifier.width(6.dp))
                        Text(section.title, color = OL.Text, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                    }
                    Text(section.body, color = OL.Secondary, fontSize = 12.sp, lineHeight = 19.sp)
                }
            }
        }

        item {
            Text("待你审批", color = OL.Text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
        }

        items(approvals, key = { it.id }) { approval ->
            Box(
                Modifier
                    .fillMaxWidth()
                    .background(OL.Panel, RoundedCornerShape(14.dp))
                    .border(1.dp, OL.Border, RoundedCornerShape(14.dp))
                    .padding(12.dp)
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(approval.title, color = OL.Text, fontSize = 12.5.sp, fontWeight = FontWeight.Medium)
                    Text(approval.detail, color = OL.Secondary, fontSize = 11.sp, lineHeight = 17.sp)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.align(Alignment.End)) {
                        TextButton(onClick = { onDecide(approval.id, "rejected") }) {
                            Text("驳回", color = OL.Red, fontSize = 11.sp)
                        }
                        Button(
                            onClick = { onDecide(approval.id, "approved") },
                            colors = ButtonDefaults.buttonColors(containerColor = OL.Accent, contentColor = OL.Bg),
                            shape = RoundedCornerShape(8.dp),
                            contentPadding = PaddingValues(horizontal = 12.dp, vertical = 5.dp)
                        ) {
                            Text("批准", fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Stat(value: String, label: String, accent: Color, modifier: Modifier = Modifier) {
    Column(
        modifier
            .background(OL.Panel, RoundedCornerShape(14.dp))
            .border(1.dp, OL.Border, RoundedCornerShape(14.dp))
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Text(value, color = OL.Text, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
        Text(label, color = OL.Secondary, fontSize = 10.sp)
        Box(Modifier.fillMaxWidth().height(2.dp).background(accent.copy(alpha = 0.5f), RoundedCornerShape(1.dp)))
    }
}

// MARK: - Team

@Composable
private fun Team(assistants: MutableList<Assistant>) {
    LazyColumn(
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            Column {
                Text("你的助理团队", color = OL.Text, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
                Text("可改名，但能力与权限不变", color = OL.Secondary, fontSize = 11.sp)
            }
        }

        items(assistants, key = { it.id }) { assistant ->
            val index = assistants.indexOfFirst { it.id == assistant.id }
            Box(
                Modifier
                    .fillMaxWidth()
                    .background(OL.Panel, RoundedCornerShape(14.dp))
                    .border(1.dp, OL.Border, RoundedCornerShape(14.dp))
                    .padding(14.dp)
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            Modifier
                                .size(34.dp)
                                .background(assistant.accent.copy(alpha = 0.16f), RoundedCornerShape(10.dp)),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(assistant.name.take(1), color = assistant.accent, fontWeight = FontWeight.Bold)
                        }
                        Spacer(Modifier.width(10.dp))
                        Column {
                            Text(assistant.name, color = OL.Text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                            Text(assistant.role, color = OL.Muted, fontSize = 9.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                    }

                    Text(assistant.tagline, color = OL.Secondary, fontSize = 11.sp)

                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        listOf("协助", "自动").forEach { label ->
                            FilterChip(
                                selected = assistant.trust == label,
                                onClick = {
                                    if (index >= 0) assistants[index] = assistants[index].copy(trust = label)
                                },
                                label = { Text(label, fontSize = 10.sp) },
                                colors = FilterChipDefaults.filterChipColors(
                                    selectedContainerColor = OL.Accent.copy(alpha = 0.16f),
                                    selectedLabelColor = OL.Accent
                                )
                            )
                        }
                    }
                }
            }
        }

        item {
            Box(
                Modifier
                    .fillMaxWidth()
                    .background(OL.Panel, RoundedCornerShape(14.dp))
                    .border(1.dp, OL.Border, RoundedCornerShape(14.dp))
                    .padding(12.dp)
            ) {
                Text(
                    "出庭、签字、最终法律意见、利益冲突判断，永远由你本人完成。",
                    color = OL.Muted,
                    fontSize = 10.sp,
                    lineHeight = 16.sp
                )
            }
        }
    }
}

// MARK: - Chat

@Composable
private fun Chat(messages: MutableList<Msg>, connected: Boolean, hubURL: String, hubToken: String) {
    var input by remember { mutableStateOf("") }
    var sending by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    Column(
        Modifier
            .fillMaxSize()
            .imePadding()
    ) {
        LazyColumn(
            modifier = Modifier.weight(1f),
            contentPadding = PaddingValues(14.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            items(messages, key = { it.id }) { message ->
                if (message.fromUser) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                        Text(
                            message.text,
                            color = OL.Text,
                            fontSize = 12.5.sp,
                            lineHeight = 18.sp,
                            modifier = Modifier
                                .background(OL.Accent.copy(alpha = 0.17f), RoundedCornerShape(12.dp))
                                .padding(horizontal = 12.dp, vertical = 8.dp)
                        )
                    }
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(message.author, color = OL.Secondary, fontSize = 10.sp, fontWeight = FontWeight.SemiBold)
                        Text(
                            message.text,
                            color = OL.Text,
                            fontSize = 12.5.sp,
                            lineHeight = 20.sp,
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(OL.Panel, RoundedCornerShape(12.dp))
                                .border(1.dp, OL.Border, RoundedCornerShape(12.dp))
                                .padding(horizontal = 12.dp, vertical = 9.dp)
                        )
                    }
                }
            }
        }

        Row(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            TextField(
                value = input,
                onValueChange = { input = it },
                placeholder = { Text("告诉助理你要做什么…", color = OL.Muted, fontSize = 12.sp) },
                modifier = Modifier.weight(1f),
                shape = RoundedCornerShape(12.dp),
                colors = TextFieldDefaults.colors(
                    focusedContainerColor = OL.Panel,
                    unfocusedContainerColor = OL.Panel,
                    focusedIndicatorColor = Color.Transparent,
                    unfocusedIndicatorColor = Color.Transparent,
                    cursorColor = OL.Accent,
                    focusedTextColor = OL.Text,
                    unfocusedTextColor = OL.Text
                )
            )
            Button(
                onClick = {
                    val text = input.trim()
                    if (text.isEmpty() || sending) return@Button
                    messages.add(Msg("u${System.currentTimeMillis()}", true, "你", text))
                    input = ""
                    if (connected) {
                        sending = true
                        scope.launch {
                            try {
                                val reply = HubApi.send(hubURL, hubToken, text)
                                messages.add(Msg(reply.messageId, false, "助理", reply.text))
                            } catch (error: Exception) {
                                messages.add(
                                    Msg(
                                        "e${System.currentTimeMillis()}", false, "系统",
                                        "发送失败：${error.message}"
                                    )
                                )
                            } finally {
                                sending = false
                            }
                        }
                    } else {
                        messages.add(Msg("a${System.currentTimeMillis()}", false, "小律", replyFor(text)))
                    }
                },
                colors = ButtonDefaults.buttonColors(containerColor = OL.Accent, contentColor = OL.Bg),
                shape = CircleShape,
                contentPadding = PaddingValues(0.dp),
                modifier = Modifier.size(42.dp)
            ) {
                Text("↑", fontSize = 16.sp, fontWeight = FontWeight.Bold)
            }
        }
    }
}

private fun replyFor(text: String): String = when {
    text.contains("选题") || text.contains("视频") || text.contains("抖音") ->
        "我按你的执业方向筛了 3 个选题：\n\n1. 公司调岗降薪，员工能不能拒绝？\n2. 离职时公司扣着年终奖，合法吗？\n3. 竞业限制补偿金低于标准，协议还有效吗？\n\n你选一个，我 10 分钟内出口播稿与分镜。"
    text.contains("客户") || text.contains("跟进") ->
        "当前客户 3 位：张伟、李娜、陈建国。\n\n建议先处理张伟的劳动仲裁材料，邮件草稿已生成；李娜 3 天未回复，可以发一条面谈邀约。"
    text.contains("文书") || text.contains("合同") || text.contains("律师函") ->
        "可用的交付配方：律师函 · 催收、合同审查意见、法律意见书 · 劳动用工。\n\n告诉我「给谁、什么事、什么诉求」，我按对应配方出稿。"
    else ->
        "我理解你的意思是「${text.take(30)}」。\n\n我可以把它拆成三步：1）对应助理出草稿；2）给你预览与风险提示；3）你确认后执行。\n\n先处理哪一件？"
}

// MARK: - Clients

@Composable
private fun Clients(contacts: MutableList<Contact>) {
    var showAdd by remember { mutableStateOf(false) }
    var name by remember { mutableStateOf("") }
    var company by remember { mutableStateOf("") }
    var tags by remember { mutableStateOf("") }

    LazyColumn(
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        item {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("客户", color = OL.Text, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
                    Text("共享时间线 · 标签复用 · 扫码来源可追溯", color = OL.Secondary, fontSize = 11.sp)
                }
                Button(
                    onClick = { showAdd = true },
                    colors = ButtonDefaults.buttonColors(containerColor = OL.Accent, contentColor = OL.Bg),
                    shape = RoundedCornerShape(9.dp),
                    contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp)
                ) {
                    Text("新增", fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }

        items(contacts, key = { it.id }) { contact ->
            Box(
                Modifier
                    .fillMaxWidth()
                    .background(OL.Panel, RoundedCornerShape(12.dp))
                    .border(1.dp, OL.Border, RoundedCornerShape(12.dp))
                    .padding(12.dp)
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(contact.name, color = OL.Text, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                        Spacer(Modifier.width(8.dp))
                        Text(contact.company, color = OL.Secondary, fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Text(contact.tags, color = OL.Accent, fontSize = 10.sp)
                    Text("来源：${contact.source}", color = OL.Muted, fontSize = 9.sp)
                }
            }
        }
    }

    if (showAdd) {
        AlertDialog(
            onDismissRequest = { showAdd = false },
            containerColor = OL.Panel,
            title = { Text("新增客户", color = OL.Text) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    TextField(value = name, onValueChange = { name = it }, label = { Text("姓名") })
                    TextField(value = company, onValueChange = { company = it }, label = { Text("公司") })
                    TextField(value = tags, onValueChange = { tags = it }, label = { Text("标签，逗号分隔") })
                }
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        if (name.isNotBlank()) {
                            contacts.add(
                                Contact(
                                    id = System.currentTimeMillis().toString(),
                                    name = name,
                                    company = company,
                                    tags = tags,
                                    source = "手动录入"
                                )
                            )
                        }
                        name = ""; company = ""; tags = ""
                        showAdd = false
                    }
                ) { Text("保存", color = OL.Accent) }
            },
            dismissButton = {
                TextButton(onClick = { showAdd = false }) { Text("取消", color = OL.Secondary) }
            }
        )
    }
}

// MARK: - Settings

@Composable
private fun Settings(onBootstrap: (String, String, BootstrapDto) -> Unit) {
    val scope = rememberCoroutineScope()
    var hubURL by remember { mutableStateOf("") }
    var hubToken by remember { mutableStateOf("") }
    var hubStatus by remember { mutableStateOf("未连接") }
    var connecting by remember { mutableStateOf(false) }
    var lawyerName by remember { mutableStateOf("律师") }
    var autoPublish by remember { mutableStateOf(true) }
    var dailyIntel by remember { mutableIntStateOf(5) }

    LazyColumn(
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            Column {
                Text("设置", color = OL.Text, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
                Text("模型、自动化与数据都留在本机", color = OL.Secondary, fontSize = 11.sp)
            }
        }

        item {
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(OL.Panel, RoundedCornerShape(14.dp))
                    .border(1.dp, OL.Border, RoundedCornerShape(14.dp))
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Text("个人资料", color = OL.Text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                TextField(value = lawyerName, onValueChange = { lawyerName = it }, label = { Text("称呼") })
            }
        }

        item {
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(OL.Panel, RoundedCornerShape(14.dp))
                    .border(1.dp, OL.Border, RoundedCornerShape(14.dp))
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text("连接 Hub", color = OL.Text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                TextField(value = hubURL, onValueChange = { hubURL = it }, label = { Text("Hub 地址") }, singleLine = true)
                TextField(value = hubToken, onValueChange = { hubToken = it }, label = { Text("配对令牌") }, singleLine = true)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Button(
                        onClick = {
                            if (hubURL.isBlank() || hubToken.isBlank()) {
                                hubStatus = "请填写地址与令牌"
                                return@Button
                            }
                            connecting = true
                            hubStatus = "连接中…"
                            scope.launch {
                                try {
                                    val data = HubApi.bootstrap(hubURL.trim(), hubToken.trim())
                                    onBootstrap(hubURL.trim(), hubToken.trim(), data)
                                    hubStatus = "已连接 · ${data.assistants.size} 位助理"
                                } catch (error: Exception) {
                                    hubStatus = "失败：${error.message}"
                                } finally {
                                    connecting = false
                                }
                            }
                        },
                        enabled = !connecting,
                        colors = ButtonDefaults.buttonColors(containerColor = OL.Accent, contentColor = OL.Bg),
                        shape = RoundedCornerShape(8.dp)
                    ) {
                        Text(if (connecting) "连接中…" else "连接", fontSize = 11.sp)
                    }
                    Spacer(Modifier.width(10.dp))
                    Text(hubStatus, color = OL.Muted, fontSize = 10.sp)
                }
                Text("在 Mac 的设置 → Hub 服务里查看地址与令牌。手机与 Mac 需在同一 Tailscale 网络或局域网。", color = OL.Muted, fontSize = 10.sp)
            }
        }

        item {
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(OL.Panel, RoundedCornerShape(14.dp))
                    .border(1.dp, OL.Border, RoundedCornerShape(14.dp))
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text("自动化", color = OL.Text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("新媒体发布通道", color = OL.Text, fontSize = 12.sp)
                        Text("默认打开 · 后端自动选择，不需要你关心", color = OL.Muted, fontSize = 10.sp)
                    }
                    Switch(
                        checked = autoPublish,
                        onCheckedChange = { autoPublish = it },
                        colors = SwitchDefaults.colors(checkedTrackColor = OL.Accent)
                    )
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("每日资讯上限", color = OL.Text, fontSize = 12.sp, modifier = Modifier.weight(1f))
                    TextButton(onClick = { if (dailyIntel > 1) dailyIntel-- }) { Text("−", color = OL.Accent) }
                    Text("$dailyIntel", color = OL.Text, fontSize = 12.sp)
                    TextButton(onClick = { if (dailyIntel < 20) dailyIntel++ }) { Text("+", color = OL.Accent) }
                }
                Text("发送、发布、交付始终需要你确认。", color = OL.Muted, fontSize = 10.sp)
            }
        }

        item {
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(OL.Panel, RoundedCornerShape(14.dp))
                    .border(1.dp, OL.Border, RoundedCornerShape(14.dp))
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(5.dp)
            ) {
                Text("数据", color = OL.Text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                Text("本地优先 · 数据保存在本机", color = OL.Secondary, fontSize = 11.sp)
                Text("当前为 v0.1 演示数据；与 Hub 同步将在后续版本接入。", color = OL.Muted, fontSize = 10.sp)
            }
        }

        item {
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(OL.Panel, RoundedCornerShape(14.dp))
                    .border(1.dp, OL.Border, RoundedCornerShape(14.dp))
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(5.dp)
            ) {
                Text("关于", color = OL.Text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                Text("OpenLawyer v0.1.0 · Apache-2.0", color = OL.Secondary, fontSize = 11.sp)
                Text("总控、内容、客户、文书、日程、资讯六位助理。", color = OL.Muted, fontSize = 10.sp)
            }
        }
    }
}
