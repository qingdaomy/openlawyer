import SwiftUI

@main
struct OpenLawyerIOSApp: App {
    @StateObject private var state = MobileState()

    var body: some Scene {
        WindowGroup {
            MobileRootView()
                .environmentObject(state)
                .preferredColorScheme(.dark)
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
                    .tabItem { Label("团队", systemImage: "person.3") }
                    .tag(MobileTab.team)

                MobileChat()
                    .tabItem { Label("对话", systemImage: "bubble.left.and.bubble.right") }
                    .tag(MobileTab.chat)

                MobileClients()
                    .tabItem { Label("客户", systemImage: "person.2") }
                    .tag(MobileTab.clients)

                MobileSettings()
                    .tabItem { Label("设置", systemImage: "gearshape") }
                    .tag(MobileTab.settings)
            }
            .tint(MTheme.accent)

            if let toast = state.toast {
                Text(toast)
                    .font(.system(size: 12, weight: .medium))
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
    }
}
