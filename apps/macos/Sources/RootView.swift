import SwiftUI

struct RootView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        ZStack(alignment: .bottom) {
            NavigationSplitView {
                SidebarView()
                    .navigationSplitViewColumnWidth(min: 208, ideal: 232, max: 268)
            } content: {
                ContentHubView()
                    .navigationSplitViewColumnWidth(min: 620, ideal: 780)
            } detail: {
                InspectorView()
                    .navigationSplitViewColumnWidth(min: 268, ideal: 304, max: 360)
            }
            .navigationSplitViewStyle(.balanced)

            if let toast = app.toast {
                Text(toast)
                    .scaledFont(size: 12, weight: .medium)
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(
                        Capsule(style: .continuous).fill(Theme.panelAlt)
                    )
                    .overlay(
                        Capsule(style: .continuous).stroke(Theme.border, lineWidth: 1)
                    )
                    .padding(.bottom, 22)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .background(Theme.bg)
        .animation(.easeOut(duration: 0.18), value: app.toast)
        .sheet(isPresented: $app.showAddContact) { AddContactSheet() }
        .sheet(isPresented: $app.showAddDocument) { AddDocumentSheet() }
        .sheet(isPresented: $app.showOutput) { OutputSheet() }
        .sheet(item: $app.runRecipe) { recipe in
            RunRecipeSheet(recipe: recipe)
        }
        .sheet(isPresented: $app.showWorkDocuments) {
            WorkDocumentsHistoryView()
                .environmentObject(app)
        }
        .sheet(item: $app.workbenchGeneration) { request in
            WorkbenchGenerationSheet(request: request)
                .environmentObject(app)
        }
        .alert("无法查看原文", isPresented: Binding(
            get: { app.articleNotice != nil },
            set: { if !$0 { app.articleNotice = nil } }
        )) {
            Button("知道了", role: .cancel) { app.articleNotice = nil }
        } message: {
            Text(app.articleNotice ?? "")
        }
    }
}

struct ContentHubView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        Group {
            switch app.section {
            case .dashboard:
                DashboardView()
            case .chat:
                ChatView()
            case .team:
                TeamView()
            case .clients:
                ClientsView()
            case .knowledge:
                KnowledgeView()
            case .practice:
                PracticeView()
            case .content:
                ContentHubViewContent()
            case .deliverables:
                DeliverablesView()
            case .settings:
                SettingsView()
            }
        }
        .id(app.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
    }
}
