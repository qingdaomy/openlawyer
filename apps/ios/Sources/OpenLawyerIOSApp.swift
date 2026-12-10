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
                    .tabItem { Label("对话", systemImage: "person.3") }
                    .tag(MobileTab.chat)

                MobileClients()
                    .tabItem { Label("客户", systemImage: "person.2") }
                    .tag(MobileTab.clients)

                NavigationStack {
                    MobileCalendarView()
                        .environmentObject(state)
                }
                .tabItem { Label("日历", systemImage: "calendar") }
                .tag(MobileTab.calendar)

                MobileMe()
                    .tabItem { Label("我的", systemImage: "person.crop.circle") }
                    .tag(MobileTab.me)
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
