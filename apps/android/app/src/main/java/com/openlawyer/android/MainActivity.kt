package com.openlawyer.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.core.view.WindowCompat

class MainActivity : ComponentActivity() {
    private lateinit var appState: AndroidState

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        appState = AndroidState(applicationContext)
        setContent {
            val state = appState
            val systemDark = isSystemInDarkTheme()
            val dark = when (state.appearance) {
                AppAppearance.LIGHT -> false
                AppAppearance.DARK -> true
                AppAppearance.SYSTEM -> systemDark
            }
            val colors = if (dark) DarkMColors else LightMColors
            val view = LocalView.current
            LaunchedEffect(dark) {
                val window = (view.context as? android.app.Activity)?.window
                if (window != null) {
                    WindowCompat.getInsetsController(window, view).isAppearanceLightStatusBars = !dark
                    WindowCompat.getInsetsController(window, view).isAppearanceLightNavigationBars = !dark
                }
            }
            CompositionLocalProvider(LocalMColors provides colors) {
                MaterialTheme(
                    colorScheme = if (dark) darkColorScheme(
                        primary = colors.accent,
                        onPrimary = colors.onAccent,
                        background = colors.bg,
                        onBackground = colors.text,
                        surface = colors.panel,
                        onSurface = colors.text,
                        surfaceVariant = colors.panelAlt,
                        onSurfaceVariant = colors.secondary,
                        outline = colors.border,
                    ) else lightColorScheme(
                        primary = colors.accent,
                        onPrimary = colors.onAccent,
                        background = colors.bg,
                        onBackground = colors.text,
                        surface = colors.panel,
                        onSurface = colors.text,
                        surfaceVariant = colors.panelAlt,
                        onSurfaceVariant = colors.secondary,
                        outline = colors.border,
                    )
                ) {
                    OpenLawyerRoot(state)
                }
            }
        }
    }
}

@Composable
private fun OpenLawyerRoot(state: AndroidState) {
    val route = state.routeStack.lastOrNull()
    BackHandler(enabled = route != null) {
        if (route is Route.Chat) {
            state.chatThread = "group"
        }
        state.pop()
    }

    Box(Modifier.fillMaxSize().background(MTheme.bg)) {
        Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))) {
            Box(
                Modifier.weight(1f).fillMaxWidth().then(
                    if (route != null) Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom))
                    else Modifier
                )
            ) {
                when (route) {
                    null -> when (state.tab) {
                        MobileTab.DASHBOARD -> DashboardScreen(state)
                        MobileTab.CHAT -> TeamScreen(state)
                        MobileTab.CLIENTS -> ClientsScreen(state)
                        MobileTab.ME -> MeScreen(state)
                    }
                    is Route.Chat -> ChatScreen(state, route.assistantId, route.isGroup)
                    Route.Approvals -> ApprovalsScreen(state)
                    is Route.ClientDetail -> ClientDetailScreen(state, route.contactId)
                    Route.Deliverables -> DeliverablesScreen(state)
                    Route.DeliverablesList -> DeliverablesListScreen(state)
                    is Route.Knowledge -> KnowledgeScreen(state, route.mode, route.query)
                    is Route.LegalDetail -> LegalDetailScreen(state, route.kind, route.id)
                    Route.Contracts -> ContractsScreen(state)
                    Route.Practice -> PracticeScreen(state)
                    is Route.ContractDetail -> ContractDetailScreen(state, route.template)
                    Route.Calendar -> CalendarScreen(state)
                    Route.Metrics -> SocialMetricsScreen(state)
                    Route.Settings -> SettingsScreen(state)
                    Route.ProfileEdit -> ProfileEditScreen(state)
                    Route.WorkTimeline -> WorkTimelineScreen(state)
                    Route.WorkDirectory -> WorkDirectoryScreen(state)
                    Route.About -> AboutScreen(state)
                }
            }
            if (route == null) {
                BottomTabBar(state)
            }
        }

        // Toast overlay
        val toast = state.toast
        if (toast != null) {
            Box(
                Modifier
                    .align(Alignment.BottomCenter)
                    .padding(bottom = if (route == null) 76.dp else 24.dp)
            ) {
                Text(
                    toast,
                    color = MTheme.text,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(MTheme.panelAlt)
                        .padding(horizontal = 14.dp, vertical = 9.dp)
                )
            }
        }
    }

    val error = state.hubError
    if (error != null) {
        AlertDialog(
            onDismissRequest = { state.hubError = null },
            containerColor = MTheme.panel,
            title = { Text("连接失败", color = MTheme.text, fontSize = 17.sp, fontWeight = FontWeight.SemiBold) },
            text = { Text(error, color = MTheme.secondary, fontSize = 13.sp, lineHeight = 19.sp) },
            confirmButton = {
                TextButton(onClick = { state.hubError = null }) {
                    Text("知道了", color = MTheme.accent)
                }
            }
        )
    }
}

@Composable
private fun BottomTabBar(state: AndroidState) {
    val items: List<Triple<MobileTab, String, ImageVector>> = listOf(
        Triple(MobileTab.DASHBOARD, "工作台", Icons.Rounded.GridView),
        Triple(MobileTab.CHAT, "对话", Icons.Rounded.Groups),
        Triple(MobileTab.CLIENTS, "客户", Icons.Rounded.People),
        Triple(MobileTab.ME, "我的", Icons.Rounded.AccountCircle),
    )
    Column(Modifier.fillMaxWidth().background(MTheme.panel).windowInsetsPadding(WindowInsets.navigationBars)) {
        Box(Modifier.fillMaxWidth().height(1.dp).background(MTheme.border))
        Row(
            Modifier.fillMaxWidth().height(56.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            items.forEach { (tab, title, icon) ->
                val selected = state.tab == tab
                val tint = if (selected) MTheme.accent else MTheme.muted
                Box(
                    Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .clickable { state.selectTab(tab) },
                    contentAlignment = Alignment.Center
                ) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Box {
                            Icon(icon, contentDescription = title, tint = tint, modifier = Modifier.size(23.dp))
                            if (tab == MobileTab.CHAT && state.unreadThreads.isNotEmpty()) {
                                Box(
                                    Modifier
                                        .align(Alignment.TopEnd)
                                        .offset(x = 8.dp, y = (-3).dp)
                                        .clip(CircleShape)
                                        .background(MTheme.red)
                                        .padding(horizontal = 4.dp, vertical = 1.dp)
                                ) {
                                    Text(
                                        state.unreadThreads.size.coerceAtMost(9).toString(),
                                        color = Color.White,
                                        fontSize = 8.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                }
                            }
                        }
                        Spacer(Modifier.height(2.dp))
                        Text(title, color = tint, fontSize = 10.sp, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal)
                    }
                }
            }
        }
    }
}
