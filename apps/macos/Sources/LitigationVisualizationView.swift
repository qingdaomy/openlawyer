import SwiftUI
import AppKit
import WebKit
import UniformTypeIdentifiers
import OpenLawyerCore

/// 知识中心 → 可视化：自研原生诉讼可视化（Apache-2.0）。
struct LitigationVisualizationView: View {
    @EnvironmentObject var app: AppState
    @State private var activeModule: VisualizationModule?
    @State private var seedTextForSheet = ""
    @State private var showAssistantTip = false
    @AppStorage("openlawyer.visualization.assistantTipDismissed") private var assistantTipDismissed = false

    private var v0Module: VisualizationModule? {
        LitigationVisualizationCatalog.module(id: "V0")
    }

    private var primaryModules: [VisualizationModule] {
        ["V8", "V2", "V4", "V3"].compactMap { LitigationVisualizationCatalog.module(id: $0) }
    }

    private var deliveryModules: [VisualizationModule] {
        ["V5", "V1", "V6", "V7"].compactMap { LitigationVisualizationCatalog.module(id: $0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            quickStartPanel
            moduleGroup(
                step: "1",
                title: "先理清案件",
                hint: "材料刚到手：先把事实、时间、关系理清楚",
                modules: primaryModules
            )
            moduleGroup(
                step: "2",
                title: "出庭与交付",
                hint: "把理清的成果做成交给法院、客户或课堂用的材料",
                modules: deliveryModules
            )
        }
        .onAppear {
            consumeRequest()
            if !assistantTipDismissed { showAssistantTip = true }
        }
        .onChange(of: app.visualizationRequestedModuleID) { _, _ in consumeRequest() }
        .sheet(item: $activeModule) { module in
            VisualizationModuleSheet(module: module, initialMaterials: seedTextForSheet)
                .environmentObject(app)
        }
        .sheet(isPresented: $showAssistantTip) {
            VisualizationAssistantTipSheet(
                dismissed: $assistantTipDismissed,
                onOpenAssistant: {
                    showAssistantTip = false
                    DispatchQueue.main.async {
                        guard let v0 = v0Module else { return }
                        seedTextForSheet = ""
                        activeModule = v0
                    }
                }
            )
        }
    }

    private var quickStartPanel: some View {
        HStack(spacing: 9) {
            quickStep("1", "粘贴或添加案件材料")
            quickStep("2", "选一个你最想先要的成果")
            quickStep("3", "生成 Word / PDF / 看板")
            quickStep("4", "到工作目录修改保存，自动留版本")
            if let v0Module {
                Button {
                    seedTextForSheet = ""
                    activeModule = v0Module
                } label: {
                    HStack {
                        Spacer(minLength: 0)
                        Image(systemName: "sparkles")
                            .scaledFont(size: 14, weight: .semibold)
                            .foregroundStyle(Theme.purple)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Theme.purple.opacity(0.10))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(Theme.purple.opacity(0.28), lineWidth: 1)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(width: 52)
                .help("不知道用哪个？点这里让助手帮我定方案：说出给谁看、想表达什么，先生成出图方案，再回来一键生成")
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }

    private func quickStep(_ number: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Text(number)
                .scaledFont(size: 12, weight: .bold, design: .rounded)
                .foregroundStyle(Theme.teal)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.teal.opacity(0.14)))
            Text(text)
                .scaledFont(size: 11.5, weight: .medium)
                .foregroundStyle(Theme.text.opacity(0.88))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panelAlt.opacity(0.72)))
    }

    private func moduleGroup(step: String, title: String, hint: String, modules: [VisualizationModule]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Text(step)
                    .scaledMono(8.5)
                    .foregroundStyle(Theme.teal)
                    .frame(width: 17, height: 17)
                    .background(Circle().fill(Theme.teal.opacity(0.14)))
                Text(title)
                    .scaledFont(size: 13.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text(hint)
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                Spacer()
            }
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 230), spacing: 11, alignment: .top)],
                alignment: .leading,
                spacing: 11
            ) {
                ForEach(modules) { module in
                    moduleCard(module)
                }
            }
        }
    }

    private func cardOutcome(_ module: VisualizationModule) -> String {
        switch module.id {
        case "V8": return "多方材料拼成一条经过，说法不一并排标出"
        case "V2": return "案件经过一张图看清，每项都能追回原文"
        case "V4": return "事实按时间理成清单，可直接出 Word/PDF"
        case "V3": return "谁与谁、什么关系，一眼看清"
        case "V5": return "主张 / 抗辩 / 法院审查三栏对照"
        case "V1": return "把手绘图或旧图重画成规范诉讼图"
        case "V6": return "金额、结果、占比画成一页统计图"
        case "V7": return "把图和结论排成能上讲台的课件"
        default: return module.subtitle
        }
    }

    private func cardTags(_ module: VisualizationModule) -> [String] {
        switch module.id {
        case "V8": return ["看板", "Word/PDF"]
        case "V2": return ["时间轴", "Word/PDF"]
        case "V4": return ["大事记", "Word/PDF"]
        case "V3": return ["关系图", "Word/PDF"]
        case "V5": return ["对抗图", "Word/PDF"]
        case "V1": return ["诉讼图", "Word/PDF"]
        case "V6": return ["统计图", "Word/PDF"]
        case "V7": return ["课件", "Word/PDF"]
        default: return [module.outputHint]
        }
    }

    private func moduleCard(_ module: VisualizationModule) -> some View {
        Button {
            seedTextForSheet = ""
            activeModule = module
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .center, spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Theme.teal.opacity(0.12))
                        Image(systemName: module.symbol)
                            .scaledFont(size: 13.5, weight: .semibold)
                            .foregroundStyle(Theme.teal)
                    }
                    .frame(width: 32, height: 32)
                    Text(module.title)
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.up.right.circle.fill")
                        .scaledFont(size: 14)
                        .foregroundStyle(Theme.teal.opacity(0.55))
                }
                Text(cardOutcome(module))
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(2)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 5) {
                    ForEach(cardTags(module), id: \.self) { tag in
                        Text(tag)
                            .scaledMono(8)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(Theme.panelAlt))
                            .overlay(Capsule().stroke(Theme.border.opacity(0.7), lineWidth: 0.8))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.border, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(module.id) \(module.title)：\(module.subtitle)（产出：\(module.outputHint)）")
    }

    private func consumeRequest() {
        guard let id = app.visualizationRequestedModuleID, !id.isEmpty else { return }
        app.visualizationRequestedModuleID = nil
        if let module = LitigationVisualizationCatalog.module(id: id) {
            seedTextForSheet = app.visualizationSeedText
            activeModule = module
        }
    }

}

// MARK: - 单模块执行页

private struct VisualizationModuleSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var runner = VisualizationTaskRunner()

    let module: VisualizationModule
    @State private var materials = ""
    @State private var instruction = ""
    @State private var inputFiles: [URL] = []
    @State private var showImporter = false
    @State private var privacyEnabled = true
    @State private var sensitiveNames = ""

    init(module: VisualizationModule, initialMaterials: String) {
        self.module = module
        _materials = State(initialValue: initialMaterials)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Theme.border)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    inputSection
                    if runner.workDir == nil && !runner.running && runner.finalText.isEmpty && runner.errorText == nil {
                        samplePreviewSection
                    }
                    if runner.running || !runner.progress.isEmpty {
                        progressSection
                    }
                    if let error = runner.errorText {
                        errorBox(error)
                    }
                    if !runner.finalText.isEmpty || !runner.outputs.isEmpty {
                        resultSection
                    }
                    if !runner.logs.isEmpty {
                        logSection
                    }
                }
                .padding(20)
            }
            .background(Theme.bg)
            Divider().overlay(Theme.border)
            footer
        }
        .frame(minWidth: 900, idealWidth: 1040, minHeight: 720, idealHeight: 840)
        .background(Theme.bg)
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.pdf, .plainText, .image, .spreadsheet, .presentation, .item],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                for url in urls where !inputFiles.contains(url) {
                    inputFiles.append(url)
                }
            }
        }
        .onDisappear {
            if let dir = runner.workDir { app.lastVisualizationWorkDir = dir }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.teal.opacity(0.14))
                Image(systemName: module.symbol)
                    .scaledFont(size: 16, weight: .semibold)
                    .foregroundStyle(Theme.teal)
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(module.id)
                        .scaledMono(9.5)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.teal.opacity(0.14)))
                        .foregroundStyle(Theme.teal)
                    Text(module.title)
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("产出：\(module.outputHint)")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                }
                Text(module.subtitle)
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Button("关闭") { dismiss() }
                .buttonStyle(GhostButtonStyle())
                .disabled(runner.running)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 13)
    }

    private var inputSection: some View {
        VStack(alignment: .leading, spacing: 13) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: "doc.text.fill")
                        .scaledFont(size: 10.5, weight: .semibold)
                        .foregroundStyle(Theme.accent)
                    Text("案件材料")
                        .scaledFont(size: 12.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("粘贴判决书 / 合同 / 聊天记录 / 流水文字，或添加文件（本机解析 PDF、Word、图片 OCR 后整理成结构化底稿）")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Spacer()
                    Button {
                        showImporter = true
                    } label: {
                        Label("添加文件", systemImage: "paperclip")
                    }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(runner.running)
                }
                ZStack(alignment: .topLeading) {
                    if materials.isEmpty {
                        Text("把本案材料粘贴到这里，例如判决书全文、起诉状、合同、转账记录、聊天记录…")
                            .scaledFont(size: 11.5)
                            .foregroundStyle(Theme.muted.opacity(0.7))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 10)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $materials)
                        .scaledFont(size: 11.5)
                        .foregroundStyle(Theme.text)
                        .scrollContentBackground(.hidden)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 6)
                        .frame(minHeight: 170, maxHeight: 260)
                }
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panel))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.border, lineWidth: 1))

                if !inputFiles.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(inputFiles, id: \.self) { url in
                                HStack(spacing: 5) {
                                    Image(systemName: "doc.fill")
                                        .scaledFont(size: 9)
                                        .foregroundStyle(Theme.accent)
                                    Text(url.lastPathComponent)
                                        .scaledFont(size: 10)
                                        .foregroundStyle(Theme.text)
                                        .lineLimit(1)
                                    Button {
                                        inputFiles.removeAll { $0 == url }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .scaledFont(size: 9.5)
                                            .foregroundStyle(Theme.muted)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.panelAlt))
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "text.bubble.fill")
                        .scaledFont(size: 10.5, weight: .semibold)
                        .foregroundStyle(Theme.purple)
                    Text("补充要求（可选）")
                        .scaledFont(size: 12, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("例如：给当事人看 / 交法院用 / 只画 2023 年以后的事实 / 突出争议焦点")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                }
                TextField("告诉\(module.title)这次要重点表达什么、给谁看…", text: $instruction)
                    .textFieldStyle(.plain)
                    .scaledFont(size: 12)
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panel))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))
                    .disabled(runner.running)
            }

            Divider().overlay(Theme.border)

            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: $privacyEnabled) {
                    HStack(spacing: 7) {
                        Image(systemName: "lock.shield.fill")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(Theme.teal)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("隐私脱敏门（推荐开启）")
                                .scaledFont(size: 12, weight: .semibold)
                                .foregroundStyle(Theme.text)
                            Text("原图不上传，仅本机 OCR 提取文字；模型上下文中只出现代号，生成结果在本机还原真实名称")
                                .scaledFont(size: 9.5)
                                .foregroundStyle(Theme.muted)
                                .lineLimit(2)
                        }
                    }
                }
                .toggleStyle(.switch)
                .disabled(runner.running)

                if privacyEnabled {
                    TextField("额外敏感名称（可选，逗号分隔，例如：张三、某某科技有限公司）", text: $sensitiveNames)
                        .textFieldStyle(.plain)
                        .scaledFont(size: 11.5)
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panel))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.border, lineWidth: 1))
                        .disabled(runner.running)
                }
            }
        }
        .panel(padding: 14)
    }

    // MARK: 示例预览（未生成前展示成品样式，帮助律师理解会得到什么）

    private struct SamplePreview {
        let html: String?
        let markdown: String?
        let fileHint: String
    }

    private var samplePreview: SamplePreview? {
        let data = Self.sampleCaseData
        let outputs = NativeVisualizationRenderer.render(moduleID: module.id, data: data)
        let hint = outputs.map(\.fileName).joined(separator: " · ")
        if module.id == "V0" {
            let md = outputs.first { $0.fileName == "出图方案.md" }?.content ?? ""
            return SamplePreview(html: nil, markdown: md, fileHint: hint)
        }
        guard let primary = outputs.first(where: { $0.fileName.hasSuffix(".html") || $0.fileName.hasSuffix(".svg") }) else {
            return nil
        }
        if primary.fileName.hasSuffix(".svg") {
            let wrapped = """
            <!doctype html><html><head><meta charset="utf-8"><style>
            html,body{margin:0;padding:0;background:#f8fafc}
            svg{display:block;width:100%;height:auto}
            </style></head><body>\(primary.content)</body></html>
            """
            return SamplePreview(html: wrapped, markdown: nil, fileHint: hint)
        }
        return SamplePreview(html: primary.content, markdown: nil, fileHint: hint)
    }

    @ViewBuilder
    private var samplePreviewSection: some View {
        if let sample = samplePreview {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 7) {
                    Image(systemName: "eye.fill")
                        .scaledFont(size: 10.5, weight: .semibold)
                        .foregroundStyle(Theme.teal)
                    Text("生成后大概长这样")
                        .scaledFont(size: 12.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("示例预览 · 虚构案例")
                        .scaledMono(8.5)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.teal.opacity(0.12)))
                        .foregroundStyle(Theme.teal)
                    Text("填入你的材料后，会按同样版式生成你的案件成果")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        Image(systemName: "hand.draw.fill")
                            .scaledFont(size: 9, weight: .medium)
                        Text("预览内可上下滚动")
                            .scaledFont(size: 9.5, weight: .medium)
                    }
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.accent.opacity(0.10)))
                }

                if let html = sample.html {
                    SampleHTMLPreview(html: html)
                        .frame(height: 340)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.border, lineWidth: 1))
                } else if let markdown = sample.markdown {
                    GeometryReader { geo in
                        ScrollView(.vertical, showsIndicators: true) {
                            LegalMarkdownView(markdown: markdown, tint: Theme.accent)
                                .padding(14)
                                .frame(width: max(200, geo.size.width - 28), alignment: .leading)
                        }
                    }
                    .frame(height: 220)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panel))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.border, lineWidth: 1))
                }

                HStack(spacing: 6) {
                    Text("将生成文件：")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.muted)
                    Text(sample.fileHint)
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(2)
                    Spacer()
                    Text("同时保存 Word / PDF 到工作目录「可视化」")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panelAlt.opacity(0.45)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.border.opacity(0.75), lineWidth: 1))
        }
    }

    private static let sampleCaseData: VizCaseData = {
        VizCaseData(
            caseName: "某某保理公司诉某某重工公司、某某供应链公司保理合同纠纷案",
            cause: "保理合同纠纷",
            summary: "某某保理公司受让某某重工公司对某某供应链公司的应收账款并发放融资款，到期未获付款后起诉要求回购与付款；双方对基础交易质量争议与抵销各执一词。",
            events: [
                VizEvent(id: "E1", date: "2019-03-01", title: "签订保理合同", detail: "某某保理公司与某某重工公司签订有追索权保理合同，融资额度500万元", source: "《有追索权保理合同》第1条", disputed: false),
                VizEvent(id: "E2", date: "2019-03-01", title: "确认应收账款", detail: "某某供应链公司确认应付货款480万元，付款日2019-09-30", source: "《应收账款确认书》", disputed: false),
                VizEvent(id: "E3", date: "2019-03-05", title: "发放融资款", detail: "某某保理公司向某某重工公司发放保理融资款480万元", source: "银行回单", disputed: false),
                VizEvent(id: "E4", date: "2019-09-30", title: "到期未付", detail: "某某供应链公司未向某某保理公司支付应收账款", source: "对账单", disputed: false),
                VizEvent(id: "E5", date: "2019-10-15", title: "催收与抗辩", detail: "某某重工公司回函主张基础货物存在质量争议，拒绝回购", source: "催收函、回函", disputed: true)
            ],
            parties: [
                VizParty(id: "P1", name: "某某保理公司", role: "原告", note: "保理人"),
                VizParty(id: "P2", name: "某某重工公司", role: "被告一", note: "应收账款债权人"),
                VizParty(id: "P3", name: "某某供应链公司", role: "被告二", note: "应收账款债务人")
            ],
            relations: [
                VizRelation(from: "某某保理公司", to: "某某重工公司", label: "有追索权保理合同", source: "保理合同"),
                VizRelation(from: "某某重工公司", to: "某某供应链公司", label: "基础货物买卖（应收账款）", source: "买卖合同"),
                VizRelation(from: "某某保理公司", to: "某某供应链公司", label: "应收账款转让与确认", source: "应收账款确认书")
            ],
            claims: [
                VizClaim(id: "C1", issue: "保理人可否向债权人主张回购", claimant: "某某保理公司", claim: "要求某某重工公司支付回购款480万元及利息", defense: "基础交易存在质量争议，不应回购", courtView: "有追索权保理中保理人可向债权人主张回购或向债务人主张应收账款债权", basis: "《民法典》保理合同章", source: "判决书“本院认为”"),
                VizClaim(id: "C2", issue: "债务人质量抗辩能否对抗保理人", claimant: "某某保理公司", claim: "某某供应链公司应支付已确认应收账款", defense: "已书面主张质量索赔120万元并请求抵销", courtView: "债务人确认应收账款后，基础合同抗辩需另行审查", basis: "《应收账款确认书》", source: "判决书“本院认为”")
            ],
            facts: [
                VizFact(id: "F1", date: "2019-03-01", fact: "签订保理合同并确认应收账款480万元", source: "保理合同、应收账款确认书", dispute: "", disputed: false),
                VizFact(id: "F2", date: "2019-03-05", fact: "发放保理融资款480万元", source: "银行回单", dispute: "", disputed: false),
                VizFact(id: "F3", date: "2019-09-30", fact: "应收账款到期未付", source: "对账单", dispute: "", disputed: false),
                VizFact(id: "F4", date: "2019-10-15", fact: "某某重工公司以质量争议为由拒绝回购", source: "回函", dispute: "原告称质量争议未在确认书中提出；被告称已另行主张", disputed: true)
            ],
            stats: VizStats(title: "保理款回款与抵销情况（示例）", unit: "万元", items: [
                VizStatItem(id: "S1", label: "已回款", value: 0),
                VizStatItem(id: "S2", label: "未回款本金", value: 480),
                VizStatItem(id: "S3", label: "被告主张抵销", value: 120),
                VizStatItem(id: "S4", label: "主张剩余应付", value: 360)
            ])
        )
    }()

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                if runner.running { ProgressView().controlSize(.small) }
                Text(runner.running ? "正在整理底稿并生成图表…" : "生成流程")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer()
                if let workDir = runner.workDir {
                    Button("打开工作目录") { NSWorkspace.shared.open(workDir) }
                        .buttonStyle(GhostButtonStyle())
                }
            }
            ForEach(Array(runner.progress.suffix(8).enumerated()), id: \.offset) { _, line in
                HStack(alignment: .top, spacing: 6) {
                    Circle().fill(Theme.accent).frame(width: 5, height: 5).padding(.top, 4)
                    Text(line)
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.secondary)
                        .textSelection(.enabled)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panelAlt.opacity(0.65)))
    }

    private func errorBox(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.amber)
            Text(text)
                .scaledFont(size: 11.5)
                .foregroundStyle(Theme.secondary)
                .lineSpacing(3)
                .textSelection(.enabled)
            Spacer()
        }
        .panel(padding: 12)
    }

    private var resultSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "checkmark.seal.fill")
                    .scaledFont(size: 12)
                    .foregroundStyle(Theme.green)
                Text("生成结果")
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(Theme.text)
                if let workDir = runner.workDir {
                    Text(workDir.path)
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
            }

            if let previewURL = runner.previewURL {
                VStack(alignment: .leading, spacing: 5) {
                    Text("预览：\(previewURL.lastPathComponent)")
                        .scaledMono(9)
                        .foregroundStyle(Theme.muted)
                    VisualizationWebPreview(url: previewURL, baseDir: previewURL.deletingLastPathComponent())
                        .frame(height: 330)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.border, lineWidth: 1))
                }
            }

            if !runner.privacySummary.isEmpty || runner.deliveryVersion > 0 {
                HStack(spacing: 8) {
                    if !runner.privacySummary.isEmpty {
                        Label(runner.privacySummary, systemImage: "lock.shield.fill")
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.teal)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 4)
                    if runner.deliveryVersion > 0 {
                        Text("交付版本 V\(runner.deliveryVersion) · 法源来源声明已置顶 · 交付清单已记录 SHA-256")
                            .scaledMono(8.5)
                            .foregroundStyle(Theme.muted)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.teal.opacity(0.07)))
            }

            if !runner.outputs.isEmpty {
                VStack(spacing: 7) {
                    ForEach(runner.outputs, id: \.self) { url in
                        HStack(spacing: 8) {
                            Image(systemName: "doc.richtext.fill")
                                .scaledFont(size: 12)
                                .foregroundStyle(Theme.teal)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(url.lastPathComponent)
                                    .scaledFont(size: 11.5, weight: .medium)
                                    .foregroundStyle(Theme.text)
                                    .lineLimit(1)
                                Text(visualizationFileKindLabel(url))
                                    .scaledMono(8.5)
                                    .foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Button("打开") { NSWorkspace.shared.open(url) }
                                .buttonStyle(GhostButtonStyle())
                            Button("定位") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                                .buttonStyle(GhostButtonStyle())
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panel))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))
                    }
                }
            }

            if !runner.finalText.isEmpty {
                GeometryReader { geo in
                    ScrollView(.vertical, showsIndicators: true) {
                        LegalMarkdownView(markdown: runner.finalText, tint: Theme.accent)
                            .padding(12)
                            .frame(width: max(200, geo.size.width - 24), alignment: .leading)
                    }
                }
                .frame(height: 260)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panel))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.border, lineWidth: 1))
            }

            if !runner.outputs.isEmpty {
                Divider().overlay(Theme.border)
                HStack(alignment: .center, spacing: 9) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("红军挑刺复核（独立视角，不改主交付物）")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Text("把关键信息放进独立短上下文，模拟对方律师/严格法官挑毛病；只提示弱点与补强建议，不替代律师终审")
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 6)
                    Button {
                        let snapshotSettings = (try? app.store.loadSettings()) ?? app.settings
                        Task { @MainActor in await runner.runRedTeamReview(settings: snapshotSettings) }
                    } label: {
                        HStack(spacing: 5) {
                            if runner.redTeamRunning { ProgressView().controlSize(.small) }
                            Image(systemName: "flame.fill")
                                .scaledFont(size: 10.5, weight: .semibold)
                            Text(runner.redTeamRunning ? "挑刺中…" : (runner.redTeamText.isEmpty ? "开始挑刺复核" : "重新挑刺复核"))
                                .scaledFont(size: 11, weight: .semibold)
                        }
                    }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(runner.redTeamRunning || runner.running)
                }
                if let err = runner.redTeamError {
                    Text(err)
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.red)
                }
                if !runner.redTeamText.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "flame.fill")
                                .scaledFont(size: 10, weight: .semibold)
                                .foregroundStyle(Theme.red)
                            Text("红军挑刺官复核结果")
                                .scaledFont(size: 11.5, weight: .semibold)
                                .foregroundStyle(Theme.text)
                            Spacer()
                            if let url = runner.redTeamURL {
                                Button("打开复核文件") { NSWorkspace.shared.open(url) }
                                    .buttonStyle(GhostButtonStyle())
                            }
                        }
                        GeometryReader { geo in
                            ScrollView(.vertical, showsIndicators: true) {
                                LegalMarkdownView(markdown: runner.redTeamText, tint: Theme.red)
                                    .padding(11)
                                    .frame(width: max(200, geo.size.width - 22), alignment: .leading)
                            }
                        }
                        .frame(height: 220)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panelAlt.opacity(0.55)))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.red.opacity(0.25), lineWidth: 1))
                    }
                }
            }
        }
    }

    private var logSection: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(runner.logs.enumerated()), id: \.offset) { _, log in
                    Text(log)
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.panelAlt.opacity(0.65)))
                }
            }
            .padding(.top, 8)
        } label: {
            Text("生成日志（\(runner.logs.count)）")
                .scaledFont(size: 11, weight: .medium)
                .foregroundStyle(Theme.secondary)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text("模型只整理结构化底稿，图形由本机 Swift 确定性渲染 · 材料不上传到第三方；仅按你的模型配置分析")
                .scaledFont(size: 9.5)
                .foregroundStyle(Theme.muted)
            Spacer()
            if !runner.running && (!runner.finalText.isEmpty || !runner.outputs.isEmpty) {
                Button("重新生成") {
                    startRun()
                }
                .buttonStyle(GhostButtonStyle())
            }
            Button {
                startRun()
            } label: {
                HStack(spacing: 6) {
                    if runner.running { ProgressView().controlSize(.small) }
                    Image(systemName: "sparkles")
                        .scaledFont(size: 11, weight: .semibold)
                    Text(runner.running ? "正在生成…" : "开始生成 \(module.id) \(module.title)")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(runner.running || (materials.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && inputFiles.isEmpty))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func startRun() {
        let snapshot = (try? app.store.loadSettings()) ?? app.settings
        let text = materials
        let files = inputFiles
        let extra = instruction
        let usePrivacy = privacyEnabled
        let names = sensitiveNames
        Task { @MainActor in
            await runner.run(
                module: module,
                materialsText: text,
                inputFiles: files,
                instruction: extra,
                settings: snapshot,
                privacyEnabled: usePrivacy,
                extraSensitiveNames: names
            )
        }
    }
}

private struct VisualizationAssistantTipSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var dismissed: Bool
    let onOpenAssistant: () -> Void
    @State private var dontRemindAgain = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Theme.purple.opacity(0.14))
                    Image(systemName: "sparkles")
                        .scaledFont(size: 17, weight: .semibold)
                        .foregroundStyle(Theme.purple)
                }
                .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text("不知道用哪个成果？")
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("可以点右侧「让助手帮我定方案」")
                        .scaledFont(size: 11.5, weight: .medium)
                        .foregroundStyle(Theme.purple)
                }
                Spacer()
            }

            Text("把给谁看、想表达什么告诉助手，它会先帮你出一份出图方案（推荐用哪个模块、取舍和红线清单），你再回来一键生成，不用自己纠结选哪一个。")
                .scaledFont(size: 12)
                .foregroundStyle(Theme.secondary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .scaledFont(size: 11, weight: .semibold)
                    .foregroundStyle(Theme.purple)
                VStack(alignment: .leading, spacing: 1) {
                    Text("常用做法：材料刚到手 → 先选「案件看板」；")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.secondary)
                    Text("要交法院/客户 → 再选「时间轴」「对抗图」或「大事记」。")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.secondary)
                }
                Spacer()
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panelAlt.opacity(0.7)))

            Toggle(isOn: $dontRemindAgain) {
                Text("以后不再提醒")
                    .scaledFont(size: 11.5)
                    .foregroundStyle(Theme.secondary)
            }
            .toggleStyle(.checkbox)

            HStack(spacing: 9) {
                Spacer()
                Button("知道了") {
                    if dontRemindAgain { dismissed = true }
                    dismiss()
                }
                .buttonStyle(GhostButtonStyle())
                Button {
                    if dontRemindAgain { dismissed = true }
                    onOpenAssistant()
                } label: {
                    Label("让助手帮我定方案", systemImage: "sparkles")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(20)
        .frame(width: 460)
        .background(Theme.bg)
    }
}

private struct SampleHTMLPreview: NSViewRepresentable {
    let html: String

    func makeNSView(context: Context) -> WKWebView {
        let view = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        view.setValue(false, forKey: "drawsBackground")
        view.loadHTMLString(html, baseURL: nil)
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        nsView.loadHTMLString(html, baseURL: nil)
    }
}

private struct VisualizationWebPreview: NSViewRepresentable {
    let url: URL
    let baseDir: URL

    func makeNSView(context: Context) -> WKWebView {
        let view = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        view.setValue(false, forKey: "drawsBackground")
        view.loadFileURL(url, allowingReadAccessTo: baseDir)
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if nsView.url != url {
            nsView.loadFileURL(url, allowingReadAccessTo: baseDir)
        }
    }
}
