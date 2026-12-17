package com.openlawyer.android

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

// MARK: - Appearance

enum class AppAppearance(val raw: String) {
    LIGHT("light"),
    DARK("dark"),
    SYSTEM("system");

    val title: String get() = when (this) {
        LIGHT -> "浅色模式"
        DARK -> "深色模式"
        SYSTEM -> "跟随系统"
    }
    val detail: String get() = when (this) {
        LIGHT -> "明亮背景，适合白天和强光环境"
        DARK -> "深色背景，适合夜间和长时间阅读"
        SYSTEM -> "跟随系统外观自动切换"
    }

    companion object {
        fun from(raw: String?): AppAppearance = entries.firstOrNull { it.raw == raw } ?: DARK
    }
}

data class MColors(
    val bg: Color,
    val panel: Color,
    val panelAlt: Color,
    val border: Color,
    val text: Color,
    val secondary: Color,
    val muted: Color,
    val accent: Color,
    val accentSoft: Color,
    val onAccent: Color,
    val codeBackground: Color,
    val green: Color,
    val amber: Color,
    val red: Color,
    val teal: Color,
    val purple: Color,
)

val LightMColors = MColors(
    bg = Color(0xFFF4F5F8),
    panel = Color(0xFFFFFFFF),
    panelAlt = Color(0xFFF1F3F7),
    border = Color(0xFFDDE2EA),
    text = Color(0xFF161A22),
    secondary = Color(0xFF4E5A6B),
    muted = Color(0xFF6F7A8C),
    accent = Color(0xFF4A5FD6),
    accentSoft = Color(0xFF4A5FD6).copy(alpha = 0.14f),
    onAccent = Color(0xFFFFFFFF),
    codeBackground = Color(0xFFF1F3F7),
    green = Color(0xFF1F8F5F),
    amber = Color(0xFFB37414),
    red = Color(0xFFCF4038),
    teal = Color(0xFF1A8A84),
    purple = Color(0xFF7356CC),
)

val DarkMColors = MColors(
    bg = Color(0xFF0C0D10),
    panel = Color(0xFF15181E),
    panelAlt = Color(0xFF1A1E26),
    border = Color(0xFF242A34),
    text = Color(0xFFE7EAF0),
    secondary = Color(0xFF8D95A5),
    muted = Color(0xFF5C6474),
    accent = Color(0xFF8B9DFF),
    accentSoft = Color(0xFF8B9DFF).copy(alpha = 0.14f),
    onAccent = Color(0xFF0B0D12),
    codeBackground = Color(0xFF0A0C10),
    green = Color(0xFF6FD39A),
    amber = Color(0xFFE3B341),
    red = Color(0xFFF0736A),
    teal = Color(0xFF5FC8C2),
    purple = Color(0xFFB49BFF),
)

val LocalMColors = staticCompositionLocalOf { DarkMColors }

object MTheme {
    val bg: Color @Composable get() = LocalMColors.current.bg
    val panel: Color @Composable get() = LocalMColors.current.panel
    val panelAlt: Color @Composable get() = LocalMColors.current.panelAlt
    val border: Color @Composable get() = LocalMColors.current.border
    val text: Color @Composable get() = LocalMColors.current.text
    val secondary: Color @Composable get() = LocalMColors.current.secondary
    val muted: Color @Composable get() = LocalMColors.current.muted
    val accent: Color @Composable get() = LocalMColors.current.accent
    val accentSoft: Color @Composable get() = LocalMColors.current.accentSoft
    val onAccent: Color @Composable get() = LocalMColors.current.onAccent
    val codeBackground: Color @Composable get() = LocalMColors.current.codeBackground
    val green: Color @Composable get() = LocalMColors.current.green
    val amber: Color @Composable get() = LocalMColors.current.amber
    val red: Color @Composable get() = LocalMColors.current.red
    val teal: Color @Composable get() = LocalMColors.current.teal
    val purple: Color @Composable get() = LocalMColors.current.purple
}

fun accentForRole(roleKey: String): Color = when (roleKey) {
    "chief" -> Color(0xFF8B9DFF)
    "content" -> Color(0xFFE3B341)
    "client" -> Color(0xFF6FD39A)
    "document" -> Color(0xFFB49BFF)
    "schedule" -> Color(0xFF5FC8C2)
    "intel" -> Color(0xFFF0736A)
    else -> Color(0xFF8D95A5)
}

@Composable
fun mAccentForRole(roleKey: String): Color = when (roleKey) {
    "chief" -> MTheme.accent
    "content" -> MTheme.amber
    "client" -> MTheme.green
    "document" -> MTheme.purple
    "schedule" -> MTheme.teal
    "intel" -> MTheme.red
    else -> MTheme.secondary
}

@Composable
fun Modifier.mCard(padding: Dp = 14.dp, radius: Dp = 14.dp): Modifier =
    this
        .clip(RoundedCornerShape(radius))
        .background(MTheme.panel)
        .border(1.dp, MTheme.border, RoundedCornerShape(radius))
        .padding(padding)

fun roleLabel(roleKey: String): String = when (roleKey) {
    "chief" -> "总控 · Chief of Staff"
    "content" -> "内容 · Content"
    "client" -> "客户 · CRM"
    "document" -> "文书 · Documents"
    "schedule" -> "日程 · Scheduling"
    "intel" -> "资讯 · Intelligence"
    else -> roleKey
}

fun roleTitle(roleKey: String): String = when (roleKey) {
    "chief" -> "总控 · 调度与汇总"
    "content" -> "内容 · 选题、文案、成片、发布"
    "client" -> "客户 · 档案、维护周期、交付"
    "document" -> "文书 · 合同、意见、校验"
    "schedule" -> "日程 · 预约、期限、今日安排"
    "intel" -> "资讯 · 法规、案例、热点"
    else -> roleKey
}

fun eventKindLabel(kind: String): String = when (kind) {
    "schedule" -> "日程"
    "content" -> "内容"
    "client" -> "客户"
    "document" -> "文书"
    "intel" -> "资讯"
    else -> "工作"
}

@Composable
fun eventTint(kind: String): Color = when (kind) {
    "schedule" -> MTheme.teal
    "content" -> MTheme.amber
    "client" -> MTheme.green
    "document" -> MTheme.purple
    "intel" -> MTheme.red
    else -> MTheme.secondary
}
