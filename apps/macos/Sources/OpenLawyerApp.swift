import SwiftUI

@main
struct OpenLawyerApp: App {
    @StateObject private var app = AppState()
    @StateObject private var lock = AppLockController()
    @State private var showAbout = false

    var body: some Scene {
        WindowGroup {
            AppLockGate(lock: lock)
                .environmentObject(app)
                .environment(\.fontScale, CGFloat(app.fontSize.scale))
                .frame(minWidth: 1180, minHeight: 760)
                .preferredColorScheme(app.appearance.colorScheme)
                .onAppear { app.applyAppearance() }
                .onChange(of: app.appearance) { _, _ in app.applyAppearance() }
                .sheet(isPresented: $showAbout) {
                    AboutOpenLawyerSheet()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1360, height: 880)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("关于 OpenLawyer") {
                    showAbout = true
                }
            }
            CommandGroup(after: .newItem) {
                Button("打开对话") { app.section = .chat }
                    .keyboardShortcut("k", modifiers: .command)
                    .disabled(lock.isLocked || !app.onboardingComplete)
                Button("刷新简报") { app.refreshBrief() }
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(lock.isLocked || !app.onboardingComplete)
            }
            CommandMenu("安全") {
                Button("立即锁定 OpenLawyer") { lock.lockManually() }
                    .keyboardShortcut("l", modifiers: [.command, .control])
                    .disabled(lock.isLocked)
            }
        }
    }
}
