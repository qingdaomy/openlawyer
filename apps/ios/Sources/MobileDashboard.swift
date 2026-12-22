import SwiftUI
import OpenLawyerCore

private enum PlusAction {
    case scan
    case qr
    case record
}

struct MobileDashboard: View {
    @EnvironmentObject var state: MobileState
    @State private var showApprovals = false
    @State private var showAddContact = false
    @State private var sectionOrder = MobileWorkbenchOrderStore.load()
    @State private var showOrderEditor = false
    @State private var quickEntryIDs = MobileQuickEntryStore.load()
    @State private var showQuickEntryEditor = false
    @State private var smartDestination: MobileSmartDestination?
    @State private var showPlusMenu = false
    @State private var showDocumentScanner = false
    @State private var showQRScanner = false
    @State private var showRecordModeSheet = false
    @State private var pendingPlusAction: PlusAction?
    @State private var pendingRecordMode: MobileRecordingMode?
    @State private var recordingMode: MobileRecordingMode?

    private var calendar: Calendar { Calendar.current }

    private var greeting: String {
        let hour = calendar.component(.hour, from: Date())
        switch hour {
        case 5..<11: return "上午好"
        case 11..<13: return "中午好"
        case 13..<18: return "下午好"
        case 18..<23: return "晚上好"
        default: return "夜深了"
        }
    }

    private var lawyerName: String {
        let trimmed = state.settings.lawyerName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "律师" : trimmed
    }

    private var todayEvents: [WorkEvent] {
        state.events
            .filter { $0.status != "cancelled" && calendar.isDateInToday($0.start) }
            .sorted { $0.start < $1.start }
    }

    private var nextEvent: WorkEvent? {
        let now = Date()
        return state.events
            .filter { $0.status != "cancelled" && $0.end >= now }
            .sorted { $0.start < $1.start }
            .first
    }

    private var maintenanceContacts: [Contact] {
        let end = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: Date())) ?? Date()
        return state.contacts
            .filter { ($0.nextFollowupAt ?? .distantFuture) <= end }
            .sorted { ($0.nextFollowupAt ?? .distantFuture) < ($1.nextFollowupAt ?? .distantFuture) }
    }

    private var activeMatters: [Matter] {
        state.matters.filter(\.isActive)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    greetingHeader
                    quickEntries

                    ForEach(sectionOrder) { section in
                        sectionView(section)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 100)
            }
            .background(MTheme.bg)
            .refreshable { await refresh() }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $smartDestination) { destination in
                switch destination {
                case .knowledge(let mode, let query):
                    MobileKnowledge(initialMode: mode, initialQuery: query)
                        .environmentObject(state)
                case .calendar:
                    MobileCalendarView()
                        .environmentObject(state)
                case .deliverables:
                    MobileDeliverables()
                        .environmentObject(state)
                }
            }
            .sheet(isPresented: $showApprovals) {
                NavigationStack {
                    MobileApprovalsList()
                        .environmentObject(state)
                }
            }
            .sheet(isPresented: $showAddContact) {
                MobileAddContactSheet()
                    .environmentObject(state)
            }
            .sheet(isPresented: $showOrderEditor) {
                MobileWorkbenchOrderSheet(order: $sectionOrder) {
                    MobileWorkbenchOrderStore.save(sectionOrder)
                }
            }
            .sheet(isPresented: $showQuickEntryEditor) {
                MobileQuickEntryEditorSheet(selection: $quickEntryIDs)
                    .environmentObject(state)
            }
            .sheet(isPresented: $showPlusMenu, onDismiss: {
                switch pendingPlusAction {
                case .scan: showDocumentScanner = true
                case .qr: showQRScanner = true
                case .record: showRecordModeSheet = true
                case nil: break
                }
                pendingPlusAction = nil
            }) {
                MobilePlusMenuSheet(
                    onScan: {
                        pendingPlusAction = .scan
                        showPlusMenu = false
                    },
                    onQR: {
                        pendingPlusAction = .qr
                        showPlusMenu = false
                    },
                    onRecord: {
                        pendingPlusAction = .record
                        showPlusMenu = false
                    }
                )
                .presentationDetents([.height(252)])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showRecordModeSheet, onDismiss: {
                if let mode = pendingRecordMode {
                    pendingRecordMode = nil
                    recordingMode = mode
                }
            }) {
                MobileRecordModeSheet { mode in
                    pendingRecordMode = mode
                    showRecordModeSheet = false
                }
                .presentationDetents([.height(260)])
                .presentationDragIndicator(.visible)
            }
            .fullScreenCover(item: $recordingMode) { mode in
                MobileRecordingFlow(mode: mode)
                    .environmentObject(state)
            }
            .fullScreenCover(isPresented: $showDocumentScanner) {
                MobileScanFlow()
                    .environmentObject(state)
            }
            .fullScreenCover(isPresented: $showQRScanner) {
                QRScannerSheet { code in
                    state.pair(with: code)
                }
            }
            .onAppear {
                Task {
                    await state.loadMetrics()
                    await state.loadDeliverables()
                    await state.loadContracts()
                    await state.loadAvatarFromHub()
                }
            }
        }
    }

    @ViewBuilder
    private func sectionView(_ section: MobileWorkbenchSection) -> some View {
        switch section {
        case .smartSearch:
            MobileSmartSearchSection(
                onOpenOrder: { showOrderEditor = true },
                onNavigate: { smartDestination = $0 }
            )
        case .overview:
            overviewSection
        case .content:
            contentSection
        case .knowledge:
            knowledgeSection
        case .schedule:
            if !todayEvents.isEmpty || !maintenanceContacts.isEmpty {
                scheduleSection
            }
        }
    }

    private var overviewSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            MobileWorkbenchSectionTitle(
                title: "今日概览",
                symbol: "square.grid.2x2.fill",
                tint: MTheme.teal,
                onLongPress: { showOrderEditor = true }
            )
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                spacing: 12
            ) {
                NavigationLink {
                    MobileCalendarView()
                        .environmentObject(state)
                } label: {
                    MobileDashboardStat(
                        symbol: "calendar",
                        tint: MTheme.teal,
                        value: "\(todayEvents.count)",
                        title: "今日日程",
                        detail: nextEvent.map { "下一项 \($0.start.formatted(date: .omitted, time: .shortened))" } ?? "暂无安排"
                    )
                }
                .buttonStyle(.plain)

                Button {
                    state.tab = .clients
                } label: {
                    MobileDashboardStat(
                        symbol: "person.crop.circle.badge.clock",
                        tint: maintenanceContacts.contains(where: { $0.isFollowupDue }) ? MTheme.amber : MTheme.green,
                        value: "\(maintenanceContacts.count)",
                        title: "本周待维护",
                        detail: maintenanceContacts.isEmpty ? "暂无到期" : "位客户"
                    )
                }
                .buttonStyle(.plain)

                Button {
                    state.tab = .clients
                } label: {
                    MobileDashboardStat(
                        symbol: "briefcase",
                        tint: MTheme.accent,
                        value: "\(activeMatters.count)",
                        title: "在办事项",
                        detail: activeMatters.first?.title ?? "暂无"
                    )
                }
                .buttonStyle(.plain)

                Button {
                    showApprovals = true
                } label: {
                    MobileDashboardStat(
                        symbol: "checkmark.shield",
                        tint: MTheme.amber,
                        value: "\(state.pending.count)",
                        title: "待审批",
                        detail: state.pending.first?.title ?? "没有待处理"
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var contentSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            MobileWorkbenchSectionTitle(
                title: "内容获客",
                symbol: "megaphone.fill",
                tint: MTheme.amber,
                onLongPress: { showOrderEditor = true }
            )
            MobileWorkbenchMediaDataCard()
            MobileWorkbenchTopicsCard()
            MobileWorkbenchLeadsCard(showAddContact: $showAddContact)
        }
    }

    private var knowledgeSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            MobileWorkbenchSectionTitle(
                title: "知识与技能",
                symbol: "books.vertical.fill",
                tint: MTheme.teal,
                onLongPress: { showOrderEditor = true }
            )
            MobileWorkbenchKnowledgeSearchCard()
            MobileWorkbenchCommonSkillsCard()
        }
    }

    private var scheduleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            MobileWorkbenchSectionTitle(
                title: "今日安排",
                symbol: "calendar.badge.clock",
                tint: MTheme.teal,
                onLongPress: { showOrderEditor = true }
            )

            if !todayEvents.isEmpty {
                VStack(spacing: 10) {
                    ForEach(todayEvents) { event in
                        HStack(alignment: .top, spacing: 11) {
                            Button {
                                var updated = event
                                updated.status = event.isDone ? "scheduled" : "done"
                                state.updateEvent(updated)
                            } label: {
                                Image(systemName: event.isDone ? "checkmark.circle.fill" : "circle")
                                    .scaledFont(size: 16)
                                    .foregroundStyle(event.isDone ? MTheme.green : MTheme.muted)
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(event.title)
                                    .scaledFont(size: 12.5, weight: .medium)
                                    .foregroundStyle(event.isDone ? MTheme.muted : MTheme.text)
                                    .strikethrough(event.isDone)
                                HStack(spacing: 6) {
                                    Text("\(event.start.formatted(date: .omitted, time: .shortened))–\(event.end.formatted(date: .omitted, time: .shortened))")
                                        .scaledMono(9)
                                        .foregroundStyle(MTheme.secondary)
                                    if let contact = state.contacts.first(where: { $0.id == event.contactId }) {
                                        Text(contact.name)
                                            .scaledFont(size: 10)
                                            .foregroundStyle(MTheme.accent)
                                    }
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .mCard(padding: 13)
                    }
                }
            }

            if !maintenanceContacts.isEmpty {
                VStack(spacing: 10) {
                    ForEach(maintenanceContacts.prefix(6)) { contact in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(contact.name)
                                    .scaledFont(size: 12.5, weight: .medium)
                                    .foregroundStyle(MTheme.text)
                                Text("每 \(contact.followupCycleDays) 天维护 · \(contact.isFollowupDue ? "已到期" : (contact.nextFollowupAt?.formatted(date: .abbreviated, time: .omitted) ?? "—"))")
                                    .scaledMono(9)
                                    .foregroundStyle(contact.isFollowupDue ? MTheme.amber : MTheme.muted)
                            }
                            Spacer()
                            Button("已联系") {
                                state.recordContact(contact, note: "手机端快捷记录")
                            }
                            .scaledFont(size: 11, weight: .medium)
                            .foregroundStyle(MTheme.accent)
                        }
                        .mCard(padding: 13)
                    }
                }
            }
        }
    }

    private var greetingHeader: some View {
        HStack(spacing: 12) {
            ZStack {
                if let image = state.avatarImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Circle().fill(MTheme.accentSoft)
                    Text(String(lawyerName.prefix(1)))
                        .scaledFont(size: 18, weight: .semibold)
                        .foregroundStyle(MTheme.accent)
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(Circle())
            .overlay(Circle().stroke(MTheme.border, lineWidth: 1))

            VStack(alignment: .leading, spacing: 4) {
                Text("\(greeting)，\(lawyerName)")
                    .scaledFont(size: 23, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                Text(Date().formatted(.dateTime.month(.wide).day().weekday(.wide)))
                    .scaledFont(size: 11.5)
                    .foregroundStyle(MTheme.secondary)
            }
            Spacer(minLength: 0)

            Button {
                showPlusMenu = true
            } label: {
                Image(systemName: "plus")
                    .scaledFont(size: 17, weight: .semibold)
                    .foregroundStyle(MTheme.accent)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(MTheme.panel))
                    .overlay(Circle().stroke(MTheme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("添加")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private var quickEntries: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(quickEntryIDs) { entry in
                    quickEntryView(entry)
                }
                Button {
                    showQuickEntryEditor = true
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "ellipsis.circle.fill")
                            .scaledFont(size: 15, weight: .medium)
                            .foregroundStyle(MTheme.secondary)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(MTheme.panelAlt))
                            .overlay(Circle().stroke(MTheme.border, lineWidth: 1))
                        Text("更多")
                            .scaledFont(size: 10.5, weight: .medium)
                            .foregroundStyle(MTheme.secondary)
                            .lineLimit(1)
                    }
                    .frame(width: 70, alignment: .center)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("更多快捷入口")
            }
            .padding(.horizontal, 2)
        }
    }

    @ViewBuilder
    private func quickEntryView(_ entry: MobileQuickEntryID) -> some View {
        switch entry {
        case .ask:
            MobileQuickEntry(title: entry.title, symbol: entry.symbol, tint: entry.tint) {
                state.openChat(threadId: "group")
            }
        case .clients:
            MobileQuickEntry(title: entry.title, symbol: entry.symbol, tint: entry.tint) {
                state.tab = .clients
            }
        case .calendar:
            NavigationLink {
                MobileCalendarView().environmentObject(state)
            } label: {
                MobileQuickEntryLabel(title: entry.title, symbol: entry.symbol, tint: entry.tint)
            }
            .buttonStyle(.plain)
        case .practice:
            NavigationLink {
                MobilePractice().environmentObject(state)
            } label: {
                MobileQuickEntryLabel(title: entry.title, symbol: entry.symbol, tint: entry.tint)
            }
            .buttonStyle(.plain)
        case .knowledge:
            NavigationLink {
                MobileKnowledge().environmentObject(state)
            } label: {
                MobileQuickEntryLabel(title: entry.title, symbol: entry.symbol, tint: entry.tint)
            }
            .buttonStyle(.plain)
        case .content:
            MobileQuickEntry(title: entry.title, symbol: entry.symbol, tint: entry.tint) {
                let contentId = state.assistants.first { $0.roleKey == "content" }?.id ?? "content"
                state.selectedAssistantID = contentId
                state.openChat(threadId: contentId)
            }
        case .contracts:
            NavigationLink {
                MobileContracts().environmentObject(state)
            } label: {
                MobileQuickEntryLabel(title: entry.title, symbol: entry.symbol, tint: entry.tint)
            }
            .buttonStyle(.plain)
        case .workDirectory:
            NavigationLink {
                MobileWorkDirectoryView().environmentObject(state)
            } label: {
                MobileQuickEntryLabel(title: entry.title, symbol: entry.symbol, tint: entry.tint)
            }
            .buttonStyle(.plain)
        case .deliverables:
            NavigationLink {
                MobileDeliverables().environmentObject(state)
            } label: {
                MobileQuickEntryLabel(title: entry.title, symbol: entry.symbol, tint: entry.tint)
            }
            .buttonStyle(.plain)
        case .metrics:
            NavigationLink {
                MobileSocialMetrics().environmentObject(state)
            } label: {
                MobileQuickEntryLabel(title: entry.title, symbol: entry.symbol, tint: entry.tint)
            }
            .buttonStyle(.plain)
        }
    }

    private func refresh() async {
        if state.hubConnected {
            await state.refreshFromHub()
            await state.loadMetrics()
            await state.loadDeliverables(force: true)
            await state.loadContracts()
        } else {
            state.reload()
        }
        state.toast = "已刷新"
    }
}

struct DashboardEntryCard: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String
    let badge: String

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: symbol)
                .scaledFont(size: 16, weight: .medium)
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(Circle().fill(tint.opacity(0.13)))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .scaledFont(size: 13.5, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                Text(detail)
                    .scaledFont(size: 10.5)
                    .foregroundStyle(MTheme.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Text(badge)
                .scaledMono(9)
                .foregroundStyle(tint)
            Image(systemName: "chevron.right")
                .scaledFont(size: 10, weight: .semibold)
                .foregroundStyle(MTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mCard(padding: 13)
        .contentShape(Rectangle())
    }
}

struct MobileApprovalsList: View {
    @EnvironmentObject var state: MobileState
    @State private var selectedApproval: Approval?
    @State private var selectedSection: BriefSection?
    @State private var showApprovals = false

    private var handled: [Approval] {
        state.approvals.filter { !$0.isPending }.prefix(12).map { $0 }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if state.pending.isEmpty {
                    Text("没有待审批事项")
                        .scaledFont(size: 12)
                        .foregroundStyle(MTheme.muted)
                        .frame(maxWidth: .infinity, minHeight: 120)
                        .mCard()
                } else {
                    ForEach(state.pending) { approval in
                        approvalRow(approval)
                    }
                }

                if !handled.isEmpty {
                    Text("最近处理")
                        .scaledFont(size: 12, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                        .padding(.top, 4)
                    ForEach(handled) { approval in
                        approvalRow(approval)
                    }
                }
            }
            .padding(14)
        }
        .background(MTheme.bg)
        .navigationTitle("待审批")
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            if state.hubConnected { await state.refreshFromHub() }
        }
        .sheet(item: $selectedApproval) { approval in
            ApprovalDetailSheet(approval: approval)
                .environmentObject(state)
        }
    }

    private func approvalRow(_ approval: Approval) -> some View {
        Button {
            selectedApproval = approval
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: kindSymbol(approval.kind))
                    .scaledFont(size: 12, weight: .medium)
                    .foregroundStyle(approval.isPending ? MTheme.amber : MTheme.muted)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill((approval.isPending ? MTheme.amber : MTheme.muted).opacity(0.12)))

                VStack(alignment: .leading, spacing: 4) {
                    Text(approval.title)
                        .scaledFont(size: 12.5, weight: .medium)
                        .foregroundStyle(MTheme.text)
                        .multilineTextAlignment(.leading)
                    Text(approval.detail)
                        .scaledFont(size: 11)
                        .foregroundStyle(MTheme.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text("完成时间：\(approval.createdAt.formatted(date: .abbreviated, time: .shortened))")
                        .scaledMono(9)
                        .foregroundStyle(MTheme.muted)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .scaledFont(size: 10, weight: .semibold)
                    .foregroundStyle(MTheme.muted)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mCard(padding: 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func kindSymbol(_ kind: String) -> String {
        switch kind {
        case "email": return "envelope"
        case "publish": return "paperplane"
        case "message": return "bubble.left"
        default: return "checkmark.shield"
        }
    }
}

struct ApprovalDetailSheet: View {
    let approval: Approval
    @EnvironmentObject var state: MobileState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        Text(kindLabel)
                            .scaledMono(9)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(MTheme.amber.opacity(0.14)))
                            .foregroundStyle(MTheme.amber)
                        Spacer()
                        Text("完成时间：\(approval.createdAt.formatted(date: .abbreviated, time: .shortened))")
                            .scaledMono(9)
                            .foregroundStyle(MTheme.muted)
                    }

                    Text(approval.title)
                        .scaledFont(size: 20, weight: .semibold)
                        .foregroundStyle(MTheme.text)

                    Text(approval.detail)
                        .scaledFont(size: 13)
                        .foregroundStyle(MTheme.secondary)
                        .lineSpacing(5)

                    Divider().overlay(MTheme.border)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("处理说明")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(MTheme.text)
                        Text("批准后由对应助理执行；驳回后动作不会发生。所有决定都会写入审计记录。")
                            .scaledFont(size: 11)
                            .foregroundStyle(MTheme.secondary)
                            .lineSpacing(4)
                    }

                    if state.hubConnected {
                        Text("当前连接：Mac Hub")
                            .scaledMono(9)
                            .foregroundStyle(MTheme.green)
                    } else {
                        Text("未连接 Mac，决定仅保存在本机")
                            .scaledMono(9)
                            .foregroundStyle(MTheme.muted)
                    }
                }
                .padding(20)
            }
            .background(MTheme.bg)
            .navigationTitle("审批详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    Button("驳回") {
                        state.decide(approval, status: "rejected")
                        dismiss()
                    }
                    .scaledFont(size: 14, weight: .medium)
                    .foregroundStyle(MTheme.red)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(RoundedRectangle(cornerRadius: 11).fill(MTheme.red.opacity(0.14)))

                    Button("批准") {
                        state.decide(approval, status: "approved")
                        dismiss()
                    }
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(MTheme.onAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(RoundedRectangle(cornerRadius: 11).fill(MTheme.accent))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(MTheme.bg)
            }
        }
    }

    private var kindLabel: String {
        switch approval.kind {
        case "email": return "邮件"
        case "publish": return "发布"
        case "message": return "消息"
        default: return "动作"
        }
    }
}


struct BriefDetailSheet: View {
    let section: BriefSection
    @EnvironmentObject var state: MobileState
    @Environment(\.dismiss) private var dismiss

    private var contentName: String {
        state.assistants.first { $0.roleKey == "content" }?.name ?? "内容助理"
    }

    private var tint: Color {
        switch section.kind {
        case "intel": return MTheme.red
        case "content": return MTheme.accent
        case "goal": return MTheme.purple
        default: return MTheme.secondary
        }
    }

    private var symbol: String {
        switch section.kind {
        case "intel": return "antenna.radiowaves.left.and.right"
        case "content": return "play.rectangle"
        case "goal": return "target"
        default: return "doc.text"
        }
    }

    private var lines: [String] {
        section.body
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Image(systemName: symbol)
                            .scaledFont(size: 18, weight: .medium)
                            .foregroundStyle(tint)
                            .frame(width: 42, height: 42)
                            .background(Circle().fill(tint.opacity(0.13)))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(section.title)
                                .scaledFont(size: 17, weight: .semibold)
                                .foregroundStyle(MTheme.text)
                            Text(kindLabel)
                                .scaledMono(9)
                                .foregroundStyle(tint)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mCard()

                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                            HStack(alignment: .top, spacing: 8) {
                                Text("\(index + 1)")
                                    .scaledMono(9)
                                    .foregroundStyle(tint)
                                    .frame(width: 18, alignment: .leading)
                                Text(line)
                                    .scaledFont(size: 12)
                                    .foregroundStyle(MTheme.secondary)
                                    .lineSpacing(3)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if index < lines.count - 1 {
                                Divider().overlay(MTheme.border)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mCard()

                    Button {
                        askAssistant()
                    } label: {
                        Label(actionTitle, systemImage: "paperplane")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(tint)

                    Button {
                        UIPasteboard.general.string = section.body
                        state.show(ToastText: "已复制")
                    } label: {
                        Label("复制内容", systemImage: "doc.on.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Text("详情来自每日简报。需要来源链接或进一步核实，可交给对应助理继续。")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(MTheme.muted)
                }
                .padding(14)
            }
            .background(MTheme.bg)
            .navigationTitle("详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private var kindLabel: String {
        switch section.kind {
        case "intel": return "资讯 · 小讯"
        case "content": return "内容 · \(contentName)"
        case "goal": return "目标进度"
        default: return section.kind
        }
    }

    private var actionTitle: String {
        switch section.kind {
        case "intel": return "让小讯补全来源并核实"
        case "content": return "继续推进今日内容"
        case "goal": return "让小律分析目标差距"
        default: return "交给助理继续"
        }
    }

    private func askAssistant() {
        let prompt: String
        switch section.kind {
        case "intel":
            prompt = "请核实以下资讯的来源、发布时间和现行有效性，并补全可点击来源：\n\(section.body)"
        case "content":
            prompt = "请继续推进今日内容，当前进度：\n\(section.body)\n先给出下一步动作，等我确认。"
        case "goal":
            prompt = "请分析本月目标进度与差距，给出可执行的补足计划：\n\(section.body)"
        default:
            prompt = "请继续处理：\n\(section.body)"
        }
        state.send(prompt)
        state.tab = .chat
        dismiss()
    }
}
