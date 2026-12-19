package com.openlawyer.android

import android.content.Intent
import android.net.Uri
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
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties

// MARK: - Markdown model & parser

sealed class LegalMdBlock {
    data class Heading(val level: Int, val text: String) : LegalMdBlock()
    data class Paragraph(val text: String) : LegalMdBlock()
    data class MdList(val items: List<LegalMdItem>) : LegalMdBlock()
    data class Quote(val text: String) : LegalMdBlock()
    data class Code(val code: String) : LegalMdBlock()
    data class Table(val rows: List<List<String>>) : LegalMdBlock()
    data object Divider : LegalMdBlock()
}

data class LegalMdItem(val marker: String, val text: String)

object LegalMarkdownParser {
    fun parse(raw: String): List<LegalMdBlock> {
        val lines = raw.replace("\r\n", "\n").replace("\r", "\n").split("\n")
        val blocks = mutableListOf<LegalMdBlock>()
        var index = 0

        fun trimmed(i: Int) = lines[i].trim()
        fun isFence(line: String) = line.startsWith("```") || line.startsWith("~~~")
        fun headingParts(t: String): Pair<Int, String>? {
            val hashes = t.takeWhile { it == '#' }.length
            if (hashes !in 1..4) return null
            val remainder = t.drop(hashes)
            if (!remainder.startsWith(" ")) return null
            val text = remainder.trim()
            if (text.isEmpty()) return null
            return hashes to text
        }
        fun listItem(rawLine: String): LegalMdItem? {
            val t = rawLine.trim()
            for (prefix in listOf("- ", "* ", "+ ", "• ")) {
                if (t.startsWith(prefix)) return LegalMdItem("•", t.drop(prefix.length))
            }
            val regex = Regex("^\\d+[.)]\\s+")
            val match = regex.find(t) ?: return null
            val marker = t.substring(0, match.range.last + 1).trim()
            return LegalMdItem(marker, t.substring(match.range.last + 1))
        }
        fun isBlockStart(t: String): Boolean {
            if (isFence(t) || t.startsWith("|") || t.startsWith(">")) return true
            if (t == "---" || t == "***" || t == "___") return true
            if (headingParts(t) != null) return true
            if (listItem(t) != null) return true
            return false
        }
        fun joinLines(parts: List<String>): String {
            val sb = StringBuilder()
            for (line in parts) {
                val t = line.trim()
                if (t.isEmpty()) continue
                if (sb.isNotEmpty()) {
                    val last = sb.last()
                    val first = t.first()
                    if ((last.isLetterOrDigit() && last.code < 128) && (first.isLetterOrDigit() && first.code < 128)) sb.append(' ')
                }
                sb.append(t)
            }
            return sb.toString()
        }
        fun tableCells(line: String): List<String> {
            var body = line.trim()
            if (body.startsWith("|")) body = body.drop(1)
            if (body.endsWith("|")) body = body.dropLast(1)
            val placeholder = "\u0001"
            body = body.replace("\\|", placeholder)
            return body.split("|").map { it.replace(placeholder, "|").trim() }
        }
        fun isSeparator(cells: List<String>): Boolean =
            cells.isNotEmpty() && cells.all { c -> c.replace(" ", "").let { it.isNotEmpty() && it.all { ch -> ch == '-' || ch == ':' } } }

        while (index < lines.size) {
            val line = lines[index]
            val t = line.trim()
            if (t.isEmpty()) { index++; continue }
            if (isFence(t)) {
                val fence = if (t.startsWith("```")) "```" else "~~~"
                index++
                val codeLines = mutableListOf<String>()
                while (index < lines.size) {
                    val candidate = lines[index].trim()
                    if (candidate.startsWith(fence)) { index++; break }
                    codeLines.add(lines[index]); index++
                }
                blocks.add(LegalMdBlock.Code(codeLines.joinToString("\n")))
                continue
            }
            val heading = headingParts(t)
            if (heading != null) {
                blocks.add(LegalMdBlock.Heading(heading.first, heading.second)); index++; continue
            }
            if (t == "---" || t == "***" || t == "___") {
                blocks.add(LegalMdBlock.Divider); index++; continue
            }
            if (t.startsWith("|")) {
                val rows = mutableListOf<List<String>>()
                while (index < lines.size) {
                    val candidate = lines[index].trim()
                    if (!candidate.startsWith("|")) break
                    val cells = tableCells(candidate)
                    if (!isSeparator(cells)) rows.add(cells)
                    index++
                }
                if (rows.isNotEmpty()) blocks.add(LegalMdBlock.Table(rows))
                continue
            }
            if (t.startsWith(">")) {
                val quoteLines = mutableListOf<String>()
                while (index < lines.size) {
                    val candidate = lines[index].trim()
                    if (!candidate.startsWith(">")) break
                    var content = candidate.drop(1)
                    if (content.startsWith(" ")) content = content.drop(1)
                    quoteLines.add(content); index++
                }
                blocks.add(LegalMdBlock.Quote(joinLines(quoteLines)))
                continue
            }
            val firstItem = listItem(lines[index])
            if (firstItem != null) {
                val items = mutableListOf(firstItem)
                index++
                while (index < lines.size) {
                    val raw = lines[index]
                    val candidate = raw.trim()
                    if (candidate.isEmpty()) break
                    val item = listItem(raw)
                    if (item != null) { items.add(item); index++ }
                    else if (raw.startsWith("  ") || raw.startsWith("\t")) {
                        val last = items.removeAt(items.lastIndex)
                        items.add(last.copy(text = joinLines(listOf(last.text, candidate))))
                        index++
                    } else break
                }
                blocks.add(LegalMdBlock.MdList(items))
                continue
            }
            val paragraph = mutableListOf<String>()
            while (index < lines.size) {
                val candidate = lines[index].trim()
                if (candidate.isEmpty()) break
                if (paragraph.isNotEmpty() && isBlockStart(candidate)) break
                paragraph.add(candidate); index++
            }
            if (paragraph.isEmpty()) {
                blocks.add(LegalMdBlock.Paragraph(t)); index++
            } else {
                blocks.add(LegalMdBlock.Paragraph(joinLines(paragraph)))
            }
        }
        return blocks
    }
}

private fun stripInline(text: String): String = text
    .replace(Regex("!\\[([^\\]]*)]\\([^)]*\\)"), "$1")
    .replace(Regex("\\[([^\\]]+)]\\(([^)]+)\\)"), "$1")
    .replace("**", "")
    .replace("__", "")
    .replace("`", "")

// MARK: - Knowledge home

private enum class KnowMode(val label: String, val caption: String) {
    SKILLS("技能", "开源规范"), EXPERTS("专家", "工作流"), CASES("案例", "裁判文书网"), LAWS("法规", "离线检索")
}

private data class CaseSearchFilters(
    val keywordScope: String = "全文",
    val cause: String = "",
    val caseName: String = "",
    val caseNo: String = "",
    val courtName: String = "",
    val courtLevel: String = "",
    val caseType: String = "",
    val procedureType: String = "",
    val documentType: String = "",
    val dateFrom: String = "",
    val dateTo: String = "",
    val caseLevel: String = "",
    val publicType: String = "",
    val judge: String = "",
    val party: String = "",
    val lawFirm: String = "",
    val lawyer: String = "",
    val legalBasis: String = "",
) {
    val activeCount: Int
        get() = listOf(
            cause, caseName, caseNo, courtName, courtLevel, caseType, procedureType, documentType,
            dateFrom, dateTo, caseLevel, publicType, judge, party, lawFirm, lawyer, legalBasis
        ).count { it.isNotBlank() }

    fun toRequest(query: String, limit: Int = 50) = CaseSearchRequest(
        query = query,
        limit = limit,
        keywordScope = keywordScope,
        cause = cause.trim(),
        caseName = caseName.trim(),
        caseNo = caseNo.trim(),
        courtName = courtName.trim(),
        courtLevel = courtLevel,
        caseType = caseType,
        procedureType = procedureType,
        documentType = documentType,
        dateFrom = dateFrom.trim(),
        dateTo = dateTo.trim(),
        caseLevel = caseLevel,
        publicType = publicType,
        judge = judge.trim(),
        party = party.trim(),
        lawFirm = lawFirm.trim(),
        lawyer = lawyer.trim(),
        legalBasis = legalBasis.trim(),
    )
}

private object CaseFilterOptions {
    val scopes = listOf("全文", "首部", "当事人段", "诉讼记录", "事实", "理由", "判决结果", "尾部", "其他").map { it to it }
    val courtLevels = listOf(
        "" to "全部", "1" to "最高人民法院", "2" to "高级法院", "3" to "中级法院", "4" to "基层法院"
    )
    val caseTypes = listOf(
        "" to "全部", "01" to "管辖案件", "02" to "刑事案件", "03" to "民事案件", "04" to "行政案件",
        "05" to "国家赔偿与司法救助案件", "06" to "区际司法协助案件", "07" to "国际司法协助案件",
        "08" to "司法制裁案件", "09" to "非诉保全审查案件", "10" to "执行案件",
        "11" to "强制清算与破产案件", "99" to "其他案件"
    )
    val procedures = listOf(
        "" to "全部", "0201" to "刑事一审", "0202" to "刑事二审", "0203" to "刑事审判监督", "0207" to "刑事再审",
        "0301" to "民事一审", "0302" to "民事二审", "0303" to "民事审判监督", "0307" to "民事再审",
        "0401" to "行政一审", "0402" to "行政二审", "0403" to "行政审判监督", "0407" to "行政再审"
    )
    val documentTypes = listOf(
        "" to "全部", "01" to "判决书", "02" to "裁定书", "03" to "调解书", "04" to "决定书",
        "05" to "通知书", "09" to "令", "10" to "其他"
    )
    val caseLevels = listOf("" to "全部", "01" to "指导性案例", "02" to "优秀文书")
    val publicTypes = listOf("" to "全部", "01" to "文书公开", "02" to "信息公开")
}

@Composable
private fun CaseTextField(label: String, value: String, placeholder: String = "", onChange: (String) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(label, color = MTheme.secondary, fontSize = 9.5.sp)
        BasicTextField(
            value = value,
            onValueChange = onChange,
            singleLine = true,
            textStyle = TextStyle(color = MTheme.text, fontSize = 11.sp),
            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(7.dp)).background(MTheme.bg)
                .border(1.dp, MTheme.border, RoundedCornerShape(7.dp)).padding(horizontal = 8.dp, vertical = 7.dp),
            decorationBox = { inner ->
                Box {
                    if (value.isEmpty()) Text(placeholder, color = MTheme.muted, fontSize = 10.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    inner()
                }
            }
        )
    }
}

@Composable
private fun CaseSelectField(label: String, value: String, options: List<Pair<String, String>>, onSelect: (String) -> Unit) {
    var expanded by remember { mutableStateOf(false) }
    val selectedLabel = options.firstOrNull { it.first == value }?.second ?: "全部"
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(label, color = MTheme.secondary, fontSize = 9.5.sp)
        Box {
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(7.dp)).background(MTheme.bg)
                    .border(1.dp, MTheme.border, RoundedCornerShape(7.dp))
                    .clickable { expanded = true }.padding(horizontal = 8.dp, vertical = 7.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(selectedLabel, color = MTheme.text, fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                Icon(Icons.Rounded.ExpandMore, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(14.dp))
            }
            DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }, containerColor = MTheme.panel) {
                options.forEach { (code, title) ->
                    DropdownMenuItem(
                        text = { Text(title, color = if (code == value) MTheme.amber else MTheme.text, fontSize = 12.sp) },
                        onClick = { expanded = false; onSelect(code) }
                    )
                }
            }
        }
    }
}

@Composable
private fun CaseAdvancedFields(filters: CaseSearchFilters, onChange: (CaseSearchFilters) -> Unit) {
    Column(
        Modifier.fillMaxWidth().mCard(padding = 12.dp),
        verticalArrangement = Arrangement.spacedBy(9.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("高级检索", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                Text("字段与分类对照中国裁判文书网", color = MTheme.muted, fontSize = 9.5.sp)
            }
            Text(
                "清空条件", color = MTheme.accent, fontSize = 10.sp, fontWeight = FontWeight.Medium,
                modifier = Modifier.clip(RoundedCornerShape(6.dp)).clickable { onChange(CaseSearchFilters()) }.padding(4.dp)
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.weight(1f)) { CaseSelectField("关键词范围", filters.keywordScope, CaseFilterOptions.scopes) { onChange(filters.copy(keywordScope = it)) } }
            Box(Modifier.weight(1f)) { CaseTextField("案由", filters.cause, "如：民间借贷纠纷") { onChange(filters.copy(cause = it)) } }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.weight(1f)) { CaseTextField("案件名称", filters.caseName, "案件名称") { onChange(filters.copy(caseName = it)) } }
            Box(Modifier.weight(1f)) { CaseTextField("案号", filters.caseNo, "案号") { onChange(filters.copy(caseNo = it)) } }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.weight(1f)) { CaseTextField("法院名称", filters.courtName, "法院名称") { onChange(filters.copy(courtName = it)) } }
            Box(Modifier.weight(1f)) { CaseSelectField("法院层级", filters.courtLevel, CaseFilterOptions.courtLevels) { onChange(filters.copy(courtLevel = it)) } }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.weight(1f)) { CaseSelectField("案件类型", filters.caseType, CaseFilterOptions.caseTypes) { onChange(filters.copy(caseType = it)) } }
            Box(Modifier.weight(1f)) { CaseSelectField("审判程序", filters.procedureType, CaseFilterOptions.procedures) { onChange(filters.copy(procedureType = it)) } }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.weight(1f)) { CaseSelectField("文书类型", filters.documentType, CaseFilterOptions.documentTypes) { onChange(filters.copy(documentType = it)) } }
            Box(Modifier.weight(1f)) { CaseSelectField("案例等级", filters.caseLevel, CaseFilterOptions.caseLevels) { onChange(filters.copy(caseLevel = it)) } }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.weight(1f)) { CaseTextField("裁判日期起", filters.dateFrom, "YYYY-MM-DD") { onChange(filters.copy(dateFrom = it)) } }
            Box(Modifier.weight(1f)) { CaseTextField("裁判日期止", filters.dateTo, "YYYY-MM-DD") { onChange(filters.copy(dateTo = it)) } }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.weight(1f)) { CaseSelectField("公开类型", filters.publicType, CaseFilterOptions.publicTypes) { onChange(filters.copy(publicType = it)) } }
            Box(Modifier.weight(1f)) { CaseTextField("审判人员", filters.judge, "法官姓名") { onChange(filters.copy(judge = it)) } }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.weight(1f)) { CaseTextField("当事人", filters.party, "当事人名称") { onChange(filters.copy(party = it)) } }
            Box(Modifier.weight(1f)) { CaseTextField("律所", filters.lawFirm, "律师事务所") { onChange(filters.copy(lawFirm = it)) } }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.weight(1f)) { CaseTextField("律师", filters.lawyer, "律师姓名") { onChange(filters.copy(lawyer = it)) } }
            Box(Modifier.weight(1f)) { CaseTextField("法律依据", filters.legalBasis, "法条名称") { onChange(filters.copy(legalBasis = it)) } }
        }
    }
}

private data class AndroidCaseArticleBlock(
    val kind: String,
    val text: String,
    val rows: List<List<String>> = emptyList(),
)

private fun formatCaseArticle(text: String): List<AndroidCaseArticleBlock> {
    val courtSuffixes = listOf("人民法院", "法院")
    val titleSuffixes = listOf("判决书", "裁定书", "调解书", "决定书", "通知书", "支付令", "令")
    val signaturePrefixes = listOf("审判长", "审判员", "代理审判员", "人民陪审员", "书记员", "法官助理", "执行员", "法官")
    val caseNoRegex = Regex("^[（(]\\d{4}[）)].*号$")
    val dateRegex = Regex("^\\d{4}年\\d{1,2}月\\d{1,2}日$")
    val result = mutableListOf<AndroidCaseArticleBlock>()
    val lines = text.replace("\r\n", "\n").replace('\r', '\n').split('\n')
    var i = 0
    while (i < lines.size) {
        val line = lines[i].trim()
        if (line == "[[TABLE]]") {
            i++
            val rows = mutableListOf<List<String>>()
            while (i < lines.size) {
                val rowLine = lines[i].trim()
                if (rowLine == "[[/TABLE]]") { i++; break }
                if (rowLine.startsWith("|")) {
                    val cells = rowLine.trim('|').split('|').map { it.trim() }
                    if (cells.any { it.isNotEmpty() }) rows.add(cells)
                }
                i++
            }
            if (rows.isNotEmpty()) {
                val cols = rows.maxOf { it.size }
                val normalized = rows.map { row ->
                    val copy = row.toMutableList()
                    while (copy.size < cols) copy.add("")
                    copy.toList()
                }
                result.add(AndroidCaseArticleBlock("table", "", normalized))
            }
            continue
        }
        i++
        if (line.isEmpty()) continue
        val compact = line.replace(" ", "").replace("\u3000", "")
        val firstKind = result.firstOrNull()?.kind
        val kind = when {
            compact.length <= 18 && signaturePrefixes.none { compact.startsWith(it) } &&
                titleSuffixes.any { compact.endsWith(it) } -> "title"
            compact.length <= 24 && courtSuffixes.any { compact.endsWith(it) } &&
                (firstKind == null || firstKind == "court" || firstKind == "title") -> "court"
            compact.length <= 24 && courtSuffixes.any { compact.endsWith(it) } -> "court"
            caseNoRegex.matches(compact) -> "caseNo"
            signaturePrefixes.any { compact.startsWith(it) } -> "signature"
            dateRegex.matches(compact) -> "date"
            else -> "paragraph"
        }
        result.add(AndroidCaseArticleBlock(kind, line))
    }
    return result
}

@Composable
private fun CaseArticleDialog(text: String, onDismiss: () -> Unit) {
    val blocks = remember(text) { formatCaseArticle(text) }
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Box(
            Modifier.fillMaxWidth().fillMaxHeight(0.92f).padding(horizontal = 14.dp)
                .clip(RoundedCornerShape(14.dp)).background(MTheme.bg)
                .border(1.dp, MTheme.border, RoundedCornerShape(14.dp))
        ) {
            Column(
                Modifier.fillMaxSize().verticalScroll(rememberScrollState())
                    .padding(start = 20.dp, end = 20.dp, top = 26.dp, bottom = 32.dp),
                verticalArrangement = Arrangement.spacedBy(0.dp)
            ) {
                blocks.forEach { block ->
                    when (block.kind) {
                        "court" -> Text(
                            block.text, color = MTheme.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
                            textAlign = TextAlign.Center, fontFamily = FontFamily.Serif,
                            modifier = Modifier.fillMaxWidth().padding(bottom = 6.dp)
                        )
                        "title" -> Text(
                            block.text, color = MTheme.text, fontSize = 21.sp, fontWeight = FontWeight.Bold,
                            textAlign = TextAlign.Center, fontFamily = FontFamily.Serif,
                            modifier = Modifier.fillMaxWidth().padding(bottom = 10.dp)
                        )
                        "caseNo" -> Text(
                            block.text, color = MTheme.text, fontSize = 13.sp, fontWeight = FontWeight.Medium,
                            textAlign = TextAlign.Center, fontFamily = FontFamily.Serif,
                            modifier = Modifier.fillMaxWidth().padding(bottom = 22.dp)
                        )
                        "signature" -> Row(
                            Modifier.fillMaxWidth().padding(start = 90.dp, top = 2.dp, bottom = 2.dp),
                            horizontalArrangement = Arrangement.End
                        ) {
                            Text(block.text, color = MTheme.text, fontSize = 13.sp, fontFamily = FontFamily.Serif)
                        }
                        "date" -> Row(
                            Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 4.dp),
                            horizontalArrangement = Arrangement.End
                        ) {
                            Text(block.text, color = MTheme.text, fontSize = 13.sp, fontFamily = FontFamily.Serif)
                        }
                        "table" -> {
                            val cols = block.rows.maxOfOrNull { it.size } ?: 0
                            Column(
                                Modifier.horizontalScroll(rememberScrollState()).padding(bottom = 10.dp)
                                    .clip(RoundedCornerShape(8.dp)).background(MTheme.panel)
                                    .border(1.dp, MTheme.border, RoundedCornerShape(8.dp))
                            ) {
                                    block.rows.forEachIndexed { r, row ->
                                        Row(
                                            Modifier.background(
                                                if (r == 0) MTheme.panelAlt
                                                else if (r % 2 == 0) MTheme.panel.copy(alpha = 0.55f)
                                                else Color.Transparent
                                            )
                                        ) {
                                            for (c in 0 until cols) {
                                                val cell = row.getOrNull(c) ?: ""
                                                Box(
                                                    Modifier.width(146.dp).border(0.5.dp, MTheme.border)
                                                        .padding(horizontal = 8.dp, vertical = 6.dp)
                                                ) {
                                                    Text(
                                                        cell.ifEmpty { " " }, color = MTheme.text, fontSize = 11.sp,
                                                        fontWeight = if (r == 0) FontWeight.SemiBold else FontWeight.Normal,
                                                        fontFamily = FontFamily.Serif, lineHeight = 18.sp
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }
                        }
                        else -> Text(
                            "\u3000\u3000" + block.text, color = MTheme.text, fontSize = 13.5.sp,
                            lineHeight = 23.sp, fontFamily = FontFamily.Serif,
                            modifier = Modifier.fillMaxWidth().padding(bottom = 10.dp)
                        )
                    }
                }
            }
            Box(
                Modifier.align(Alignment.TopEnd).padding(12.dp).size(28.dp).clip(CircleShape)
                    .background(MTheme.panel).border(1.dp, MTheme.border, CircleShape)
                    .clickable(onClick = onDismiss),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Rounded.Close, contentDescription = "关闭", tint = MTheme.secondary, modifier = Modifier.size(14.dp))
            }
        }
    }
}

@Composable
fun KnowledgeScreen(state: AndroidState, initialMode: String? = null, initialQuery: String? = null) {
    val startMode = when (initialMode) {
        "experts" -> KnowMode.EXPERTS
        "cases" -> KnowMode.CASES
        "laws" -> KnowMode.LAWS
        else -> KnowMode.SKILLS
    }
    var mode by remember { mutableStateOf(startMode) }
    var query by remember { mutableStateOf(initialQuery ?: "") }
    var category by remember { mutableStateOf("") }
    var lawResults by remember { mutableStateOf<List<LegalSearchResult>>(emptyList()) }
    var loading by remember { mutableStateOf(false) }
    var searched by remember { mutableStateOf(false) }
    var errorText by remember { mutableStateOf("") }
    val caseResults = remember { mutableStateListOf<CaseSearchItem>() }
    val selectedCaseIds = remember { mutableStateListOf<String>() }
    var caseLoading by remember { mutableStateOf(false) }
    var caseSearched by remember { mutableStateOf(false) }
    var caseMessage by remember { mutableStateOf("") }
    var caseNeedLogin by remember { mutableStateOf(false) }
    var caseTotal by remember { mutableIntStateOf(0) }
    var caseSearchedQuery by remember { mutableStateOf("") }
    var caseFilters by remember { mutableStateOf(CaseSearchFilters()) }
    var showCaseAdvanced by remember { mutableStateOf(false) }
    var caseArticle by remember { mutableStateOf<Pair<String, String>?>(null) }
    var articleLoadingId by remember { mutableStateOf<String?>(null) }
    val context = LocalContext.current

    fun resetCase() {
        caseResults.clear(); selectedCaseIds.clear(); caseLoading = false; caseSearched = false
        caseMessage = ""; caseNeedLogin = false; caseTotal = 0; caseSearchedQuery = ""
        caseFilters = CaseSearchFilters(); showCaseAdvanced = false
        caseArticle = null; articleLoadingId = null
    }
    fun resetForMode() {
        query = ""; category = ""; lawResults = emptyList(); searched = false; errorText = ""
        resetCase()
    }
    fun openArticleCase(item: CaseSearchItem) {
        if (item.url.isEmpty() || articleLoadingId == item.id) return
        articleLoadingId = item.id
        state.fetchCaseArticle(item.url) { result ->
            articleLoadingId = null
            result.onSuccess { response ->
                if (response.ok) caseArticle = item.title to response.text
                else state.showToast(response.message.ifEmpty { "原文加载失败" })
            }.onFailure { e ->
                state.showToast(e.message ?: "原文加载失败")
            }
        }
    }
    fun searchCases(overrideQuery: String? = null) {
        val q = (overrideQuery ?: query).trim()
        val currentFilters = caseFilters
        if ((q.isEmpty() && currentFilters.activeCount == 0) || caseLoading) return
        query = q
        if (!state.hubConnected) {
            caseSearched = true; caseMessage = "请先在「我的 → 设置 → 连接 Mac」连接 Mac 工作助理"
            caseNeedLogin = false; caseResults.clear(); selectedCaseIds.clear(); return
        }
        caseLoading = true; caseSearched = false; caseMessage = ""; caseNeedLogin = false
        caseResults.clear(); selectedCaseIds.clear()
        state.searchCases(currentFilters.toRequest(q, 50)) { result ->
            caseLoading = false; caseSearched = true; caseSearchedQuery = q.ifEmpty { "高级检索" }
            result.onSuccess { response ->
                caseResults.clear(); caseResults.addAll(response.items)
                caseTotal = response.count; caseNeedLogin = response.needLogin
                caseSearchedQuery = response.query?.takeIf { it.isNotBlank() } ?: q.ifEmpty { "高级检索" }
                caseMessage = if (response.ok && response.items.isNotEmpty()) "" else response.message.ifEmpty { if (response.ok) "未检索到相关文书" else "案例检索失败" }
            }.onFailure { e ->
                caseMessage = "案例检索失败：${e.message ?: "未知错误"}"
            }
        }
    }
    fun searchLaws() {
        val q = query.trim()
        if (q.isEmpty()) return
        if (!state.hubConnected) {
            searched = true; errorText = "未连接 Mac，无法查询法规库。"; lawResults = emptyList(); return
        }
        loading = true; searched = true; errorText = ""
        state.searchLegal(q) { result ->
            loading = false
            result.onSuccess { lawResults = it; errorText = "" }
                .onFailure { lawResults = emptyList(); errorText = "查询失败：${it.message ?: "未知错误"}" }
        }
    }

    LaunchedEffect(Unit) {
        if (mode == KnowMode.LAWS && query.trim().isNotEmpty() && !searched) {
            searchLaws()
        }
        if (mode == KnowMode.CASES && query.trim().isNotEmpty() && !caseSearched) {
            searchCases()
        }
    }

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "知识库", onBack = { state.pop() })
        LazyColumn(
            Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 6.dp, bottom = 30.dp),
            verticalArrangement = Arrangement.spacedBy(13.dp)
        ) {
            item {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    KnowMode.entries.forEach { item ->
                        val selected = mode == item
                        val tint = when (item) {
                            KnowMode.SKILLS -> MTheme.accent; KnowMode.EXPERTS -> MTheme.purple; KnowMode.CASES -> MTheme.amber; KnowMode.LAWS -> MTheme.teal
                        }
                        val count = when (item) {
                            KnowMode.SKILLS -> "${LegalLibrary.skills.size}"
                            KnowMode.EXPERTS -> "${LegalLibrary.experts.size}"
                            KnowMode.CASES -> "在线"
                            KnowMode.LAWS -> "条文"
                        }
                        val symbol = when (item) {
                            KnowMode.SKILLS -> "sparkles"; KnowMode.EXPERTS -> "person.crop.rectangle.stack.fill"; KnowMode.CASES -> "building.columns.fill"; KnowMode.LAWS -> "books.vertical"
                        }
                        Column(
                            Modifier.weight(1f).height(80.dp).clip(RoundedCornerShape(13.dp))
                                .background(if (selected) tint.copy(alpha = 0.16f) else MTheme.panel)
                                .border(1.dp, if (selected) tint.copy(alpha = 0.5f) else MTheme.border, RoundedCornerShape(13.dp))
                                .clickable { mode = item; resetForMode() }.padding(10.dp)
                        ) {
                            Row(verticalAlignment = Alignment.Top) {
                                Box(Modifier.size(27.dp).clip(RoundedCornerShape(7.dp)).background(tint.copy(alpha = if (selected) 0.24f else 0.11f)), contentAlignment = Alignment.Center) {
                                    SymbolIcon(symbol, tint, 14.dp)
                                }
                                Spacer(Modifier.weight(1f))
                                Text(count, color = if (selected) tint else MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                            }
                            Spacer(Modifier.weight(1f))
                            Text(item.label, color = if (selected) MTheme.text else MTheme.secondary, fontSize = 13.sp, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium)
                            Text(item.caption, color = MTheme.muted, fontSize = 9.sp)
                        }
                    }
                }
            }
            item {
                val modeTint = when (mode) { KnowMode.SKILLS -> MTheme.accent; KnowMode.EXPERTS -> MTheme.purple; KnowMode.CASES -> MTheme.amber; KnowMode.LAWS -> MTheme.teal }
                val placeholder = when (mode) {
                    KnowMode.SKILLS -> "搜索技能名称、场景或关键词，例如：合同审查"
                    KnowMode.EXPERTS -> "搜索专家名称、业务场景或配套技能"
                    KnowMode.CASES -> "搜索裁判文书网案例，例如：竞业限制 劳动合同"
                    KnowMode.LAWS -> "搜索法条或法规名，例如：竞业限制"
                }
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(11.dp)).background(MTheme.panel)
                        .border(1.dp, MTheme.border, RoundedCornerShape(11.dp)).padding(horizontal = 11.dp, vertical = 9.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    SymbolIcon("magnifyingglass", modeTint, 14.dp)
                    BasicTextField(
                        value = query, onValueChange = { query = it }, singleLine = true,
                        textStyle = TextStyle(color = MTheme.text, fontSize = 12.5.sp),
                        modifier = Modifier.weight(1f),
                        decorationBox = { inner ->
                            Box {
                                if (query.isEmpty()) Text(placeholder, color = MTheme.muted, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                inner()
                            }
                        }
                    )
                    if (query.isNotEmpty()) {
                        Icon(
                            Icons.Rounded.Cancel, contentDescription = "清空", tint = MTheme.muted,
                            modifier = Modifier.size(16.dp).clickable {
                                query = ""
                                if (mode == KnowMode.LAWS) { lawResults = emptyList(); searched = false; errorText = "" }
                                if (mode == KnowMode.CASES) { resetCase() }
                            }
                        )
                    }
                    if (mode == KnowMode.LAWS || mode == KnowMode.CASES) {
                        val busy = if (mode == KnowMode.LAWS) loading else caseLoading
                        val disabled = busy || if (mode == KnowMode.CASES) (query.trim().isEmpty() && caseFilters.activeCount == 0) else query.trim().isEmpty()
                        Text(
                            if (busy) "查询中…" else "检索",
                            color = MTheme.onAccent, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold,
                            modifier = Modifier.clip(RoundedCornerShape(8.dp)).background(MTheme.accent.copy(alpha = if (disabled) 0.45f else 1f))
                                .clickable(enabled = !disabled) { if (mode == KnowMode.LAWS) searchLaws() else searchCases() }
                                .padding(horizontal = 11.dp, vertical = 6.dp)
                        )
                    }
                }
            }

            when (mode) {
                KnowMode.SKILLS -> {
                    val filtered = LegalLibrary.searchSkills(query, category.ifEmpty { null })
                    item { CategoryChips(mode, category) { category = it } }
                    item { SectionSummary("技能规范", filtered.size, LegalLibrary.skills.size) }
                    if (filtered.isEmpty()) {
                        item { EmptyLegalState("magnifyingglass", "没有匹配的技能", "换一个关键词，或切换到其他分类看看") }
                    } else {
                        items(filtered, key = { "skill:${it.id}" }) { skill ->
                            SkillCard(skill) { state.push(Route.LegalDetail("skill", skill.id)) }
                        }
                    }
                }
                KnowMode.EXPERTS -> {
                    val filtered = LegalLibrary.searchExperts(query, category.ifEmpty { null })
                    item { CategoryChips(mode, category) { category = it } }
                    item { SectionSummary("专家工作流", filtered.size, LegalLibrary.experts.size) }
                    if (filtered.isEmpty()) {
                        item { EmptyLegalState("magnifyingglass", "没有匹配的专家", "换一个关键词，或切换到其他分类看看") }
                    } else {
                        items(filtered, key = { "expert:${it.id}" }) { expert ->
                            ExpertCard(expert) { state.push(Route.LegalDetail("expert", expert.id)) }
                        }
                    }
                }
                KnowMode.CASES -> {
                    item {
                        Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                            Row(
                                Modifier.fillMaxWidth().clip(RoundedCornerShape(9.dp)).background(MTheme.panel)
                                    .border(1.dp, MTheme.border, RoundedCornerShape(9.dp))
                                    .clickable { showCaseAdvanced = !showCaseAdvanced }
                                    .padding(horizontal = 10.dp, vertical = 9.dp),
                                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)
                            ) {
                                SymbolIcon("slider.horizontal.3", MTheme.amber, 12.dp)
                                Text(if (showCaseAdvanced) "收起高级检索" else "高级检索", color = MTheme.text, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold)
                                if (caseFilters.activeCount > 0) {
                                    Text("${caseFilters.activeCount}", color = MTheme.amber, fontSize = 8.5.sp, fontFamily = FontFamily.Monospace,
                                        modifier = Modifier.clip(CircleShape).background(MTheme.amber.copy(alpha = 0.14f)).padding(horizontal = 5.dp, vertical = 2.dp))
                                }
                                Spacer(Modifier.weight(1f))
                                Icon(if (showCaseAdvanced) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(16.dp))
                            }
                            if (showCaseAdvanced) {
                                CaseAdvancedFields(caseFilters) { caseFilters = it }
                            }
                        }
                    }
                    item {
                        Row(
                            Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Text("试试", color = MTheme.muted, fontSize = 10.sp)
                            listOf("竞业限制", "劳动合同解除", "民间借贷", "股权转让").forEach { item ->
                                Text(
                                    item, color = MTheme.secondary, fontSize = 10.5.sp, fontWeight = FontWeight.Medium,
                                    modifier = Modifier.clip(CircleShape).background(MTheme.panel).border(1.dp, MTheme.border, CircleShape)
                                        .clickable { query = item; searchCases(item) }.padding(horizontal = 8.dp, vertical = 5.dp)
                                )
                            }
                        }
                    }
                    if (!state.hubConnected) {
                        item { NoticeCard("未连接 Mac。案例检索通过 Mac 上你本人已登录的浏览器中国裁判文书网会话进行，请先连接 Mac。", MTheme.amber) }
                    }
                    if (caseLoading) {
                        item {
                            Row(Modifier.fillMaxWidth().mCard(padding = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                CircularProgressIndicator(color = MTheme.accent, strokeWidth = 2.dp, modifier = Modifier.size(15.dp))
                                Text("正在通过 Mac 上的中国裁判文书网登录会话检索…", color = MTheme.secondary, fontSize = 11.sp)
                            }
                        }
                    }
                    if (caseMessage.isNotEmpty()) {
                        item {
                            Column(Modifier.fillMaxWidth().mCard(padding = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                Text(caseMessage, color = if (caseNeedLogin) MTheme.amber else MTheme.red, fontSize = 11.sp, lineHeight = 16.sp)
                                if (caseNeedLogin) {
                                    Text("请到 我的 → 设置 → 案例检索 中打开登录（由 Mac 按所选浏览器打开）并完成登录后重试。", color = MTheme.secondary, fontSize = 10.5.sp)
                                }
                            }
                        }
                    }
                    if (caseResults.isNotEmpty()) {
                        item {
                            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text("共 $caseTotal 篇 · 展示 ${caseResults.size} 篇", color = MTheme.secondary, fontSize = 10.5.sp)
                                    Spacer(Modifier.weight(1f))
                                    Text(
                                        if (selectedCaseIds.size == caseResults.size) "取消全选" else "全选",
                                        color = MTheme.accent, fontSize = 10.5.sp, fontWeight = FontWeight.Medium,
                                        modifier = Modifier.clip(RoundedCornerShape(6.dp)).clickable {
                                            if (selectedCaseIds.size == caseResults.size) selectedCaseIds.clear()
                                            else { selectedCaseIds.clear(); selectedCaseIds.addAll(caseResults.map { it.id }) }
                                        }.padding(4.dp)
                                    )
                                }
                                val selectedItems = caseResults.filter { selectedCaseIds.contains(it.id) }
                                Box(
                                    Modifier.fillMaxWidth().clip(RoundedCornerShape(9.dp))
                                        .background(MTheme.accent.copy(alpha = if (selectedItems.isEmpty()) 0.35f else 1f))
                                        .clickable(enabled = selectedItems.isNotEmpty()) {
                                            state.analyzeCasesWithDocument(caseSearchedQuery.ifEmpty { query }, selectedItems)
                                        }
                                        .padding(vertical = 10.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text("让小文分析所选案例（${selectedItems.size}）", color = MTheme.onAccent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                                }
                                Text("勾选多份文书后交给小文，按争议焦点分析支持/不利观点；结论仅依据检索结果，摘要不足会提示打开原文核对。", color = MTheme.muted, fontSize = 9.5.sp, lineHeight = 14.sp)
                            }
                        }
                        items(caseResults, key = { it.id }) { item ->
                            CaseResultCard(
                                item = item,
                                selected = selectedCaseIds.contains(item.id),
                                articleLoading = articleLoadingId == item.id,
                                onToggle = {
                                    if (selectedCaseIds.contains(item.id)) selectedCaseIds.remove(item.id) else selectedCaseIds.add(item.id)
                                },
                                onOpenArticle = { openArticleCase(item) }
                            )
                        }
                    } else if (caseSearched && !caseLoading && !caseNeedLogin && caseMessage.isEmpty()) {
                        item { EmptyLegalState("building.columns", "没有检索到相关文书", "换一个关键词、案由或争议焦点再试") }
                    }
                }
                KnowMode.LAWS -> {
                    item {
                        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text("常用", color = MTheme.muted, fontSize = 10.sp)
                            listOf("竞业限制", "试用期", "房屋租赁", "民间借贷").forEach { item ->
                                Text(
                                    item, color = MTheme.secondary, fontSize = 10.5.sp, fontWeight = FontWeight.Medium,
                                    modifier = Modifier.clip(CircleShape).background(MTheme.panel).border(1.dp, MTheme.border, CircleShape)
                                        .clickable { query = item; searchLaws() }.padding(horizontal = 8.dp, vertical = 5.dp)
                                )
                            }
                        }
                    }
                    if (!state.hubConnected) {
                        item { NoticeCard("未连接 Mac。法规库在 Mac 本地，需要 Hub 在线才能查询；技能与专家仍可离线浏览。", MTheme.amber) }
                    }
                    if (errorText.isNotEmpty()) item { NoticeCard(errorText, MTheme.red) }
                    if (!searched && errorText.isEmpty()) {
                        item {
                            Column(Modifier.fillMaxWidth().mCard(), verticalArrangement = Arrangement.spacedBy(7.dp)) {
                                Text("离线法规检索", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                                Text("输入关键词或点击常用词开始检索。查询走 Mac 上的离线法规库，不把问题发到第三方。", color = MTheme.secondary, fontSize = 10.5.sp, lineHeight = 16.sp)
                            }
                        }
                    }
                    if (searched && lawResults.isEmpty() && !loading && errorText.isEmpty()) {
                        item { EmptyLegalState("magnifyingglass", "没有匹配的法条", "换一个关键词，或在 Mac 知识库确认法规库已安装") }
                    }
                    items(lawResults, key = { "${it.lawName}-${it.articleNo}-${it.text.hashCode()}" }) { article ->
                        Column(Modifier.fillMaxWidth().mCard(padding = 13.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Text(article.lawName, color = MTheme.text, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold)
                                    MCapsuleLabel(article.articleNo, MTheme.teal)
                                }
                                BorderedActionButton("复制", {
                                    copyToClipboard(context, "${article.lawName} ${article.articleNo}\n${article.text}")
                                    state.showToast("已复制法条")
                                }, tint = MTheme.teal, symbol = "doc.on.doc")
                            }
                            Text(article.text, color = MTheme.secondary, fontSize = 11.5.sp, lineHeight = 18.sp)
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                                SymbolIcon("checkmark.seal", MTheme.muted, 10.dp)
                                Text(article.status.ifEmpty { "现行有效" }, color = MTheme.muted, fontSize = 8.5.sp, fontFamily = FontFamily.Monospace)
                            }
                        }
                    }
                    if (searched && lawResults.isNotEmpty()) {
                        item { Text("来源：国家法律法规数据库 · Mac 离线法规库", color = MTheme.muted, fontSize = 9.sp) }
                    }
                }
            }
        }
    }
    caseArticle?.let { (title, text) ->
        CaseArticleDialog(text) { caseArticle = null }
    }
}

@Composable
private fun CaseResultCard(
    item: CaseSearchItem,
    selected: Boolean,
    articleLoading: Boolean,
    onToggle: () -> Unit,
    onOpenArticle: () -> Unit,
) {
    Row(
        Modifier.fillMaxWidth().mCard(padding = 12.dp).clickable(onClick = onToggle),
        horizontalArrangement = Arrangement.spacedBy(9.dp),
        verticalAlignment = Alignment.Top
    ) {
        Icon(
            if (selected) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked,
            contentDescription = if (selected) "取消选择" else "选择",
            tint = if (selected) MTheme.accent else MTheme.muted,
            modifier = Modifier.size(19.dp).padding(top = 1.dp)
        )
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            Text(item.title, color = MTheme.text, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                if (item.caseNo.isNotEmpty()) MCapsuleLabel(item.caseNo, MTheme.accent)
                if (item.court.isNotEmpty()) MCapsuleLabel(item.court, MTheme.green)
                if (item.judgmentDate.isNotEmpty()) MCapsuleLabel(item.judgmentDate, MTheme.secondary)
            }
            if (item.reason.isNotEmpty()) {
                Text(item.reason, color = MTheme.secondary, fontSize = 10.5.sp, lineHeight = 16.sp, maxLines = 4, overflow = TextOverflow.Ellipsis)
            }
            if (item.url.isNotEmpty()) {
                Text(
                    if (articleLoading) "加载原文中…" else "在 OpenLawyer 中打开原文",
                    color = MTheme.accent, fontSize = 10.5.sp, fontWeight = FontWeight.Medium,
                    modifier = Modifier.clip(RoundedCornerShape(7.dp)).background(MTheme.accent.copy(alpha = 0.10f))
                        .clickable(enabled = !articleLoading, onClick = onOpenArticle)
                        .padding(horizontal = 9.dp, vertical = 6.dp)
                )
            }
        }
    }
}

@Composable
private fun CategoryChips(mode: KnowMode, category: String, onSelect: (String) -> Unit) {
    val tint = if (mode == KnowMode.SKILLS) MTheme.accent else MTheme.purple
    val items: List<Triple<String, String, Int>> = if (mode == KnowMode.SKILLS) listOf(
        Triple("", "全部", LegalLibrary.skills.size),
        Triple("core", "底座", LegalLibrary.skills("core").size),
        Triple("litigation", "诉讼", LegalLibrary.skills("litigation").size),
        Triple("nonlitigation", "非诉", LegalLibrary.skills("nonlitigation").size),
        Triple("utility", "工具", LegalLibrary.skills("utility").size),
    ) else listOf(
        Triple("", "全部", LegalLibrary.experts.size),
        Triple("诉讼争议", "诉讼争议", LegalLibrary.experts("诉讼争议").size),
        Triple("企业非诉", "企业非诉", LegalLibrary.experts("企业非诉").size),
        Triple("劳动用工", "劳动用工", LegalLibrary.experts("劳动用工").size),
        Triple("通用与交付", "通用交付", LegalLibrary.experts("通用与交付").size),
    )
    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        items.forEach { (value, title, count) ->
            val selected = category == value
            Row(
                Modifier.clip(CircleShape).background(if (selected) tint.copy(alpha = 0.18f) else MTheme.panel)
                    .border(1.dp, if (selected) tint.copy(alpha = 0.45f) else MTheme.border, CircleShape)
                    .clickable { onSelect(value) }.padding(horizontal = 9.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Text(title, color = if (selected) tint else MTheme.secondary, fontSize = 10.5.sp, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium)
                Text("$count", color = if (selected) tint else MTheme.secondary, fontSize = 8.5.sp, fontFamily = FontFamily.Monospace)
            }
        }
    }
}

@Composable
private fun SectionSummary(title: String, visible: Int, total: Int) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(title, color = MTheme.text, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold)
        Text(if (visible == total) "共 $visible" else "$visible / $total", color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
        Spacer(Modifier.weight(1f))
        Text("点击查看规范", color = MTheme.muted, fontSize = 9.5.sp)
    }
}

@Composable
private fun EmptyLegalState(symbol: String, title: String, detail: String) {
    Column(
        Modifier.fillMaxWidth().mCard(padding = 14.dp).padding(vertical = 14.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        SymbolIcon(symbol, MTheme.muted, 24.dp)
        Text(title, color = MTheme.secondary, fontSize = 12.sp, fontWeight = FontWeight.Medium)
        Text(detail, color = MTheme.muted, fontSize = 10.5.sp, textAlign = TextAlign.Center)
    }
}

@Composable
private fun NoticeCard(text: String, color: Color) {
    Text(text, color = color, fontSize = 10.5.sp, lineHeight = 16.sp, modifier = Modifier.fillMaxWidth().mCard(padding = 12.dp))
}

@Composable
private fun LegalTint(category: String): Color = when (category) {
    "core" -> MTheme.teal
    "litigation", "诉讼争议" -> MTheme.accent
    "nonlitigation", "企业非诉" -> MTheme.green
    "utility" -> MTheme.amber
    "劳动用工" -> MTheme.teal
    else -> MTheme.purple
}

private fun skillSymbol(category: String): String = when (category) {
    "core" -> "checkmark.shield.fill"; "litigation" -> "building.columns.fill"
    "nonlitigation" -> "briefcase.fill"; "utility" -> "wrench.and.screwdriver.fill"; else -> "sparkles"
}

private fun expertSymbol(category: String): String = when (category) {
    "劳动用工" -> "person.2.fill"; "企业非诉" -> "building.2.fill"; else -> "person.crop.rectangle.stack.fill"
}

@Composable
private fun MetaPill(text: String, symbol: String) {
    Row(
        Modifier.clip(RoundedCornerShape(5.dp)).background(MTheme.panelAlt).padding(horizontal = 6.dp, vertical = 3.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        SymbolIcon(symbol, MTheme.muted, 10.dp)
        Text(text, color = MTheme.muted, fontSize = 8.5.sp, fontFamily = FontFamily.Monospace)
    }
}

@Composable
private fun SkillCard(skill: LegalSkill, onClick: () -> Unit) {
    val tint = LegalTint(skill.category)
    Column(
        Modifier.fillMaxWidth().mCard(padding = 13.dp).clickable(onClick = onClick),
        verticalArrangement = Arrangement.spacedBy(9.dp)
    ) {
        Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(Modifier.size(34.dp).clip(RoundedCornerShape(9.dp)).background(tint.copy(alpha = 0.14f)), contentAlignment = Alignment.Center) {
                SymbolIcon(skillSymbol(skill.category), tint, 16.dp)
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(skill.name, color = MTheme.text, fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold)
                Text(skill.id, color = MTheme.muted, fontSize = 8.5.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            MCapsuleLabel(skill.categoryName, tint)
        }
        Text(skill.summary, color = MTheme.secondary, fontSize = 11.5.sp, lineHeight = 17.sp, maxLines = 3, overflow = TextOverflow.Ellipsis)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            if (skill.scripts.isNotEmpty()) MetaPill("脚本 ${skill.scripts.size}", "terminal")
            if (skill.references.isNotEmpty()) MetaPill("参考 ${skill.references.size}", "books.vertical")
            if (skill.hasEvals) MetaPill("评估", "checkmark.seal")
            Spacer(Modifier.weight(1f))
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(11.dp))
        }
    }
}

@Composable
private fun ExpertCard(expert: LegalExpert, onClick: () -> Unit) {
    val tint = LegalTint(expert.category)
    Column(
        Modifier.fillMaxWidth().mCard(padding = 13.dp).clickable(onClick = onClick),
        verticalArrangement = Arrangement.spacedBy(9.dp)
    ) {
        Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(Modifier.size(34.dp).clip(RoundedCornerShape(9.dp)).background(tint.copy(alpha = 0.14f)), contentAlignment = Alignment.Center) {
                SymbolIcon(expertSymbol(expert.category), tint, 16.dp)
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(expert.name, color = MTheme.text, fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold)
                Text(expert.id, color = MTheme.muted, fontSize = 8.5.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            MCapsuleLabel(expert.categoryName, tint)
        }
        Text(expert.summary, color = MTheme.secondary, fontSize = 11.5.sp, lineHeight = 17.sp, maxLines = 3, overflow = TextOverflow.Ellipsis)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            MetaPill("${expert.skillIds.size} 项技能", "square.stack.3d.up.fill")
            expert.skillNames.firstOrNull()?.let { first ->
                Text(first + if (expert.skillNames.size > 1) " 等" else "", color = MTheme.muted, fontSize = 9.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            }
            if (expert.skillNames.isEmpty()) Spacer(Modifier.weight(1f))
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(11.dp))
        }
    }
}

// MARK: - Legal detail

@Composable
fun LegalDetailScreen(state: AndroidState, kind: String, id: String) {
    val context = LocalContext.current
    val skill = if (kind == "skill") LegalLibrary.skill(id) else null
    val expert = if (kind == "expert") LegalLibrary.expert(id) else null
    val title = skill?.name ?: expert?.name
    if (title == null) {
        Column(Modifier.fillMaxSize().background(MTheme.bg)) {
            OLTopBar(title = "详情", onBack = { state.pop() })
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { Text("内容不存在", color = MTheme.muted, fontSize = 12.sp) }
        }
        return
    }
    val tint = if (skill != null) LegalTint(skill.category) else LegalTint(expert!!.category)
    val symbol = if (skill != null) skillSymbol(skill.category) else expertSymbol(expert!!.category)
    val summary = skill?.summary ?: expert!!.summary
    val body = skill?.body ?: expert!!.body
    val categoryName = skill?.categoryName ?: expert!!.categoryName
    val identifier = if (skill != null) "技能 · ${skill.id}" else "专家 · ${expert!!.id} · 引用 ${expert.skillIds.size} 项技能"
    val source = if (skill != null) LegalLibrary.sourceFor(skill) else LegalLibrary.sourceFor(expert!!)
    val blocks = remember(body) { LegalMarkdownParser.parse(body) }

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = title, onBack = { state.pop() })
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 14.dp).padding(top = 8.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            // header
            Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(11.dp)) {
                Box(Modifier.size(44.dp).clip(RoundedCornerShape(11.dp)).background(tint.copy(alpha = 0.15f)), contentAlignment = Alignment.Center) {
                    SymbolIcon(symbol, tint, 21.dp)
                }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(title, color = MTheme.text, fontSize = 19.sp, fontWeight = FontWeight.SemiBold)
                    MCapsuleLabel(categoryName, tint)
                    Text(identifier, color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
            }
            // summary box
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(11.dp)).background(tint.copy(alpha = 0.08f))
                    .border(1.dp, tint.copy(alpha = 0.22f), RoundedCornerShape(11.dp)).padding(11.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top
            ) {
                SymbolIcon("text.quote", tint, 13.dp)
                Text(summary, color = MTheme.text.copy(alpha = 0.92f), fontSize = 12.sp, fontWeight = FontWeight.Medium, lineHeight = 18.sp)
            }

            if (expert != null) {
                Column(
                    Modifier.fillMaxWidth().mCard(padding = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        SymbolIcon("square.stack.3d.up.fill", tint, 12.dp)
                        Text("配套技能", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                        Text("${expert.skillIds.size} 项", color = MTheme.muted, fontSize = 9.sp, fontFamily = FontFamily.Monospace)
                    }
                    expert.skillIds.forEachIndexed { index, skillId ->
                        val name = expert.skillNames.getOrNull(index) ?: skillId
                        val linked = LegalLibrary.skill(skillId)
                        if (linked != null) {
                            Row(
                                Modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp)).background(MTheme.panelAlt.copy(alpha = 0.82f))
                                    .border(1.dp, MTheme.border, RoundedCornerShape(8.dp))
                                    .clickable { state.push(Route.LegalDetail("skill", linked.id)) }
                                    .padding(horizontal = 9.dp, vertical = 8.dp),
                                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)
                            ) {
                                Text(name, color = MTheme.text, fontSize = 11.5.sp, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
                                Text(linked.id, color = MTheme.muted, fontSize = 8.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MTheme.muted, modifier = Modifier.size(10.dp))
                            }
                        } else {
                            Text(name, color = MTheme.muted, fontSize = 11.sp)
                        }
                    }
                }
            }

            if (skill != null) {
                val hasFiles = skill.scripts.isNotEmpty() || skill.references.isNotEmpty() || skill.hasEvals
                if (hasFiles) {
                    Column(
                        Modifier.fillMaxWidth().mCard(padding = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(9.dp)
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            SymbolIcon("paperclip", tint, 11.dp)
                            Text("技能资源", color = MTheme.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                            Text("来自上游仓库的文件清单", color = MTheme.muted, fontSize = 9.5.sp)
                        }
                        if (skill.scripts.isNotEmpty()) ResourceGroup("脚本", "terminal", skill.scripts, tint)
                        if (skill.references.isNotEmpty()) ResourceGroup("参考资料", "books.vertical", skill.references, tint)
                        if (skill.scripts.isNotEmpty()) {
                            Text("脚本仅列出上游文件清单；涉及外部检索 API 或本地运行环境时，当前对话不会伪造执行结果。", color = MTheme.muted, fontSize = 9.5.sp, lineHeight = 14.sp)
                        }
                    }
                }
            }

            // Markdown body
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                blocks.forEach { block -> LegalMdBlockView(block, tint) }
            }

            // source footer
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(MTheme.panel)
                    .border(1.dp, MTheme.border, RoundedCornerShape(10.dp)).padding(11.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                SymbolIcon("shippingbox.fill", tint, 12.dp)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text("内容来源：${source.name}", color = MTheme.secondary, fontSize = 10.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text("${source.license} · 上游 ${source.commit.take(7)} · 规范正文已内置", color = MTheme.muted, fontSize = 8.5.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                Row(
                    Modifier.clip(RoundedCornerShape(6.dp)).clickable {
                        runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(source.url))) }.onFailure { state.showToast("无法打开链接") }
                    }.padding(4.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)
                ) {
                    Text("源仓库", color = tint, fontSize = 9.5.sp, fontWeight = FontWeight.SemiBold)
                    SymbolIcon("arrow.up.right", tint, 10.dp)
                }
            }
        }
        // action bar
        Box(Modifier.fillMaxWidth().height(1.dp).background(MTheme.border))
        Row(
            Modifier.fillMaxWidth().background(MTheme.bg).padding(horizontal = 14.dp, vertical = 9.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            BorderedActionButton("复制规范", {
                copyToClipboard(context, body)
                state.showToast("已复制规范")
            }, Modifier.weight(1f), tint = MTheme.secondary, symbol = "doc.on.doc")
            PrimaryActionButton("在对话中使用", {
                state.useLegalSkill(kind, id, title)
            }, Modifier.weight(1f))
        }
    }
}

@Composable
private fun ResourceGroup(title: String, symbol: String, files: List<String>, tint: Color) {
    Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            SymbolIcon(symbol, tint, 11.dp)
            Text(title, color = MTheme.secondary, fontSize = 10.5.sp, fontWeight = FontWeight.Medium)
            Text("${files.size}", color = MTheme.muted, fontSize = 8.5.sp, fontFamily = FontFamily.Monospace)
        }
        files.forEach { file ->
            Text(
                file, color = MTheme.text.copy(alpha = 0.78f), fontSize = 9.sp, fontFamily = FontFamily.Monospace,
                maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(6.dp)).background(MTheme.panelAlt.copy(alpha = 0.8f))
                    .padding(horizontal = 7.dp, vertical = 5.dp)
            )
        }
    }
}

@Composable
private fun LegalMdBlockView(block: LegalMdBlock, tint: Color) {
    when (block) {
        is LegalMdBlock.Heading -> {
            val text = stripInline(block.text)
            when (block.level) {
                1 -> Text(text, color = MTheme.text, fontSize = 19.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 4.dp).fillMaxWidth())
                2 -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(top = 8.dp)) {
                    Box(Modifier.width(3.dp).height(15.dp).clip(RoundedCornerShape(2.dp)).background(tint))
                    Text(text, color = MTheme.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                }
                3 -> Text(text, color = tint, fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 5.dp).fillMaxWidth())
                else -> Text(text, color = MTheme.text, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 3.dp).fillMaxWidth())
            }
        }
        is LegalMdBlock.Paragraph -> Text(stripInline(block.text), color = MTheme.text.copy(alpha = 0.88f), fontSize = 12.5.sp, lineHeight = 20.sp, modifier = Modifier.fillMaxWidth())
        is LegalMdBlock.MdList -> Column(Modifier.padding(vertical = 1.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            block.items.forEach { item ->
                Row(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.Top) {
                    Text(
                        item.marker, color = tint, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold,
                        textAlign = TextAlign.End, modifier = Modifier.widthIn(min = if (item.marker == "•") 9.dp else 22.dp)
                    )
                    Text(stripInline(item.text), color = MTheme.text.copy(alpha = 0.88f), fontSize = 12.5.sp, lineHeight = 19.sp, modifier = Modifier.weight(1f))
                }
            }
        }
        is LegalMdBlock.Quote -> Row(Modifier.padding(vertical = 3.dp), horizontalArrangement = Arrangement.spacedBy(9.dp), verticalAlignment = Alignment.Top) {
            Box(Modifier.width(3.dp).height(24.dp).clip(RoundedCornerShape(2.dp)).background(tint.copy(alpha = 0.65f)))
            Text(stripInline(block.text), color = MTheme.secondary, fontSize = 12.sp, lineHeight = 19.sp, modifier = Modifier.weight(1f))
        }
        is LegalMdBlock.Code -> Row(
            Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).clip(RoundedCornerShape(9.dp))
                .background(MTheme.codeBackground).border(1.dp, MTheme.border, RoundedCornerShape(9.dp)).padding(10.dp)
        ) {
            Text(block.code, color = MTheme.text.copy(alpha = 0.9f), fontSize = 10.5.sp, fontFamily = FontFamily.Monospace, lineHeight = 16.sp)
        }
        is LegalMdBlock.Divider -> Box(Modifier.fillMaxWidth().padding(vertical = 3.dp).height(1.dp).background(MTheme.border))
        is LegalMdBlock.Table -> LegalMdTableView(block.rows)
    }
}

@Composable
private fun LegalMdTableView(rows: List<List<String>>) {
    val columns = rows.maxOfOrNull { it.size } ?: 0
    if (columns == 0) return
    val widths: List<Dp> = (0 until columns).map { col ->
        val longest = rows.mapNotNull { row -> row.getOrNull(col) }.maxOfOrNull { cell ->
            cell.sumOf { ch -> if (ch.code > 0x2E80) 1.75 else 1.0 }
        } ?: 4.0
        (longest * 6.6 + 20.0).coerceIn(70.0, 220.0).dp
    }
    Row(
        Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).clip(RoundedCornerShape(8.dp))
            .border(1.dp, MTheme.border, RoundedCornerShape(8.dp))
    ) {
        Column {
            rows.forEachIndexed { rowIndex, row ->
                Row(
                    Modifier.background(
                        if (rowIndex == 0) MTheme.panelAlt.copy(alpha = 0.75f)
                        else if (rowIndex % 2 == 1) MTheme.panel.copy(alpha = 0.32f) else Color.Transparent
                    ),
                    verticalAlignment = Alignment.Top
                ) {
                    (0 until columns).forEach { col ->
                        Text(
                            stripInline(row.getOrNull(col) ?: ""),
                            color = if (rowIndex == 0) MTheme.text else MTheme.secondary,
                            fontSize = 10.5.sp,
                            fontWeight = if (rowIndex == 0) FontWeight.SemiBold else FontWeight.Normal,
                            lineHeight = 15.sp,
                            modifier = Modifier.width(widths[col]).padding(horizontal = 8.dp, vertical = 6.dp)
                        )
                        if (col < columns - 1) Box(Modifier.width(1.dp).height(30.dp).background(MTheme.border))
                    }
                }
                if (rowIndex < rows.lastIndex) Box(Modifier.fillMaxWidth().height(1.dp).background(MTheme.border))
            }
        }
    }
}
