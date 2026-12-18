package com.openlawyer.android

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

@Composable
fun ProfileEditScreen(state: AndroidState) {
    var lawyerName by remember { mutableStateOf(state.settings.lawyerName) }
    var firmName by remember { mutableStateOf(state.settings.firmName) }
    val practiceAreas = remember {
        mutableStateListOf<String>().apply { addAll(state.settings.practiceAreas ?: emptyList()) }
    }
    val areas = listOf(
        "劳动纠纷", "婚姻家事", "公司商事", "刑事辩护",
        "知识产权", "房产纠纷", "债权债务", "交通事故",
        "继承", "行政诉讼", "企业顾问", "合规",
    )
    val context = LocalContext.current
    val avatarPicker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) {
            val bytes = runCatching { context.contentResolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull()
            if (bytes != null) state.updateAvatar(bytes) else state.showToast("读取图片失败")
        }
    }

    Column(Modifier.fillMaxSize().background(MTheme.bg)) {
        OLTopBar(title = "个人资料", onBack = { state.pop() }, trailing = {
            TopTextButton("保存") {
                state.settings = state.settings.copy(
                    lawyerName = lawyerName.trim().ifEmpty { "律师" },
                    firmName = firmName.trim(),
                    practiceAreas = practiceAreas.sorted(),
                )
                state.saveSettings()
                state.pop()
            }
        })
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Box(Modifier.fillMaxWidth().padding(vertical = 4.dp), contentAlignment = Alignment.Center) {
                Box(
                    Modifier.size(92.dp).clickable { avatarPicker.launch("image/*") },
                    contentAlignment = Alignment.Center
                ) {
                    Box(
                        Modifier.size(88.dp).clip(CircleShape).background(MTheme.accentSoft)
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
                            Text(
                                (lawyerName.trim().ifEmpty { "律师" }).take(1),
                                color = MTheme.accent, fontSize = 30.sp, fontWeight = FontWeight.SemiBold
                            )
                        }
                    }
                    Box(
                        Modifier.align(Alignment.BottomEnd).size(26.dp).clip(CircleShape)
                            .background(MTheme.accent).border(2.dp, MTheme.bg, CircleShape),
                        contentAlignment = Alignment.Center
                    ) { SymbolIcon("arrow.up.right", MTheme.onAccent, 12.dp) }
                }
            }

            FormSection("个人资料") {
                FormTextField(lawyerName, { lawyerName = it }, "称呼")
                FormDivider()
                FormTextField(firmName, { firmName = it }, "律所 / 团队")
                FormDivider()
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
                    Text("执业方向（可多选）", color = MTheme.secondary, fontSize = 11.sp)
                    areas.chunked(3).forEach { row ->
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            row.forEach { area ->
                                val selected = practiceAreas.contains(area)
                                Row(
                                    Modifier.weight(1f).clip(RoundedCornerShape(7.dp))
                                        .background(if (selected) MTheme.accent.copy(alpha = 0.16f) else MTheme.panelAlt)
                                        .border(1.dp, if (selected) MTheme.accent.copy(alpha = 0.4f) else MTheme.border, RoundedCornerShape(7.dp))
                                        .clickable { if (selected) practiceAreas.remove(area) else practiceAreas.add(area) }
                                        .padding(horizontal = 8.dp, vertical = 6.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.Center
                                ) {
                                    if (selected) {
                                        Icon(Icons.Rounded.Check, contentDescription = null, tint = MTheme.text, modifier = Modifier.size(10.dp))
                                        Spacer(Modifier.width(3.dp))
                                    }
                                    Text(area, color = if (selected) MTheme.text else MTheme.secondary, fontSize = 10.sp, maxLines = 1)
                                }
                            }
                            repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
                        }
                    }
                }
            }
            Spacer(Modifier.height(20.dp))
        }
    }
}
