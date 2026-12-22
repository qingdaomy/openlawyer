package com.openlawyer.android

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties

enum class MobileQuickEntry(val id: String, val title: String, val symbol: String) {
    ASK("ask", "问助理", "bubble.left.and.bubble.right.fill"),
    CLIENTS("clients", "客户与事项", "person.crop.rectangle.stack.fill"),
    CALENDAR("calendar", "日历", "calendar"),
    PRACTICE("practice", "办案", "briefcase.fill"),
    KNOWLEDGE("knowledge", "知识", "books.vertical.fill"),
    CONTENT("content", "内容发布", "play.rectangle.fill"),
    CONTRACTS("contracts", "合同配方", "doc.text.fill"),
    WORK_DIRECTORY("workDirectory", "Agent 工作目录", "folder.fill"),
    DELIVERABLES("deliverables", "交付物", "square.stack.3d.up.fill"),
    METRICS("metrics", "新媒体数据", "chart.bar.xaxis");

    companion object {
        val defaultIds: List<MobileQuickEntry> = listOf(ASK, CLIENTS, CALENDAR, PRACTICE, KNOWLEDGE, CONTENT)
    }
}

@Composable
fun mobileQuickEntryTint(entry: MobileQuickEntry): Color = when (entry) {
    MobileQuickEntry.ASK -> MTheme.accent
    MobileQuickEntry.CLIENTS -> MTheme.green
    MobileQuickEntry.CALENDAR -> MTheme.teal
    MobileQuickEntry.PRACTICE -> MTheme.accent
    MobileQuickEntry.KNOWLEDGE -> MTheme.purple
    MobileQuickEntry.CONTENT -> MTheme.amber
    MobileQuickEntry.CONTRACTS -> MTheme.amber
    MobileQuickEntry.WORK_DIRECTORY -> MTheme.teal
    MobileQuickEntry.DELIVERABLES -> MTheme.red
    MobileQuickEntry.METRICS -> MTheme.green
}

object MobileQuickEntryStore {
    private const val PREFS = "openlawyer_mobile_prefs"
    private const val KEY = "quick_entries_v2"

    fun load(context: Context): List<MobileQuickEntry> {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY, null) ?: return MobileQuickEntry.defaultIds
        val ids = raw.split(",").filter { it.isNotEmpty() }
        val parsed = ids.mapNotNull { id -> MobileQuickEntry.values().firstOrNull { it.id == id } }
        return parsed.ifEmpty { MobileQuickEntry.defaultIds }
    }

    fun save(context: Context, entries: List<MobileQuickEntry>) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY, entries.joinToString(",") { it.id })
            .apply()
    }
}

@Composable
fun MobileQuickEntryEditorDialog(
    selection: List<MobileQuickEntry>,
    onDismiss: () -> Unit,
    onChange: (List<MobileQuickEntry>) -> Unit,
) {
    var current by remember { mutableStateOf(selection) }
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Column(
            Modifier.fillMaxWidth().padding(horizontal = 18.dp)
                .clip(RoundedCornerShape(16.dp)).background(MTheme.bg)
                .padding(16.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("自定义快捷入口", color = MTheme.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                Text("完成", color = MTheme.accent, fontSize = 13.sp, fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.clip(RoundedCornerShape(8.dp)).clickable { onChange(current) }.padding(6.dp))
            }
            Text(
                "点击图标即可保留或添加常用入口，再次点击移除；顺序按选择先后排列。右侧「更多」按钮始终保留。",
                color = MTheme.secondary, fontSize = 11.sp, modifier = Modifier.padding(top = 6.dp, bottom = 10.dp)
            )
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                MobileQuickEntry.values().toList().chunked(2).forEach { pair ->
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        pair.forEach { entry ->
                            val selected = current.contains(entry)
                            val tint = mobileQuickEntryTint(entry)
                            Row(
                                Modifier.weight(1f).clip(RoundedCornerShape(11.dp))
                                    .background(if (selected) MTheme.accent.copy(alpha = 0.08f) else MTheme.panel)
                                    .border(1.dp, if (selected) MTheme.accent.copy(alpha = 0.55f) else MTheme.border, RoundedCornerShape(11.dp))
                                    .clickable {
                                        current = if (selected) current.filter { it != entry } else current + entry
                                    }.padding(horizontal = 9.dp, vertical = 9.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(7.dp)
                            ) {
                                Box(
                                    Modifier.size(30.dp).clip(CircleShape).background(tint.copy(alpha = if (selected) 0.20f else 0.10f)),
                                    contentAlignment = Alignment.Center
                                ) { SymbolIcon(entry.symbol, tint, 14.dp) }
                                Text(entry.title, color = if (selected) MTheme.text else MTheme.secondary,
                                    fontSize = 11.5.sp, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                                    maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f))
                                Text(if (selected) "✓" else "", color = MTheme.accent, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                        if (pair.size == 1) Spacer(Modifier.weight(1f))
                    }
                }
            }
            Row(Modifier.fillMaxWidth().padding(top = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("恢复默认", color = MTheme.accent, fontSize = 12.sp, fontWeight = FontWeight.Medium,
                    modifier = Modifier.clip(RoundedCornerShape(8.dp)).clickable { current = MobileQuickEntry.defaultIds }.padding(6.dp))
                Spacer(Modifier.weight(1f))
                Text("已选 ${current.size} 项", color = MTheme.muted, fontSize = 10.sp)
            }
        }
    }
}

@Composable
fun PracticeScreen(state: AndroidState) {
    val documentId = state.assistants.firstOrNull { it.roleKey == "document" }?.id ?: "document"
    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "办案", onBack = { state.pop() })
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            PracticeToolCard("证据阅卷", "把材料交给小文，整理证据、梳理事实并做阅卷分析", "doc.text.viewfinder", MTheme.accent) {
                state.selectedAssistantID = documentId
                state.openChatWithDraft(documentId, "帮我做证据阅卷：整理证据材料、梳理案件事实，并生成阅卷分析。")
            }
            PracticeToolCard("诉讼可视化", "时间轴、案件看板、大事记、关系图、对抗图等", "chart.xyaxis.line", MTheme.teal) {
                state.selectedAssistantID = documentId
                state.openChatWithDraft(documentId, "帮我做诉讼可视化：根据案件材料整理时间轴、案件看板、大事记或法律关系图。")
            }
            PracticeToolCard("合同", "合同模板、范本学习与远程起草审查", "signature", MTheme.amber) {
                state.push(Route.Contracts)
            }
            PracticeToolCard("配方", "合同配方与可复用的交付模板", "square.stack.3d.up.fill", MTheme.red) {
                state.push(Route.Contracts)
            }
            PracticeToolCard("出稿", "历史成稿与已生成的交付成果", "clock.arrow.circlepath", MTheme.secondary) {
                state.push(Route.Deliverables)
            }
            Text(
                "在 Mac 端完成的可视化 Word/PDF、阅卷报告等工作文件，可在「我的 → Agent 工作目录」中远程查看、下载与分享。",
                color = MTheme.muted, fontSize = 10.5.sp, modifier = Modifier.padding(horizontal = 2.dp, vertical = 2.dp)
            )
        }
    }
}

@Composable
private fun PracticeToolCard(title: String, detail: String, symbol: String, tint: Color, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(13.dp)).background(MTheme.panel)
            .border(1.dp, MTheme.border, RoundedCornerShape(13.dp)).clickable(onClick = onClick).padding(13.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(11.dp)
    ) {
        Box(
            Modifier.size(38.dp).clip(RoundedCornerShape(10.dp)).background(tint.copy(alpha = 0.14f)),
            contentAlignment = Alignment.Center
        ) { SymbolIcon(symbol, tint, 17.dp) }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(title, color = MTheme.text, fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold)
            Text(detail, color = MTheme.secondary, fontSize = 10.5.sp, maxLines = 2)
        }
        SymbolIcon("chevron.right", MTheme.muted, 12.dp)
    }
}
