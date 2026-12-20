package com.openlawyer.android

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

object AboutInfo {
    const val version = "0.1.0"
    const val appName = "OpenLawyer"
    const val licenseName = "Apache License 2.0"
    const val authors = "Ross.Wang & Orik.Wang"
    const val location = "Tsingdao, China"
    const val gitURL = "https://github.com/qingdaomy/openlawyer"
    const val licenseURL = "https://github.com/qingdaomy/openlawyer/blob/main/LICENSE"
    const val introTitle = "本地优先的律师 AI 工作台"
    const val intro = "以客户、事项、日历与交付物为主线，AI 助理作为统一执行层；模型配置、敏感数据与工作文件都留在律师自己掌控的本机。"
    const val footerNote = "更多介绍后续补充"
}

@Composable
fun AboutScreen(state: AndroidState) {
    val context = LocalContext.current

    fun openURL(value: String) {
        runCatching {
            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(value)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }.onFailure { state.showToast("没有可用于打开链接的应用") }
    }

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "关于 OpenLawyer", onBack = { state.pop() })
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState())
                .padding(horizontal = 18.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Text(
                "Version ${AboutInfo.version}",
                color = MTheme.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.padding(top = 18.dp)
            )
            Text(
                "Released under the ${AboutInfo.licenseName}",
                color = MTheme.secondary, fontSize = 12.sp,
                modifier = Modifier.padding(top = 14.dp)
            )
            Text(
                AboutInfo.appName,
                color = MTheme.secondary.copy(alpha = 0.32f),
                fontSize = 40.sp,
                fontWeight = FontWeight.Black,
                letterSpacing = 1.sp,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().padding(top = 26.dp, bottom = 24.dp)
            )
            Text(AboutInfo.introTitle, color = MTheme.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            Text(
                AboutInfo.intro,
                color = MTheme.secondary, fontSize = 11.5.sp, lineHeight = 18.sp,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 7.dp)
            )
            Text(
                "Written by ${AboutInfo.authors}",
                color = MTheme.text, fontSize = 12.5.sp, fontWeight = FontWeight.Medium,
                modifier = Modifier.padding(top = 26.dp)
            )
            Text(
                AboutInfo.location,
                color = MTheme.secondary, fontSize = 12.5.sp,
                modifier = Modifier.padding(top = 12.dp)
            )

            Column(
                Modifier.fillMaxWidth().padding(top = 24.dp)
                    .clip(RoundedCornerShape(13.dp)).background(MTheme.panel)
                    .border(1.dp, MTheme.border, RoundedCornerShape(13.dp))
            ) {
                AboutLinkRow(
                    title = "Git 仓库",
                    value = AboutInfo.gitURL,
                    actionTitle = "打开",
                    tint = MTheme.accent,
                    onAction = { openURL(AboutInfo.gitURL) }
                )
                Box(Modifier.fillMaxWidth().padding(horizontal = 12.dp).height(1.dp).background(MTheme.border.copy(alpha = 0.7f)))
                AboutLinkRow(
                    title = "开源协议",
                    value = AboutInfo.licenseName,
                    actionTitle = "查看协议",
                    tint = MTheme.green,
                    onAction = { openURL(AboutInfo.licenseURL) }
                )
            }

            Text(
                "复制 Git 地址",
                color = MTheme.accent,
                fontSize = 11.5.sp,
                fontWeight = FontWeight.Medium,
                modifier = Modifier.padding(top = 16.dp)
                    .clip(CircleShape).background(MTheme.accent.copy(alpha = 0.11f))
                    .clickable {
                        copyToClipboard(context, AboutInfo.gitURL)
                        state.showToast("Git 地址已复制")
                    }
                    .padding(horizontal = 12.dp, vertical = 8.dp)
            )

            Text(
                AboutInfo.footerNote,
                color = MTheme.muted, fontSize = 10.sp,
                modifier = Modifier.padding(top = 20.dp, bottom = 34.dp)
            )
        }
    }
}

@Composable
private fun AboutLinkRow(
    title: String,
    value: String,
    actionTitle: String,
    tint: Color,
    onAction: () -> Unit,
) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(11.dp)
    ) {
        Box(
            Modifier.size(32.dp).clip(RoundedCornerShape(8.dp)).background(tint.copy(alpha = 0.12f)),
            contentAlignment = Alignment.Center
        ) { SymbolIcon(if (title.startsWith("Git")) "terminal" else "checkmark.seal", tint, 14.dp) }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, color = MTheme.text, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
            Text(
                value, color = MTheme.secondary, fontSize = 10.5.sp,
                maxLines = 1, overflow = TextOverflow.Ellipsis
            )
        }
        Text(
            actionTitle,
            color = MTheme.accent,
            fontSize = 11.sp,
            fontWeight = FontWeight.Medium,
            modifier = Modifier.clip(CircleShape).background(MTheme.accent.copy(alpha = 0.11f))
                .clickable(onClick = onAction)
                .padding(horizontal = 10.dp, vertical = 6.dp)
        )
    }
}
