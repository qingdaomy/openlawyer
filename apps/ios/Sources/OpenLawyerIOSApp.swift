import SwiftUI
import UIKit
import Combine

@main
struct OpenLawyerIOSApp: App {
    @StateObject private var state = MobileState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MobileRootView()
                .environmentObject(state)
                .environment(\.fontScale, CGFloat(state.fontSize.scale))
                .preferredColorScheme(state.appearance.colorScheme)
                .onAppear { state.applyAppearance() }
                .onChange(of: state.appearance) { _, _ in state.applyAppearance() }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                    state.syncNow()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { state.syncNow() }
                }
        }
    }
}

struct MobileRootView: View {
    @EnvironmentObject var state: MobileState

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $state.tab) {
                MobileDashboard()
                    .tabItem { Label("工作台", systemImage: "square.grid.2x2") }
                    .tag(MobileTab.dashboard)

                MobileTeam()
                    .tabItem { Label("对话", systemImage: "person.3") }
                    .tag(MobileTab.chat)
                    .badge(state.unreadThreads.isEmpty ? 0 : state.unreadThreads.count)

                MobileClients()
                    .tabItem { Label("客户", systemImage: "person.2") }
                    .tag(MobileTab.clients)

                MobileMe()
                    .tabItem { Label("我的", systemImage: "person.crop.circle") }
                    .tag(MobileTab.me)
            }
            .tint(MTheme.accent)

            if let toast = state.toast {
                Text(toast)
                    .scaledFont(size: 12, weight: .medium)
                    .foregroundStyle(MTheme.text)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(MTheme.panelAlt))
                    .overlay(Capsule().stroke(MTheme.border, lineWidth: 1))
                    .padding(.bottom, 72)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.18), value: state.toast)
        .background(MTheme.bg)
        .alert("连接失败", isPresented: Binding(
            get: { state.hubError != nil },
            set: { if !$0 { state.hubError = nil } }
        )) {
            Button("知道了", role: .cancel) { state.hubError = nil }
        } message: {
            Text(state.hubError ?? "")
        }
    }
}
