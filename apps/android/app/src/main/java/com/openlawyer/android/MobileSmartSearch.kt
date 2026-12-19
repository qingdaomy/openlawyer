package com.openlawyer.android

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private data class AndroidSmartRoute(val kind: String, val title: String, val target: String? = null)

private fun androidSmartRoute(raw: String, contentName: String = "内容助理"): AndroidSmartRoute? {
    val text = raw.trim()
    if (text.isEmpty()) return null
    if (text.startsWith("@")) return AndroidSmartRoute("chat", "指定助理对话")
    if (text.startsWith("/")) return AndroidSmartRoute("knowledge", "技能与专家", "skills")
    if (listOf("证据阅卷", "阅卷", "卷宗", "证据清单", "质证", "诉讼可视化", "证据材料", "整理证据", "时间轴", "案卷", "证据目录", "证据分析").any { text.contains(it) }) {
        return AndroidSmartRoute("evidence", "证据阅卷")
    }
    if (listOf("裁判文书", "案例检索", "类案", "判例", "类似案例", "类似判决", "查案例", "找案例", "查找案例", "相关案例", "裁判口径", "量刑", "案号").any { text.contains(it) } ||
        (text.contains("案例") && listOf("查", "找", "搜", "检索", "有没有", "判决", "法院", "近两年", "近一年", "山东", "北京", "上海").any { text.contains(it) })) {
        return AndroidSmartRoute("case", "案例检索 · 裁判文书网")
    }
    if (listOf("起诉状", "答辩状", "辩护词", "代理词", "律师函", "法律意见书", "意见书", "审查合同", "合同审查", "修改合同", "合同风险", "起草", "撰写", "写一份", "写个", "法律文书", "文书起草", "法律依据", "条款审查").any { text.contains(it) }) {
        return AndroidSmartRoute("document", "小文 · 文书起草与审查")
    }
    if (listOf("合同模板", "合同起草", "模板库").any { text.contains(it) } || (text.contains("合同") && text.length <= 12)) {
        return AndroidSmartRoute("document", "小文 · 合同起草")
    }
    if (listOf("法条", "法规", "条文", "司法解释", "什么规定", "怎么规定", "如何规定", "法律规定", "现行有效").any { text.contains(it) }) {
        return AndroidSmartRoute("law", "法规检索 · 离线法规库", "laws")
    }
    if (listOf("选题", "文案", "口播", "短视频", "成片", "抖音", "视频号", "小红书", "快手", "多平台发布", "新媒体", "评论", "配图", "封面", "海报", "ppt", "PPT", "h5", "H5", "视频").any { text.contains(it) }) {
        return AndroidSmartRoute("content", "$contentName · 内容制作")
    }
    if (listOf("日程", "日历", "开庭", "预约", "面谈", "开会", "期限", "排期", "提醒", "安排时间", "今天有什么安排", "明天有什么安排").any { text.contains(it) }) {
        return AndroidSmartRoute("calendar", "日历与日程")
    }
    if (listOf("客户", "联系人", "线索", "跟进", "维护", "回访", "待维护", "客户资料", "客户方案").any { text.contains(it) }) {
        return AndroidSmartRoute("clients", "客户与事项")
    }
    if (listOf("交付物", "下载", "查看交付").any { text.contains(it) }) {
        return AndroidSmartRoute("deliverables", "交付物")
    }
    if (listOf("技能库", "专家库", "知识中心", "知识库", "常用技能", "专家工作流").any { text.contains(it) }) {
        val target = when {
            text.contains("专家") -> "experts"
            else -> "skills"
        }
        return AndroidSmartRoute("knowledge", "知识中心", target)
    }
    val legalWords = listOf(
        "法律", "律师", "案件", "当事人", "法院", "仲裁", "刑事", "民事", "行政",
        "赔偿", "纠纷", "责任", "起诉", "应诉", "执行", "破产", "合规", "股权",
        "劳动", "婚姻", "继承", "离婚", "交通事故", "知识产权", "诉讼", "辩护",
        "量刑", "法条", "合同", "证据", "期限", "保全", "调解", "再审", "上诉",
        "工伤", "欠款", "借贷", "担保", "违约", "侵权", "物业", "租赁", "遗嘱"
    )
    if (legalWords.any { text.contains(it) }) {
        return AndroidSmartRoute("chat", "小律 · 综合法律事务")
    }
    return AndroidSmartRoute("general", "通用对话")
}

private fun cleanedLawQuery(raw: String): String {
    var text = raw.trim()
    val prefixes = listOf("/", "查法条", "查法规", "检索法条", "检索法规", "查询法条", "法条查询", "法规查询", "司法解释", "法条", "法规", "查一下", "查一查", "查", "找一下", "找", "请问", "请", "帮我")
    var changed = true
    while (changed) {
        changed = false
        text = text.trim { it in " ：:，,。；;、\n\t" }
        val hit = prefixes.firstOrNull { text.startsWith(it) }
        if (hit != null) {
            text = text.removePrefix(hit)
            changed = true
        }
    }
    val suffixes = listOf("相关法条", "相关法规", "法条", "法规", "条文", "司法解释", "的规定", "怎么规定", "如何规定")
    suffixes.forEach { suffix ->
        if (text.endsWith(suffix) && text.length > suffix.length) {
            text = text.dropLast(suffix.length)
        }
    }
    return text.trim { it in " ：:，,。；;、\n\t" }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun MobileSmartSearchSection(state: AndroidState, onLongPress: () -> Unit) {
    var query by remember { mutableStateOf("") }
    val trimmed = query.trim()
    val contentName = state.assistants.firstOrNull { it.roleKey == "content" }?.name ?: "内容助理"
    val route = if (trimmed.isNotEmpty()) androidSmartRoute(trimmed, contentName) else null
    val suggestions = listOf(
        Triple("帮我整理证据材料并生成案件时间轴", "证据阅卷", "doc.text.viewfinder"),
        Triple("查一下山东省近两年招摇撞骗罪的类似判决案例", "裁判文书网", "building.columns.fill"),
        Triple("帮我审查一份买卖合同的风险", "合同审查", "signature"),
        Triple("生成今天的短视频选题", "今日选题", "sparkles"),
        Triple("查一下竞业限制相关法条", "查法条", "books.vertical.fill"),
        Triple("查看今日日程", "今日日程", "calendar")
    )

    fun execute(text: String) {
        val value = text.trim()
        if (value.isEmpty()) return
        val next = androidSmartRoute(value, contentName) ?: return
        query = ""
        val documentId = state.assistants.firstOrNull { it.roleKey == "document" }?.id ?: "document"
        val contentId = state.assistants.firstOrNull { it.roleKey == "content" }?.id ?: "content"
        when (next.kind) {
            "evidence", "case", "document" -> {
                state.selectedAssistantID = documentId
                state.openChat(documentId)
                state.send(value, taskId = newId())
            }
            "law" -> state.push(Route.Knowledge("laws", cleanedLawQuery(value).ifEmpty { value }))
            "content" -> {
                state.selectedAssistantID = contentId
                state.openChat(contentId)
                state.send(value, taskId = newId())
            }
            "calendar" -> {
                val actionWords = listOf("新增", "添加", "新建", "安排", "预约", "提醒", "记一下", "帮我约", "改成", "删除", "取消", "面谈", "开庭", "开会")
                if (actionWords.any { value.contains(it) }) {
                    state.openChat("group")
                    state.send(value, taskId = newId())
                } else {
                    state.push(Route.Calendar)
                }
            }
            "clients" -> {
                val actionWords = listOf("新增", "添加", "新建", "记录联系", "更新", "改成", "删除", "维护周期", "维护天数", "联系")
                if (actionWords.any { value.contains(it) }) {
                    state.openChat("group")
                    state.send(value, taskId = newId())
                } else {
                    state.selectTab(MobileTab.CLIENTS)
                }
            }
            "deliverables" -> state.push(Route.Deliverables)
            "knowledge" -> state.push(Route.Knowledge(next.target ?: "skills", null))
            else -> {
                state.openChat("group")
                state.send(value, taskId = newId())
            }
        }
    }

    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(
            Modifier.fillMaxWidth().padding(top = 4.dp).clip(RoundedCornerShape(6.dp))
                .combinedClickable(onClick = {}, onLongClick = onLongPress).padding(vertical = 3.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(7.dp)
        ) {
            SymbolIcon("sparkles", MTheme.accent, 14.dp)
            Text("智能搜索", color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        }

        Column(
            Modifier.fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(
                    Brush.linearGradient(
                        listOf(
                            MTheme.accent.copy(alpha = 0.12f),
                            MTheme.panel,
                            MTheme.panel
                        )
                    )
                )
                .border(1.dp, MTheme.accent.copy(alpha = 0.30f), RoundedCornerShape(16.dp))
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Box(Modifier.fillMaxWidth()) {
                if (query.isEmpty()) {
                    Text(
                        "我是你的法律 AI 搭档，能搜会答、懂法律。可以在这里做任何事情，今天帮您做些什么？\n输入「@」调应用，「/」调技能～",
                        color = MTheme.secondary, fontSize = 13.sp, fontWeight = FontWeight.Medium, lineHeight = 20.sp
                    )
                }
                BasicTextField(
                    value = query,
                    onValueChange = { query = it },
                    textStyle = TextStyle(color = MTheme.text, fontSize = 13.5.sp, lineHeight = 21.sp),
                    modifier = Modifier.fillMaxWidth().heightIn(min = 58.dp, max = 130.dp)
                )
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (route != null) {
                    Row(
                        Modifier.weight(1f).clip(CircleShape).background(MTheme.accent.copy(alpha = 0.12f))
                            .padding(horizontal = 8.dp, vertical = 5.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        SymbolIcon("arrow.triangle.branch", MTheme.accent, 10.dp)
                        Text(
                            "识别为：${route.title}", color = MTheme.accent, fontSize = 10.sp, fontWeight = FontWeight.Medium,
                            maxLines = 1, overflow = TextOverflow.Ellipsis
                        )
                    }
                } else {
                    Row(
                        Modifier.weight(1f).clip(CircleShape).background(MTheme.panelAlt)
                            .padding(horizontal = 8.dp, vertical = 5.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        SymbolIcon("sparkles", MTheme.muted, 10.dp)
                        Text("自动识别业务", color = MTheme.muted, fontSize = 10.sp, fontWeight = FontWeight.Medium)
                    }
                }
                val enabled = trimmed.isNotEmpty()
                Row(
                    Modifier.clip(CircleShape)
                        .background(if (enabled) MTheme.accent else MTheme.panelAlt)
                        .clickable(enabled = enabled) { execute(query) }
                        .padding(horizontal = 12.dp, vertical = 7.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Icon(
                        Icons.Rounded.ArrowUpward,
                        contentDescription = "发送",
                        tint = if (enabled) MTheme.onAccent else MTheme.muted,
                        modifier = Modifier.size(14.dp)
                    )
                    Text("开始", color = if (enabled) MTheme.onAccent else MTheme.muted, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }

        Row(
            Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(7.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            suggestions.forEach { (text, label, symbol) ->
                Row(
                    Modifier.clip(CircleShape).background(MTheme.panel).border(1.dp, MTheme.border, CircleShape)
                        .clickable { query = text; execute(text) }
                        .padding(horizontal = 10.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    SymbolIcon(symbol, MTheme.secondary, 10.dp)
                    Text(label, color = MTheme.secondary, fontSize = 10.5.sp, fontWeight = FontWeight.Medium, maxLines = 1)
                }
            }
        }
    }
}
