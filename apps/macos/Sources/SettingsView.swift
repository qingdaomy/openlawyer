import SwiftUI
import AppKit
import OpenLawyerCore

struct SettingsView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.fontScale) private var fontScale
    @State private var showPairing = false
    @State private var showAbout = false
    @State private var practiceAreas = PracticeAreaStore.load()
    @State private var avatar = ProfileStore.loadAvatar()
    @State private var showDouyin = false
    @State private var platformToBind: PlatformTarget?
    @State private var bindings: [String: SocialBinding] = SocialBindingStore.all()
    @State private var emailAccount = EmailAccountStore.load() ?? EmailAccount()
    @State private var emailStatus = ""
    @State private var showEmailAdvanced = false
    @State private var emailProviderName = ""
    @State private var emailProviderNote = ""
    @State private var ttsVoice = TTSVoiceStore.voice
    @State private var ttsRate = TTSVoiceStore.rate
    @State private var ttsVoices = TTSVoiceStore.options
    @State private var ttsPreviewing = false
    @State private var ttsInstalling = false
    @State private var ttsPreviewStatus = ""
    @State private var ttsHasEdge = TTSVoiceStore.hasEdgeTTS
    @State private var showCustomTTS = false
    @State private var customVoiceID = TTSVoiceStore.customVoiceID
    @State private var customProvider = TTSVoiceStore.customProvider
    @State private var customBaseURL = TTSVoiceStore.customBaseURL
    @State private var customAPIKey = TTSVoiceStore.customAPIKey
    @State private var videoIntro = VideoBrandingStore.intro
    @State private var videoOutro = VideoBrandingStore.outro
    @State private var videoStyle = VideoStyleStore.style
    @State private var videoMusic = VideoStyleStore.music
    @State private var videoImages = VideoStyleStore.images
    @State private var imageEndpoint = ComfyImageStore.endpoint
    @State private var imageApiKey = ComfyImageStore.apiKey
    @State private var imageProbe: ComfyProbeResult?
    @State private var imageProbing = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PageHeader(title: "设置", subtitle: "模型、自动化、媒体与数据都留在本机")

                    appearanceCard
                    fontSizeCard
                    modelCard
                    jurisdictionCard
                    caseSearchCard
                    hotTopicsCard
                    automationCard.id("settings-platform")
                    ttsCard
                    mediaCard
                    mcpCard
                    hubCard
                    emailCard
                    dataCard
                    aboutCard

                    HStack {
                        Spacer()
                        Button("保存设置") { app.saveSettings() }
                            .buttonStyle(PrimaryButtonStyle())
                    }
                }
                .padding(24)
            }
            .onAppear {
                syncOfficialDouyin()
                scrollToRequestedAnchor(proxy)
            }
            .onChange(of: app.settingsAnchorRequest) { _, _ in
                scrollToRequestedAnchor(proxy)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openLawyerAvatarChanged)) { _ in
            avatar = ProfileStore.loadAvatar()
        }
        .sheet(isPresented: $showPairing) {
            PairingSheet()
                .environmentObject(app)
        }
        .sheet(isPresented: $showDouyin) {
            DouyinBindSheet(existing: bindings["douyin"]) {
                bindings = SocialBindingStore.all()
            }
        }
        .sheet(item: $platformToBind) { platform in
            PlatformBindSheet(target: platform)
                .environmentObject(app)
                .onDisappear { bindings = SocialBindingStore.all() }
        }
        .sheet(isPresented: $showAbout) {
            AboutOpenLawyerSheet()
        }
        .onReceive(NotificationCenter.default.publisher(for: .openLawyerShowAbout)) { _ in
            showAbout = true
        }
    }

    private func scrollToRequestedAnchor(_ proxy: ScrollViewProxy) {
        guard let anchor = app.settingsAnchorRequest else { return }
        app.settingsAnchorRequest = nil
        let target: String
        switch anchor {
        case "platform": target = "settings-platform"
        default: target = anchor
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.easeOut(duration: 0.25)) {
                proxy.scrollTo(target, anchor: .top)
            }
        }
    }

    private var appearanceCard: some View {
        settingsCard(title: "外观", symbol: "circle.lefthalf.filled") {
            VStack(alignment: .leading, spacing: 10) {
                Text("选择工作台配色。更改立即生效，仅保存在这台设备，不影响其他设备。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 190), spacing: 8, alignment: .leading)],
                    alignment: .leading,
                    spacing: 8
                ) {
                    ForEach(AppAppearance.allCases) { option in
                        let selected = app.appearance == option
                        Button {
                            app.setAppearance(option)
                        } label: {
                            HStack(alignment: .center, spacing: 10) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(selected ? Theme.accent.opacity(0.2) : Theme.panelAlt)
                                    Image(systemName: option.symbol)
                                        .scaledFont(size: 13, weight: .semibold)
                                        .foregroundStyle(selected ? Theme.accent : Theme.secondary)
                                }
                                .frame(width: 32, height: 32)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option.title)
                                        .scaledFont(size: 11.5, weight: selected ? .semibold : .medium)
                                        .foregroundStyle(Theme.text)
                                    Text(option.detail)
                                        .scaledFont(size: 9.5)
                                        .foregroundStyle(Theme.muted)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 2)
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .scaledFont(size: 13, weight: .semibold)
                                    .foregroundStyle(selected ? Theme.accent : Theme.muted.opacity(0.55))
                            }
                            .padding(9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(selected ? Theme.accent.opacity(0.12) : Theme.panelAlt)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(selected ? Theme.accent.opacity(0.5) : Theme.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var fontSizeCard: some View {
        settingsCard(title: "字体大小", symbol: "textformat.size") {
            VStack(alignment: .leading, spacing: 10) {
                Text("选择工作台字号。更改立即生效，仅保存在这台设备，不影响其他设备。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 130), spacing: 8, alignment: .leading)],
                    alignment: .leading,
                    spacing: 8
                ) {
                    ForEach(AppFontSize.allCases) { option in
                        let selected = app.fontSize == option
                        Button {
                            app.setFontSize(option)
                        } label: {
                            HStack(alignment: .center, spacing: 9) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(selected ? Theme.accent.opacity(0.2) : Theme.panelAlt)
                                    Text("A")
                                        .font(.system(
                                            size: 11 * CGFloat(option.scale),
                                            weight: .semibold
                                        ))
                                        .foregroundStyle(selected ? Theme.accent : Theme.secondary)
                                }
                                .frame(width: 32, height: 32)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option.title)
                                        .scaledFont(size: 11.5, weight: selected ? .semibold : .medium)
                                        .foregroundStyle(Theme.text)
                                    Text(option.detail)
                                        .scaledFont(size: 9.5)
                                        .foregroundStyle(Theme.muted)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 2)
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .scaledFont(size: 13, weight: .semibold)
                                    .foregroundStyle(selected ? Theme.accent : Theme.muted.opacity(0.55))
                            }
                            .padding(9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(selected ? Theme.accent.opacity(0.12) : Theme.panelAlt)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(selected ? Theme.accent.opacity(0.5) : Theme.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var profileCard: some View {
        settingsCard(title: "个人资料", symbol: "person.text.rectangle") {
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 7) {
                    if let avatar {
                        Image(nsImage: avatar)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 64, height: 64)
                            .clipShape(Circle())
                    } else {
                        Circle()
                            .fill(Theme.panelAlt)
                            .frame(width: 64, height: 64)
                            .overlay(
                                Image(systemName: "person")
                                    .scaledFont(size: 22)
                                    .foregroundStyle(Theme.muted)
                            )
                    }
                    Button("上传头像") { pickAvatar() }
                        .buttonStyle(GhostButtonStyle())
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        LabeledInput(label: "称呼", text: $app.settings.lawyerName, placeholder: "律师")
                        LabeledInput(label: "律所 / 团队", text: $app.settings.firmName, placeholder: "某某律师事务所")
                    }
                    HStack(spacing: 12) {
                        LabeledInput(label: "电话", text: Binding(
                            get: { UserDefaults.standard.string(forKey: "profile.phone") ?? "" },
                            set: { UserDefaults.standard.set($0, forKey: "profile.phone") }
                        ), placeholder: "138-0000-0000")
                        LabeledInput(label: "微信号", text: Binding(
                            get: { UserDefaults.standard.string(forKey: "profile.wechat") ?? "" },
                            set: { UserDefaults.standard.set($0, forKey: "profile.wechat") }
                        ), placeholder: "微信号")
                    }
                    Text("头像与联系方式会用于名片、分享页和交付物页脚。")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
    }

    private func pickAvatar() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url, let image = NSImage(contentsOf: url) {
            if ProfileStore.saveAvatar(image) {
                avatar = image
                app.showToast("头像已更新")
            }
        }
    }

    private var practiceCard: some View {
        settingsCard(title: "执业方向", symbol: "scale.3d") {
            VStack(alignment: .leading, spacing: 9) {
                Text("用于选题、文案和助理判断。点击添加，再点一次移除。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: max(82, 82 * fontScale * 0.95)), spacing: 6, alignment: .leading)],
                    alignment: .leading,
                    spacing: 6
                ) {
                    ForEach(PracticeAreaStore.all, id: \.self) { area in
                        Button {
                            if practiceAreas.contains(area) {
                                practiceAreas.remove(area)
                            } else {
                                practiceAreas.insert(area)
                            }
                            PracticeAreaStore.save(practiceAreas)
                        } label: {
                            Text(area)
                                .scaledFont(size: 10)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(practiceAreas.contains(area) ? Theme.accent.opacity(0.18) : Theme.panelAlt)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(practiceAreas.contains(area) ? Theme.accent.opacity(0.4) : Theme.border, lineWidth: 1)
                                )
                                .foregroundStyle(practiceAreas.contains(area) ? Theme.accent : Theme.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !practiceAreas.isEmpty {
                    Text("已选：\(practiceAreas.sorted().joined(separator: "、"))")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.green)
                }
            }
        }
    }

    private var modelCard: some View {
        settingsCard(title: "模型", symbol: "cpu") {
            VStack(alignment: .leading, spacing: 12) {
                LabeledInput(label: "接口地址（OpenAI 兼容）", text: $app.settings.baseURL,
                             placeholder: "填写你自己的模型接口地址")
                HStack(spacing: 12) {
                    LabeledInput(label: "模型", text: $app.settings.model, placeholder: "填写你的模型名称")
                    LabeledInput(label: "API Key", text: $app.settings.apiKey,
                                 placeholder: "填写你的 API Key", secure: true)
                }

                HStack(spacing: 8) {
                    Text("快捷预设")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                    ForEach(ModelProviderPresets.all) { preset in
                        Button(preset.name) {
                            app.settings.baseURL = preset.baseURL
                            app.settings.model = preset.model
                            app.showToast("已填入 \(preset.name)，请填写对应的 API Key")
                        }
                        .buttonStyle(GhostButtonStyle())
                    }
                    Spacer()
                }

                HStack(spacing: 10) {
                    Button("测试连接") { app.testModel() }
                        .buttonStyle(GhostButtonStyle())
                    Text(app.settings.isModelConfigured ? "已配置" : "未配置")
                        .scaledFont(size: 10)
                        .foregroundStyle(app.settings.isModelConfigured ? Theme.muted : Theme.amber)
                    Spacer()
                }

                if !app.modelTestResult.isEmpty {
                    Text(app.modelTestResult)
                        .scaledMono(10)
                        .foregroundStyle(app.modelTestResult.contains("成功") ? Theme.green : Theme.red)
                }

                Text("接口地址与模型名称由律师填写自有配置，应用不预置任何模型地址。API Key 仅保存在本机，不写入数据库，也不进入日志。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private let wenshuBrowserOptions: [(String, String)] = [
        ("system", "跟随系统默认浏览器"),
        ("edge", "Microsoft Edge"),
        ("chrome", "Google Chrome"),
        ("brave", "Brave"),
        ("arc", "Arc"),
        ("chromium", "Chromium"),
        ("vivaldi", "Vivaldi"),
        ("opera", "Opera")
    ]

    private var caseSearchCard: some View {
        settingsCard(title: "案例检索", symbol: "building.columns.fill") {
            VStack(alignment: .leading, spacing: 10) {
                Text("通过 OpenLawyer 内置浏览器会话检索中国裁判文书网，不保存本地案例库。首次使用请先点击「打开登录」在应用内置浏览器完成登录/验证。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)
                Text("检索方式：OpenLawyer 内置浏览器（应用内 WKWebView 会话）。首次登录可等待律师手动完成；登录态保存在本机内置会话中，后续检索与原文获取在后台自动执行，不占用鼠标与前台窗口。")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)
                HStack(spacing: 8) {
                    Button("打开登录") { app.openWenshuLogin() }
                        .buttonStyle(GhostButtonStyle())
                    Button("去对话里查") { app.openChat(threadId: "group") }
                        .buttonStyle(GhostButtonStyle())
                    Spacer()
                    Text("也可以在 知识 → 案例 中多选后交给小文分析")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.muted)
                }
                Divider().overlay(Theme.border.opacity(0.6))
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "books.vertical.fill")
                            .scaledFont(size: 11, weight: .semibold)
                            .foregroundStyle(Theme.teal)
                        Text("自建离线法规库")
                            .scaledFont(size: 11, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Spacer()
                        let regionCode = app.settings.effectiveLegalRegion
                        let stats = LegalKnowledge.stats(regionCode: regionCode)
                        Text("\(LegalRegions.region(code: regionCode).name)：\(stats.laws) 部 · \(stats.articles) 条")
                            .scaledMono(9)
                            .foregroundStyle(Theme.muted)
                        Button("打开法规库目录") {
                            let dir = URL(fileURLWithPath: LegalKnowledge.supportPath(for: regionCode)).deletingLastPathComponent()
                            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(dir)
                        }
                        .buttonStyle(GhostButtonStyle())
                    }
                    Text("数据来自已开源许可的离线语料与律师手动下载的官方文本；可用 tools/legal-import/import_official.py 导入官方 DOCX/TXT/JSONL 自建扩充。国家法律法规数据库 robots.txt 明确禁止自动化抓取，OpenLawyer 不内置爬虫、不抓取官方站点。")
                        .scaledFont(size: 9)
                        .foregroundStyle(Theme.muted)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var jurisdictionCard: some View {
        let current = LegalRegions.region(code: app.settings.effectiveLegalRegion)
        let selected = app.settings.effectiveLegalRegion
        return settingsCard(title: "执业法域与国家/地区", symbol: "globe.americas.fill") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "globe")
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(Theme.teal)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("当前执业法域")
                            .scaledFont(size: 11.5, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Text("不同国家的案子自动按所选法域的法律体系、程序与法源对齐；不默认套用中国大陆法。")
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Picker("当前执业法域", selection: Binding(
                        get: { selected },
                        set: { app.setLegalRegion($0) }
                    )) {
                        ForEach(LegalRegions.all) { region in
                            Text("\(region.flag) \(region.name) · \(region.status.rawValue)").tag(region.code)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 260)
                }
                HStack(spacing: 8) {
                    Text("\(current.flag) \(current.name)")
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text(current.status.rawValue)
                        .scaledMono(8.5)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill((current.status == .supported ? Theme.green : (current.status == .importable ? Theme.amber : Theme.muted)).opacity(0.15)))
                        .foregroundStyle(current.status == .supported ? Theme.green : (current.status == .importable ? Theme.amber : Theme.muted))
                    Text("法系：\(current.legalSystem) · 语言：\(current.languages)")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.secondary)
                    Spacer()
                    let stats = LegalKnowledge.stats(regionCode: selected)
                    Text(LegalKnowledge.isAvailable(regionCode: selected) ? "本地法规库：\(stats.laws) 部 / \(stats.articles) 条" : "本地法规库：尚未导入")
                        .scaledMono(9)
                        .foregroundStyle(LegalKnowledge.isAvailable(regionCode: selected) ? Theme.green : Theme.amber)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(current.sourceDescription)
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.secondary)
                    Text(current.importHint)
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panelAlt.opacity(0.65)))
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top, spacing: 6) {
                        Text("已支持")
                            .scaledMono(9)
                            .foregroundStyle(Theme.green)
                            .frame(width: 48, alignment: .leading)
                        Text(LegalRegions.supported.map { "\($0.flag) \($0.name)" }.joined(separator: "、"))
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.text)
                    }
                    HStack(alignment: .top, spacing: 6) {
                        Text("可导入")
                            .scaledMono(9)
                            .foregroundStyle(Theme.amber)
                            .frame(width: 48, alignment: .leading)
                        Text(LegalRegions.importable.map { "\($0.flag) \($0.shortName)" }.joined(separator: "、"))
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(alignment: .top, spacing: 6) {
                        Text("规划中")
                            .scaledMono(9)
                            .foregroundStyle(Theme.muted)
                            .frame(width: 48, alignment: .leading)
                        Text(LegalRegions.planned.map { "\($0.flag) \($0.shortName)" }.joined(separator: "、"))
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(spacing: 8) {
                    Button("打开当前法域法规库目录") {
                        let dir = URL(fileURLWithPath: LegalKnowledge.supportPath(for: selected)).deletingLastPathComponent()
                        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(dir)
                    }
                    .buttonStyle(GhostButtonStyle())
                    Text("导入命令：python3 tools/legal-import/import_official.py import-docx --db '\(LegalKnowledge.supportPath(for: selected))' --file <官方DOCX/TXT> --level <法律/条例/判例> --status <现行有效/已废止>")
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                        .textSelection(.enabled)
                        .lineLimit(2)
                }
            }
        }
    }

    private var hotTopicsCard: some View {
        let selectedDirections = app.settings.hotTopicDirections ?? AppSettings.defaultHotTopicDirections
        return settingsCard(title: "今日热点", symbol: "flame.fill") {
            VStack(alignment: .leading, spacing: 12) {
                Text("按你想看的方向抓取公开热榜最热内容（不限于律师行业），小媒再结合你的执业方向直接给出 3 个选题结果，不复述筛选过程。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)

                VStack(alignment: .leading, spacing: 8) {
                    Text("热点方向（可多选）")
                        .scaledFont(size: 10.5, weight: .medium)
                        .foregroundStyle(Theme.secondary)
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 104), spacing: 8, alignment: .leading)],
                        alignment: .leading,
                        spacing: 8
                    ) {
                        ForEach(HotTopicDirection.presets, id: \.self) { direction in
                            let selected = selectedDirections.contains(direction)
                            Button {
                                var current = Set(selectedDirections)
                                if selected {
                                    current.remove(direction)
                                } else {
                                    current.insert(direction)
                                }
                                app.settings.hotTopicDirections = HotTopicDirection.presets.filter { current.contains($0) }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .scaledFont(size: 10, weight: .semibold)
                                    Text(direction)
                                        .scaledFont(size: 11, weight: .medium)
                                        .lineLimit(1)
                                }
                                .foregroundStyle(selected ? Theme.accent : Theme.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(selected ? Theme.accent.opacity(0.13) : Theme.panelAlt)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(selected ? Theme.accent.opacity(0.4) : Theme.border, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    TextField(
                        "自定义方向，用顿号或逗号分隔，例如：社会新闻、未成年人保护",
                        text: Binding(
                            get: { app.settings.hotTopicCustomDirections ?? "" },
                            set: { app.settings.hotTopicCustomDirections = $0 }
                        )
                    )
                    .textFieldStyle(.plain)
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.panelAlt))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.border, lineWidth: 1))
                }

                HStack(spacing: 12) {
                    Text("时间范围")
                        .scaledFont(size: 10.5, weight: .medium)
                        .foregroundStyle(Theme.secondary)
                    Picker("", selection: Binding(
                        get: { app.settings.effectiveHotTopicRange },
                        set: { app.settings.hotTopicRange = $0 }
                    )) {
                        Text("当天").tag("today")
                        Text("本周").tag("week")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 160)

                    Spacer()

                    Stepper(value: Binding(
                        get: { app.settings.effectiveHotTopicLimit },
                        set: { app.settings.hotTopicLimit = $0 }
                    ), in: 1...20) {
                        Text("最多抓取 \(app.settings.effectiveHotTopicLimit) 条")
                            .scaledFont(size: 11, weight: .medium)
                            .foregroundStyle(Theme.text)
                    }
                }

                Text("默认方向「社会新闻」，默认最多 5 条，最多可设 20 条；抓取来源由系统统一聚合，不需要选择平台。修改后点击页面底部「保存设置」生效。")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)
            }
        }
    }

    private var automationCard: some View {
        settingsCard(title: "自动化", symbol: "bolt") {
            VStack(alignment: .leading, spacing: 14) {
                Toggle(isOn: $app.settings.autoPublish) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("新媒体发布通道")
                            .scaledFont(size: 12)
                            .foregroundStyle(Theme.text)
                        Text("默认打开 · 后端自动选择，不需要你关心")
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.muted)
                    }
                }
                .toggleStyle(.switch)

                Divider().overlay(Theme.border)

                Stepper(value: $app.settings.dailyIntelLimit, in: 1...20) {
                    Text("每日资讯推送上限：\(app.settings.dailyIntelLimit) 条")
                        .scaledFont(size: 12)
                        .foregroundStyle(Theme.text)
                }

                Text("发送、发布、交付永远需要人工确认；自动级别只覆盖读资讯、拉评论、生成草稿。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)

                Divider().overlay(Theme.border)

                Text("发布平台")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.text)

                HStack(spacing: 10) {
                    PlatformTile(
                        name: "抖音",
                        symbol: "music.note",
                        tint: Color(hex: 0xFE2C55),
                        bound: bindings["douyin"] != nil,
                        enabled: true
                    ) { showDouyin = true }

                    PlatformTile(name: "视频号", symbol: "play.rectangle", tint: Theme.green,
                                 bound: bindings["wechat"] != nil, enabled: true) {
                        platformToBind = .wechat
                    }
                    PlatformTile(name: "小红书", symbol: "book.closed", tint: Theme.red,
                                 bound: bindings["xiaohongshu"] != nil, enabled: true) {
                        platformToBind = .xiaohongshu
                    }
                    PlatformTile(name: "快手", symbol: "bolt", tint: Theme.amber,
                                 bound: bindings["kuaishou"] != nil, enabled: true) {
                        platformToBind = .kuaishou
                    }
                }

                Text("每个平台独立绑定，登录在 OpenLawyer 内置浏览器完成。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)
                Text("登录与采集统一使用 OpenLawyer 内置浏览器：首次点击「打开创作者中心」在应用内置浏览器窗口完成登录，登录态保存在本机内置会话中，不保存账号密码；后续检测登录与采集数据在后台自动完成，不占用鼠标，不主动弹出窗口。")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)
            }
        }
    }

    private var ttsCard: some View {
        settingsCard(title: "视频配音", symbol: "waveform") {
            VStack(alignment: .leading, spacing: 10) {
                Text("选择本机系统语音和语速。试听只播放一句，不生成视频。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)

                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("音色")
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.secondary)
                        Picker("", selection: $ttsVoice) {
                            ForEach(ttsVoices) { voice in
                                Text(voice.label).tag(voice.id)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 260)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("语速 \(ttsRate)")
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.secondary)
                        Slider(value: Binding(
                            get: { Double(ttsRate) },
                            set: { ttsRate = Int($0) }
                        ), in: 80...180, step: 5)
                        .frame(width: 200)
                    }

                    Button(ttsPreviewing ? "试听中…" : "试听") {
                        guard !ttsPreviewing else { return }
                        ttsPreviewing = true
                        ttsPreviewStatus = (ttsVoice.hasPrefix("edge:") && !TTSVoiceStore.hasEdgeTTS)
                            ? "首次试听会自动安装神经网络语音，请稍候…"
                            : "正在准备试听…"
                        TTSVoiceStore.preview(voice: ttsVoice, rate: ttsRate) { message, ok in
                            ttsPreviewing = false
                            ttsHasEdge = TTSVoiceStore.hasEdgeTTS
                            ttsPreviewStatus = message
                            app.showToast(message)
                            _ = ok
                        }
                    }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(ttsPreviewing)

                    Spacer()
                }

                HStack(spacing: 8) {
                    Text("神经网络音色需要联网；首次试听会自动安装，失败时回退系统中文语音。当前默认「晓晓」。")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.muted)
                    if !ttsHasEdge {
                        Button(ttsInstalling ? "安装中…" : "一键安装神经音色") {
                            guard !ttsInstalling else { return }
                            ttsInstalling = true
                            ttsPreviewStatus = "正在下载并安装 edge-tts…"
                            TTSVoiceStore.installEdgeTTS { message, ok in
                                ttsInstalling = false
                                ttsHasEdge = TTSVoiceStore.hasEdgeTTS
                                ttsPreviewStatus = message
                                app.showToast(message)
                                _ = ok
                            }
                        }
                        .buttonStyle(GhostButtonStyle())
                        .disabled(ttsInstalling)
                    }
                }

                if !ttsPreviewStatus.isEmpty {
                    Text(ttsPreviewStatus)
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider().overlay(Theme.border)
                Text("成片风格与声音")
                    .scaledFont(size: 11.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("画面风格")
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.secondary)
                        Picker("", selection: $videoStyle) {
                            ForEach(VideoStyleStore.styles, id: \.id) { item in
                                Text(item.title).tag(item.id)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 160)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("AI 配图")
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.secondary)
                        Picker("", selection: $videoImages) {
                            ForEach(VideoStyleStore.imageModes, id: \.id) { item in
                                Text(item.title).tag(item.id)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 120)
                    }
                    Toggle("背景音乐", isOn: Binding(
                        get: { videoMusic == "soft" },
                        set: { videoMusic = $0 ? "soft" : "off" }
                    ))
                    .toggleStyle(.switch)
                    .scaledFont(size: 11.5)
                    Spacer()
                }
                .onChange(of: videoStyle) { _, value in VideoStyleStore.saveStyle(value) }
                .onChange(of: videoMusic) { _, value in VideoStyleStore.saveMusic(value) }
                .onChange(of: videoImages) { _, value in VideoStyleStore.saveImages(value) }

                Text("以上是默认成片设置。律师出片前可在对话里直接提要求，例如：稳重男声、语速慢一点、不要背景音乐、红金/墨绿画面、不要 AI 配图、不要片头片尾、片头：……/片尾：……；本次要求会覆盖这里的默认值。成片前小媒也会提示可指定这些要求。")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)

                Divider().overlay(Theme.border)
                Text("片头片尾")
                    .scaledFont(size: 11.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("留空则片头用本期标题，片尾自动生成律师专属关注页。成片前小媒会提示是否自定义片头片尾，以及配音音色、语速、背景音乐、画面风格等要求。")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                TextField("片头文字，例如：注册资本一千万", text: $videoIntro)
                    .textFieldStyle(.roundedBorder)
                TextField("片尾文字，例如：关注我，继续讲公司法律", text: $videoOutro)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: videoIntro) { _, value in
                        VideoBrandingStore.save(intro: value, outro: videoOutro)
                    }
                    .onChange(of: videoOutro) { _, value in
                        VideoBrandingStore.save(intro: videoIntro, outro: value)
                    }

                DisclosureGroup("自定义 TTS 音色（接口预留）", isExpanded: $showCustomTTS) {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("服务商", selection: $customProvider) {
                            ForEach(["Edge TTS", "OpenAI TTS", "Azure", "ElevenLabs", "自定义"], id: \.self) {
                                Text($0).tag($0)
                            }
                        }
                        .frame(width: 260)

                        TextField("Voice ID，例如 edge:zh-CN-YunxiNeural", text: $customVoiceID)
                            .textFieldStyle(.roundedBorder)
                        TextField("接口地址（自定义服务预留）", text: $customBaseURL)
                            .textFieldStyle(.roundedBorder)
                        SecureField("API Key（自定义服务预留）", text: $customAPIKey)
                            .textFieldStyle(.roundedBorder)

                        HStack {
                            Text("Edge TTS 自定义 voice ID 可直接用于出片；其他自定义服务接口预留。")
                                .scaledFont(size: 9.5)
                                .foregroundStyle(Theme.muted)
                            Spacer()
                            Button("保存并应用") {
                                TTSVoiceStore.saveCustom(
                                    id: customVoiceID.trimmingCharacters(in: .whitespacesAndNewlines),
                                    provider: customProvider,
                                    baseURL: customBaseURL,
                                    apiKey: customAPIKey
                                )
                                ttsVoices = TTSVoiceStore.options
                                if !TTSVoiceStore.customVoiceID.isEmpty {
                                    ttsVoice = TTSVoiceStore.customVoiceID
                                }
                                app.showToast("自定义音色已保存")
                            }
                            .buttonStyle(GhostButtonStyle())
                        }
                    }
                    .padding(.top, 6)
                }
                .scaledFont(size: 10.5)
            }
            .onChange(of: ttsVoice) { _, value in
                TTSVoiceStore.save(voice: value, rate: ttsRate)
            }
            .onChange(of: ttsRate) { _, value in
                TTSVoiceStore.save(voice: ttsVoice, rate: value)
            }
        }
    }

    private var mediaCard: some View {
        settingsCard(title: "媒体模型 · 第三方图像生成", symbol: "photo.on.rectangle.angled") {
            VStack(alignment: .leading, spacing: 10) {
                Text("文生图、参考图风格生成（图生图）、文生视频、图生视频分别选择执行引擎。第三方图像生成支持 ComfyUI 及兼容 API，由律师自行填写地址和密钥，不预置任何服务地址。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)

                ForEach(MediaCapability.allCases) { capability in
                    HStack(spacing: 10) {
                        Text(capability.label)
                            .scaledFont(size: 11, weight: .medium)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(minWidth: 70, alignment: .leading)

                        Picker("", selection: Binding(
                            get: { MediaProviderStore.selected(capability) },
                            set: { MediaProviderStore.select($0, for: capability) }
                        )) {
                            ForEach(MediaProviderStore.candidates(for: capability)) { option in
                                Text(option.available ? option.name : "\(option.name)（预留）")
                                    .tag(option.id)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 250)

                        if let selected = MediaProviderStore.options.first(where: {
                            $0.id == MediaProviderStore.selected(capability)
                        }) {
                            Text(selected.note)
                                .scaledFont(size: 9.5)
                                .foregroundStyle(selected.available ? Theme.secondary : Theme.muted)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                }

                Divider().opacity(0.25).padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 8) {
                    Text("第三方图像生成（ComfyUI API）")
                        .scaledFont(size: 11, weight: .medium)
                        .foregroundStyle(Theme.text)
                    Text("填写自建 ComfyUI 或第三方兼容服务的 API 地址；如服务商提供 API Key / Token 一并填写。小媒按参考图风格生成新图、文生图、成片配图都会走这里。")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.muted)
                        .lineSpacing(2)
                    Text("也可以在对话里直接说“给小媒接入 ComfyUI”，把服务商给你的接入信息粘贴发过去，小媒会自动识别并填好。")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.accent)
                        .lineSpacing(2)

                    HStack(spacing: 8) {
                        Text("API 地址")
                            .scaledFont(size: 10, weight: .medium)
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(minWidth: 52, alignment: .leading)
                        TextField("https://你的-ComfyUI-API 或 http://100.x.x.x:8189", text: $imageEndpoint)
                            .textFieldStyle(.plain)
                            .scaledFont(size: 11)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(Theme.panelAlt)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .frame(width: 380)
                            .onSubmit { saveImageEndpoint() }
                        Button("保存") {
                            saveImageEndpoint()
                        }
                        .buttonStyle(GhostButtonStyle())
                    }

                    HStack(spacing: 8) {
                        Text("API Key")
                            .scaledFont(size: 10, weight: .medium)
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(minWidth: 52, alignment: .leading)
                        SecureField("可选：第三方服务商提供的 API Key / Token", text: $imageApiKey)
                            .textFieldStyle(.plain)
                            .scaledFont(size: 11)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(Theme.panelAlt)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .frame(width: 300)
                            .onSubmit { saveImageEndpoint() }
                        Button(imageProbing ? "检测中…" : "检测连接") {
                            saveImageEndpoint()
                            imageProbing = true
                            let target = imageEndpoint
                            Task.detached(priority: .userInitiated) {
                                let result = ComfyImageClient.probe(endpoint: target)
                                await MainActor.run {
                                    imageProbe = result
                                    imageProbing = false
                                }
                            }
                        }
                        .buttonStyle(GhostButtonStyle())
                        .disabled(imageProbing)

                        Button("设为图像引擎") {
                            saveImageEndpoint()
                            MediaProviderStore.select(MediaProviderStore.comfyImage, for: .textToImage)
                            MediaProviderStore.select(MediaProviderStore.comfyImage, for: .imageToImage)
                            app.showToast("文生图与图生图已切换到 ComfyUI")
                        }
                        .buttonStyle(GhostButtonStyle())
                    }

                    if let probe = imageProbe {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(probe.ok ? Theme.green : Theme.amber)
                                .frame(width: 6, height: 6)
                            Text(probe.message)
                                .scaledFont(size: 9.5)
                                .foregroundStyle(probe.ok ? Theme.secondary : Theme.amber)
                                .lineLimit(3)
                        }
                        if !probe.unets.isEmpty {
                            Text("模型：" + probe.unets.joined(separator: "、"))
                                .scaledMono(9)
                                .foregroundStyle(Theme.muted)
                                .lineLimit(2)
                        }
                    }
                }
            }
        }
        .onAppear {
            imageEndpoint = ComfyImageStore.endpoint
            imageApiKey = ComfyImageStore.apiKey
            if imageProbe == nil, !imageProbing, !imageEndpoint.isEmpty {
                imageProbing = true
                let target = imageEndpoint
                Task.detached(priority: .userInitiated) {
                    let result = ComfyImageClient.probe(endpoint: target)
                    await MainActor.run {
                        imageProbe = result
                        imageProbing = false
                    }
                }
            }
        }
    }

    private func saveImageEndpoint() {
        let trimmed = imageEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        imageEndpoint = trimmed
        ComfyImageStore.save(endpoint: trimmed)
        ComfyImageStore.save(apiKey: imageApiKey.trimmingCharacters(in: .whitespacesAndNewlines))
        app.showToast("ComfyUI API 已保存")
    }

    private var mcpCard: some View {
        settingsCard(title: "MCP 工具", symbol: "point.3.connected.trianglepath.dotted") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(app.mcpStatus.hasPrefix("已连接") ? Theme.green : Theme.amber)
                        .frame(width: 6, height: 6)
                    Text(app.mcpStatus)
                        .scaledFont(size: 11)
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Button("重新启动") { app.startMCP() }
                        .buttonStyle(GhostButtonStyle())
                }

                if app.mcpTools.isEmpty {
                    Text("本地 MCP 提供法规检索、联网搜索、封面生成和图文成片工具。")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                } else {
                    ForEach(app.mcpTools) { tool in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "wrench.and.screwdriver")
                                .scaledFont(size: 10)
                                .foregroundStyle(Theme.accent)
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tool.name)
                                    .scaledMono(10)
                                    .foregroundStyle(Theme.text)
                                Text(tool.description)
                                    .scaledFont(size: 9.5)
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                    }
                }
            }
        }
    }

    private var hubCard: some View {
        settingsCard(title: "Hub 服务", symbol: "antenna.radiowaves.left.and.right") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(app.hubRunning ? Theme.green : Theme.muted)
                        .frame(width: 6, height: 6)
                    Text(app.hubRunning ? "运行中 · 端口 8787" : "已停止")
                        .scaledMono(10)
                        .foregroundStyle(app.hubRunning ? Theme.green : Theme.muted)
                    Spacer()
                    Button(app.hubRunning ? "停止" : "启动") {
                        app.hubRunning ? app.stopHub() : app.startHub()
                    }
                    .buttonStyle(GhostButtonStyle())
                }

                if app.hubRunning {
                    HStack(alignment: .top, spacing: 14) {
                        if let qr = app.hubQR {
                            Image(nsImage: qr)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 128, height: 128)
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 8).fill(.white))
                        }

                        VStack(alignment: .leading, spacing: 9) {
                            LabeledInput(label: "Hub 地址", text: $app.hubURL,
                                         placeholder: "http://your-mac.local:8787")
                            HStack(spacing: 8) {
                                Button("绑定手机") { showPairing = true }
                                    .buttonStyle(PrimaryButtonStyle())
                                Button("更新二维码") { app.updateHubURL() }
                                    .buttonStyle(GhostButtonStyle())
                                Button("复制令牌") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(app.hubToken, forType: .string)
                                    app.showToast("配对令牌已复制")
                                }
                                .buttonStyle(GhostButtonStyle())
                            }
                            Text("令牌 \(app.hubToken.prefix(10))… · 手机在设置里填入地址与令牌即可连接")
                                .scaledMono(9)
                                .foregroundStyle(Theme.muted)
                                .lineLimit(2)
                        }
                    }

                    HStack(spacing: 8) {
                        Button("使用 Tailscale 地址") { app.useTailscaleAddress() }
                            .buttonStyle(GhostButtonStyle())
                        Button("使用局域网地址") { app.useLANAddress() }
                            .buttonStyle(GhostButtonStyle())
                        Spacer()
                        if !app.hubURL.isEmpty && app.hubURL.contains(".local") {
                            Text("当前为 .local 地址，部分 Android 手机无法解析，建议切换为 Tailscale 或局域网 IP")
                                .scaledFont(size: 9.5)
                                .foregroundStyle(Theme.amber)
                                .lineLimit(2)
                        }
                    }

                    Text("手机与 Mac 需在同一 Tailscale 网络或同一局域网。Hub 只监听本机网络，不经过我们的服务器。")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                        .lineSpacing(3)
                }

                if let error = app.hubError {
                    Text(error)
                        .scaledMono(9)
                        .foregroundStyle(Theme.red)
                }
            }
        }
    }

    private var emailCard: some View {
        settingsCard(title: "邮件", symbol: "envelope") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(emailAccount.isValid ? Theme.green : Theme.muted)
                        .frame(width: 6, height: 6)
                    Text(emailAccount.isValid ? "已绑定 · \(emailAccount.address)" : "未绑定")
                        .scaledMono(10)
                        .foregroundStyle(emailAccount.isValid ? Theme.green : Theme.muted)
                    Spacer()
                }

                HStack(spacing: 12) {
                    LabeledInput(label: "邮箱地址", text: $emailAccount.address, placeholder: "name@qq.com")
                    LabeledInput(label: "密码 / 授权码", text: $emailAccount.password,
                                 placeholder: "QQ/163 使用授权码", secure: true)
                }

                if !emailProviderName.isEmpty {
                    HStack(spacing: 7) {
                        TagChip(text: emailProviderName, tint: Theme.green)
                        Text("\(emailAccount.smtpHost):\(emailAccount.smtpPort) · \(emailAccount.useSSL ? "SSL" : "STARTTLS")")
                            .scaledMono(9)
                            .foregroundStyle(Theme.secondary)
                        Spacer()
                    }
                } else if !emailAccount.address.isEmpty {
                    Text("未识别这个邮箱域名，请展开「高级设置」手动填写服务器。")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.amber)
                }

                if !emailProviderNote.isEmpty {
                    Text(emailProviderNote)
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                        .lineSpacing(3)
                }

                DisclosureGroup("高级设置", isExpanded: $showEmailAdvanced) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            LabeledInput(label: "显示名", text: $emailAccount.displayName, placeholder: "王律师")
                            LabeledInput(label: "用户名", text: $emailAccount.username, placeholder: "通常是完整邮箱")
                        }
                        HStack(spacing: 12) {
                            LabeledInput(label: "SMTP 服务器", text: $emailAccount.smtpHost, placeholder: "smtp.qq.com")
                            LabeledInput(label: "端口", text: Binding(
                                get: { String(emailAccount.smtpPort) },
                                set: { emailAccount.smtpPort = Int($0) ?? 465 }
                            ), placeholder: "465")
                        }
                        Toggle("使用 SSL（465）／关闭则 STARTTLS（587）", isOn: $emailAccount.useSSL)
                            .scaledFont(size: 11)
                            .toggleStyle(.switch)
                    }
                    .padding(.top, 6)
                }
                .scaledFont(size: 11)
                .foregroundStyle(Theme.secondary)

                HStack(spacing: 10) {
                    Button("保存邮箱") {
                        if emailAccount.username.trimmingCharacters(in: .whitespaces).isEmpty {
                            emailAccount.username = emailAccount.address
                        }
                        EmailAccountStore.save(emailAccount)
                        emailStatus = "已保存"
                        app.showToast("邮箱配置已保存")
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button("发送测试邮件") {
                        guard emailAccount.isValid else {
                            emailStatus = "请先填写邮箱与授权码"
                            return
                        }
                        do {
                            try EmailSender.send(
                                account: emailAccount,
                                to: emailAccount.address,
                                subject: "OpenLawyer 测试邮件",
                                body: "这是一封来自 OpenLawyer 的测试邮件。"
                            )
                            emailStatus = "测试邮件已发送"
                        } catch {
                            emailStatus = "发送失败：\(error.localizedDescription)"
                        }
                    }
                    .buttonStyle(GhostButtonStyle())

                    if !emailStatus.isEmpty {
                        Text(emailStatus)
                            .scaledMono(9)
                            .foregroundStyle(emailStatus.contains("失败") ? Theme.red : Theme.green)
                    }
                    Spacer()
                }

                Text("只填邮箱和授权码即可，服务器会根据域名自动识别。凭证保存在本机 0600 文件。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
            }
            .onAppear {
                applyEmailProvider(emailAccount.address)
            }
            .onChange(of: emailAccount.address) { _, value in
                applyEmailProvider(value)
            }
        }
    }

    private func syncOfficialDouyin() {
        // CLI 状态查询可能联网耗时 1-2 秒，必须在后台执行，避免打开设置页时主线程卡顿。
        Task.detached(priority: .utility) {
            let status = DouyinOfficialCLI.status()
            guard status.loggedIn else { return }
            let suffix = status.openID.map { " · \(String($0.suffix(6)))" } ?? ""
            await MainActor.run {
                SocialBindingStore.set(SocialBinding(platform: "douyin", handle: "官方授权\(suffix)"))
                bindings = SocialBindingStore.all()
            }
        }
    }

    private func applyEmailProvider(_ address: String) {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            emailProviderName = ""
            emailProviderNote = ""
            return
        }

        guard let provider = EmailProvider.detect(trimmed) else {
            emailProviderName = ""
            emailProviderNote = "未识别这个邮箱域名，请展开「高级设置」手动填写服务器。"
            return
        }

        emailProviderName = provider.name
        emailProviderNote = provider.note
        emailAccount.smtpHost = provider.smtpHost
        emailAccount.smtpPort = provider.smtpPort
        emailAccount.useSSL = provider.useSSL
        emailAccount.username = trimmed
    }

    private var dataCard: some View {
        settingsCard(title: "数据", symbol: "externaldrive") {
            VStack(alignment: .leading, spacing: 10) {
                Text(app.dbPath)
                    .scaledMono(10)
                    .foregroundStyle(Theme.secondary)
                    .textSelection(.enabled)
                    .lineLimit(2)

                HStack(spacing: 10) {
                    Button("打开数据目录") {
                        NSWorkspace.shared.open(URL(fileURLWithPath: app.dbPath).deletingLastPathComponent())
                    }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(app.dbPath == "内存数据库")

                    Button("刷新简报") { app.refreshBrief() }
                        .buttonStyle(GhostButtonStyle())
                }

                Text("备份、加密与多设备同步将在后续版本接入。当前版本数据只保存在本机。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private var aboutCard: some View {
        settingsCard(title: "关于", symbol: "info.circle") {
            Button {
                showAbout = true
            } label: {
                HStack(spacing: 11) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 34, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("OpenLawyer v\(OpenLawyerAbout.version)")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Text("\(OpenLawyerAbout.licenseName) · 作者 \(OpenLawyerAbout.authors) · \(OpenLawyerAbout.location)")
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Text("查看介绍")
                        .scaledFont(size: 10.5, weight: .medium)
                        .foregroundStyle(Theme.accent)
                    Image(systemName: "chevron.right")
                        .scaledFont(size: 10, weight: .semibold)
                        .foregroundStyle(Theme.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("查看版本、作者、Git 地址与开源协议")
        }
    }

    private func settingsCard<Content: View>(
        title: String,
        symbol: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .scaledFont(size: 11, weight: .medium)
                    .foregroundStyle(Theme.accent)
                Text(title)
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.text)
            }
            content()
        }
        .panel()
    }
}
