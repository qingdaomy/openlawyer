import SwiftUI
import AppKit
import OpenLawyerCore

struct CaseArticleSheetData: Identifiable {
    let id = UUID()
    let title: String
    let text: String
}

struct CaseArticleSheet: View {
    let title: String
    let text: String
    @Environment(\.dismiss) private var dismiss

    private var blocks: [CaseArticleBlock] { CaseArticleFormatter.blocks(from: text) }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(blocks) { block in
                        articleBlock(block)
                    }
                }
                .frame(maxWidth: 680, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, 42)
                .padding(.vertical, 36)
                .textSelection(.enabled)
            }
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .scaledFont(size: 11, weight: .semibold)
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Theme.panel))
                    .overlay(Circle().stroke(Theme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .padding(14)
        }
        .frame(width: 820, height: 720)
        .background(Theme.bg)
    }

    @ViewBuilder
    private func articleBlock(_ block: CaseArticleBlock) -> some View {
        switch block.kind {
        case .court:
            Text(block.text)
                .scaledFont(size: 16, weight: .semibold, design: .serif)
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.bottom, 6)
        case .title:
            Text(block.text)
                .scaledFont(size: 21, weight: .bold, design: .serif)
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.bottom, 10)
        case .caseNo:
            Text(block.text)
                .scaledFont(size: 13.5, weight: .medium, design: .serif)
                .foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.bottom, 22)
        case .signature:
            Text(block.text)
                .scaledFont(size: 13.5, design: .serif)
                .foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 120)
                .padding(.vertical, 2)
        case .date:
            Text(block.text)
                .scaledFont(size: 13.5, design: .serif)
                .foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 8)
                .padding(.bottom, 4)
        case .paragraph:
            Text("\u{3000}\u{3000}" + block.text)
                .scaledFont(size: 13.5, design: .serif)
                .foregroundStyle(Theme.text)
                .lineSpacing(8)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 10)
        case .table(let rows):
            CaseArticleTableView(rows: rows)
        }
    }
}

struct CaseArticleTableView: View {
    let rows: [[String]]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                            Text(cell.isEmpty ? " " : cell)
                                .scaledFont(size: 11.5, weight: rowIndex == 0 ? .semibold : .regular, design: .serif)
                                .foregroundStyle(Theme.text)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(minWidth: 86, maxWidth: 220, alignment: .leading)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 7)
                                .background(
                                    rowIndex == 0
                                        ? Theme.panelAlt
                                        : (rowIndex % 2 == 0 ? Theme.panel.opacity(0.55) : Color.clear)
                                )
                                .overlay(Rectangle().stroke(Theme.border, lineWidth: 0.5))
                        }
                    }
                }
            }
            .background(Theme.panel)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
    }
}

struct CaseSearchPanel: View {
    @EnvironmentObject var app: AppState
    @State private var query = ""
    @State private var searchedQuery = ""
    @State private var results: [CaseSearchItem] = []
    @State private var selectedIDs: Set<String> = []
    @State private var loading = false
    @State private var searched = false
    @State private var needLogin = false
    @State private var message = ""
    @State private var totalCount = 0

    @State private var showAdvanced = false
    @State private var keywordScope = "全文"
    @State private var cause = ""
    @State private var caseName = ""
    @State private var caseNo = ""
    @State private var courtName = ""
    @State private var province = ""
    @State private var city = ""
    @State private var courtLevel = ""
    @State private var caseType = ""
    @State private var procedureType = ""
    @State private var documentType = ""
    @State private var dateFrom = ""
    @State private var dateTo = ""
    @State private var caseLevel = ""
    @State private var publicType = ""
    @State private var judge = ""
    @State private var party = ""
    @State private var lawFirm = ""
    @State private var lawyer = ""
    @State private var legalBasis = ""
    @State private var articleLoadingID: String?
    @State private var articleSheet: CaseArticleSheetData?
    @State private var searchStartedAt: Date?
    @State private var activeSearchLabel = ""

    private let loadingStages = [
        "打开 OpenLawyer 内置浏览器会话",
        "清空旧条件并提交高级检索",
        "等待裁判文书网返回结果",
        "解析结果并翻页收集文书",
        "整理检索结果并核对命中数量"
    ]

    private let scopes = ["全文", "首部", "当事人段", "诉讼记录", "事实", "理由", "判决结果", "尾部", "其他"]
    private let courtLevels: [(String, String)] = [("", "全部"), ("1", "最高人民法院"), ("2", "高级法院"), ("3", "中级法院"), ("4", "基层法院")]
    private let caseTypes: [(String, String)] = [
        ("", "全部"), ("01", "管辖案件"), ("02", "刑事案件"), ("03", "民事案件"), ("04", "行政案件"),
        ("05", "国家赔偿与司法救助案件"), ("06", "区际司法协助案件"), ("07", "国际司法协助案件"),
        ("08", "司法制裁案件"), ("09", "非诉保全审查案件"), ("10", "执行案件"),
        ("11", "强制清算与破产案件"), ("99", "其他案件")
    ]
    private let procedures: [(String, String)] = [
        ("", "全部"), ("0201", "刑事一审"), ("0202", "刑事二审"), ("0203", "刑事审判监督"), ("0207", "刑事再审"),
        ("0301", "民事一审"), ("0302", "民事二审"), ("0303", "民事审判监督"), ("0307", "民事再审"),
        ("0401", "行政一审"), ("0402", "行政二审"), ("0403", "行政审判监督"), ("0407", "行政再审")
    ]
    private let documentTypes: [(String, String)] = [
        ("", "全部"), ("01", "判决书"), ("02", "裁定书"), ("03", "调解书"), ("04", "决定书"),
        ("05", "通知书"), ("09", "令"), ("10", "其他")
    ]
    private let caseLevels: [(String, String)] = [("", "全部"), ("01", "指导性案例"), ("02", "优秀文书")]
    private let publicTypes: [(String, String)] = [("", "全部"), ("01", "文书公开"), ("02", "信息公开")]

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var activeFilterCount: Int {
        let values = [cause, caseName, caseNo, courtName, province, city, courtLevel, caseType, procedureType,
                      documentType, dateFrom, dateTo, caseLevel, publicType, judge, party,
                      lawFirm, lawyer, legalBasis]
        var count = values.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
        if keywordScope != "全文" && !trimmedQuery.isEmpty { count += 1 }
        return count
    }

    private var hasAnyFilter: Bool {
        !trimmedQuery.isEmpty || activeFilterCount > 0
    }

    private var selectedItems: [CaseSearchItem] {
        results.filter { selectedIDs.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .scaledFont(size: 12, weight: .medium)
                    .foregroundStyle(Theme.amber)
                TextField("输入关键词，或直接输入：2019年1月1日至2026年12月18日 山东省 诈骗罪", text: $query)
                    .textFieldStyle(.plain)
                    .scaledFont(size: 12.5)
                    .foregroundStyle(Theme.text)
                    .onSubmit { runSearch() }
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .scaledFont(size: 12)
                            .foregroundStyle(Theme.muted)
                    }
                    .buttonStyle(.plain)
                }
                Button(showAdvanced ? "收起高级检索" : "高级检索\(activeFilterCount > 0 ? "（\(activeFilterCount)）" : "")") {
                    withAnimation(.easeOut(duration: 0.16)) { showAdvanced.toggle() }
                }
                .buttonStyle(GhostButtonStyle())
                Button(loading ? "检索中…" : "检索") { runSearch() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(loading || !hasAnyFilter)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )

            if showAdvanced {
                advancedFields
            }

            if loading {
                loadingCard
            }

            if !message.isEmpty && (needLogin || !searched || (!loading && results.isEmpty)) {
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: needLogin ? "lock.fill" : "exclamationmark.triangle.fill")
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundStyle(needLogin ? Theme.amber : Theme.red)
                        .padding(.top, 2)
                    Text(message)
                        .scaledFont(size: 11.5)
                        .foregroundStyle(needLogin ? Theme.secondary : Theme.red)
                        .lineSpacing(3)
                    Spacer()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .panel(padding: 14)
            }

            if !results.isEmpty {
                HStack(spacing: 8) {
                    Text("检索结果")
                        .scaledFont(size: 13.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text(totalCount > 0 ? "共 \(totalCount) 篇 · 展示 \(results.count) 篇" : "展示 \(results.count) 篇")
                        .scaledMono(9.5)
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    Button(selectedIDs.count == results.count ? "取消全选" : "全选") {
                        if selectedIDs.count == results.count {
                            selectedIDs.removeAll()
                        } else {
                            selectedIDs = Set(results.map(\.id))
                        }
                    }
                    .buttonStyle(GhostButtonStyle())
                    Button {
                        app.analyzeCasesWithDocument(query: searchedQuery, items: selectedItems)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "text.bubble.fill")
                                .scaledFont(size: 11)
                            Text("让小文分析所选案例（\(selectedItems.count)）")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(selectedItems.isEmpty)
                }

                Text("勾选多份文书后交给小文，按争议焦点分析支持/不利观点；结果仅来自你本人登录的裁判文书网会话，不保存本地案例库。")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.muted)

                VStack(spacing: 10) {
                    ForEach(results) { item in
                        caseCard(item)
                    }
                }
            } else if searched && !loading && !needLogin && message.isEmpty {
                EmptyHint(
                    symbol: "building.columns",
                    title: "没有检索到相关文书",
                    detail: "调整关键词、案由或高级检索条件后再试"
                )
                .panel(padding: 18)
            }
        }
        .sheet(item: $articleSheet) { data in
            CaseArticleSheet(title: data.title, text: data.text)
        }
        .onAppear { applySeedIfNeeded() }
        .onChange(of: app.caseSearchSeed) { _, _ in applySeedIfNeeded() }
    }

    private func applySeedIfNeeded() {
        guard let seed = app.caseSearchSeed?.trimmingCharacters(in: .whitespacesAndNewlines), !seed.isEmpty else { return }
        app.caseSearchSeed = nil
        query = seed
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 150_000_000)
            if !loading { runSearch() }
        }
    }

    private var loadingCard: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let start = searchStartedAt ?? context.date
            let elapsed = max(0, context.date.timeIntervalSince(start))
            let total: TimeInterval = 45
            let remaining = max(0, 45 - Int(elapsed))
            let stage = loadingStageIndex(elapsed)
            VStack(alignment: .leading, spacing: 11) {
                HStack(alignment: .top, spacing: 10) {
                    ZStack {
                        Circle().fill(Theme.amber.opacity(0.14))
                        Image(systemName: "building.columns.fill")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(Theme.amber)
                    }
                    .frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("正在检索中国裁判文书网")
                            .scaledFont(size: 13, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Text(activeSearchLabel.isEmpty ? "正在准备检索条件…" : "检索条件：\(activeSearchLabel)")
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(remaining > 0 ? "预计剩余" : "即将完成")
                            .scaledMono(8.5)
                            .foregroundStyle(Theme.muted)
                        Text(remaining > 0 ? "\(remaining) 秒" : "请稍候")
                            .scaledFont(size: 17, weight: .semibold, design: .rounded)
                            .foregroundStyle(remaining > 0 ? Theme.amber : Theme.accent)
                            .monospacedDigit()
                    }
                }

                ProgressView(value: min(elapsed, total), total: total)
                    .tint(Theme.amber)

                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(loadingStages.enumerated()), id: \.offset) { index, title in
                        HStack(spacing: 7) {
                            Image(systemName: index < stage ? "checkmark.circle.fill" : (index == stage ? "arrow.right.circle.fill" : "circle"))
                                .scaledFont(size: 10, weight: .medium)
                                .foregroundStyle(index < stage ? Theme.green : (index == stage ? Theme.amber : Theme.muted.opacity(0.5)))
                            Text(title)
                                .scaledFont(size: 10.5, weight: index == stage ? .semibold : .regular)
                                .foregroundStyle(index == stage ? Theme.text : (index < stage ? Theme.secondary : Theme.muted))
                        }
                    }
                }

                Text(remaining > 0
                     ? "当前正在：\(loadingStages[stage]) · 最多等待约 45 秒"
                     : "已超过预计时间，正在收尾并读取结果…")
                    .scaledMono(9)
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel(padding: 16)
        }
    }

    private func loadingStageIndex(_ elapsed: TimeInterval) -> Int {
        switch elapsed {
        case ..<2: return 0
        case ..<6: return 1
        case ..<14: return 2
        case ..<28: return 3
        default: return 4
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.amber.opacity(0.14))
                Image(systemName: "building.columns.fill")
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(Theme.amber)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 3) {
                Text("中国裁判文书网 · 案例检索")
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("支持高级检索，分类与字段对照中国裁判文书网；使用你本人已登录的浏览器会话")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
        }
        .panel(padding: 16)
    }

    private var advancedFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("高级检索")
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("字段与分类对照中国裁判文书网")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Button("清空条件") { clearAdvanced() }
                    .buttonStyle(GhostButtonStyle())
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 12, alignment: .top)],
                      alignment: .leading, spacing: 12) {
                optionPicker("关键词范围", selection: $keywordScope, options: scopes.map { ($0, $0) })
                textField("案由", text: $cause, placeholder: "如：民间借贷纠纷、劳动争议")
                textField("案件名称", text: $caseName, placeholder: "案件名称关键词")
                textField("案号", text: $caseNo, placeholder: "如：（2025）最高法民申3442号")
                textField("法院名称", text: $courtName, placeholder: "如：最高人民法院")
                textField("省份", text: $province, placeholder: "如：山东省")
                textField("城市", text: $city, placeholder: "如：青岛市")
                optionPicker("法院层级", selection: $courtLevel, options: courtLevels)
                optionPicker("案件类型", selection: $caseType, options: caseTypes)
                optionPicker("审判程序", selection: $procedureType, options: procedures)
                optionPicker("文书类型", selection: $documentType, options: documentTypes)
                textField("裁判日期起", text: $dateFrom, placeholder: "YYYY-MM-DD")
                textField("裁判日期止", text: $dateTo, placeholder: "YYYY-MM-DD")
                optionPicker("案例等级", selection: $caseLevel, options: caseLevels)
                optionPicker("公开类型", selection: $publicType, options: publicTypes)
                textField("审判人员", text: $judge, placeholder: "法官姓名")
                textField("当事人", text: $party, placeholder: "当事人名称")
                textField("律所", text: $lawFirm, placeholder: "律师事务所")
                textField("律师", text: $lawyer, placeholder: "律师姓名")
                textField("法律依据", text: $legalBasis, placeholder: "如：《中华人民共和国民法典》第五百八十五条")
            }
        }
        .panel(padding: 16)
    }

    private func textField(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .scaledFont(size: 10.5)
                .foregroundStyle(Theme.secondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .scaledFont(size: 12)
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 7).fill(Theme.bg))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.border, lineWidth: 1))
        }
    }

    private func optionPicker(_ label: String, selection: Binding<String>, options: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .scaledFont(size: 10.5)
                .foregroundStyle(Theme.secondary)
            Picker("", selection: selection) {
                ForEach(options, id: \.0) { option in
                    Text(option.1).tag(option.0)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 7).fill(Theme.bg))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.border, lineWidth: 1))
        }
    }

    private func clearAdvanced() {
        keywordScope = "全文"
        cause = ""; caseName = ""; caseNo = ""; courtName = ""
        province = ""; city = ""
        courtLevel = ""; caseType = ""; procedureType = ""; documentType = ""
        dateFrom = ""; dateTo = ""; caseLevel = ""; publicType = ""
        judge = ""; party = ""; lawFirm = ""; lawyer = ""; legalBasis = ""
    }

    private func caseCard(_ item: CaseSearchItem) -> some View {
        let selected = selectedIDs.contains(item.id)
        return HStack(alignment: .top, spacing: 12) {
            Button {
                if selected {
                    selectedIDs.remove(item.id)
                } else {
                    selectedIDs.insert(item.id)
                }
            } label: {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .scaledFont(size: 17, weight: .medium)
                    .foregroundStyle(selected ? Theme.accent : Theme.muted)
                    .padding(.top, 2)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 7) {
                Text(item.title)
                    .scaledFont(size: 13.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 6) {
                    if !item.caseNo.isEmpty { TagChip(text: item.caseNo, tint: Theme.accent) }
                    if !item.court.isEmpty { TagChip(text: item.court, tint: Theme.green) }
                    if !item.judgmentDate.isEmpty { TagChip(text: item.judgmentDate, tint: Theme.secondary) }
                    if !item.procedure.isEmpty { TagChip(text: item.procedure, tint: Theme.purple) }
                    if item.tags.contains(where: { $0.contains("指导性") }) {
                        TagChip(text: "指导性案例", tint: Theme.amber)
                    }
                }

                if !item.reason.isEmpty {
                    Text(item.reason)
                        .scaledFont(size: 11.5)
                        .foregroundStyle(Theme.secondary)
                        .lineSpacing(4)
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                }

                HStack(spacing: 10) {
                    Button(articleLoadingID == item.id ? "加载原文中…" : "在 OpenLawyer 中打开原文") {
                        openArticle(item)
                    }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(item.url.isEmpty || articleLoadingID == item.id)
                    Button("复制案号") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(item.caseNo, forType: .string)
                        app.showToast("案号已复制")
                    }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(item.caseNo.isEmpty)
                    Spacer()
                    Text(item.source)
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(padding: 16)
    }

    private func openArticle(_ item: CaseSearchItem) {
        guard !item.url.isEmpty else { return }
        articleLoadingID = item.id
        Task {
            let response = await app.fetchCaseArticle(url: item.url)
            await MainActor.run {
                articleLoadingID = nil
                if response.ok {
                    articleSheet = CaseArticleSheetData(title: item.title, text: response.text)
                } else if response.restricted == true || response.message.contains("不公开") {
                    app.articleNotice = response.message.isEmpty ? "该文书属于依法不公开内容，中国裁判文书网不提供原文查看。" : response.message
                } else {
                    app.showToast(response.message.isEmpty ? "原文加载失败" : response.message)
                }
            }
        }
    }

    /// 识别检索框里直接输入的自然语言条件，并自动回填到高级检索字段。
    private func applySmartConditionsIfNeeded() {
        let raw = trimmedQuery
        guard !raw.isEmpty, let parsed = CaseSearchIntent.parseConditions(from: raw) else { return }
        let structuredValues = [
            parsed.cause, parsed.caseNo, parsed.courtName, parsed.province, parsed.city,
            parsed.courtLevel, parsed.caseType, parsed.procedureType, parsed.documentType,
            parsed.dateFrom, parsed.dateTo, parsed.keywordScope
        ].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let queryChanged = parsed.query != raw
        guard !structuredValues.isEmpty || queryChanged else { return }

        if let value = parsed.keywordScope, !value.isEmpty { keywordScope = value }
        if let value = parsed.cause, !value.isEmpty { cause = value }
        if let value = parsed.caseNo, !value.isEmpty { caseNo = value }
        if let value = parsed.courtName, !value.isEmpty { courtName = value }
        if let value = parsed.province, !value.isEmpty { province = value }
        if let value = parsed.city, !value.isEmpty { city = value }
        if let value = parsed.courtLevel, !value.isEmpty { courtLevel = value }
        if let value = parsed.caseType, !value.isEmpty { caseType = value }
        if let value = parsed.procedureType, !value.isEmpty { procedureType = value }
        if let value = parsed.documentType, !value.isEmpty { documentType = value }
        if let value = parsed.dateFrom, !value.isEmpty { dateFrom = value }
        if let value = parsed.dateTo, !value.isEmpty { dateTo = value }
        if queryChanged { query = parsed.query }

        var summary: [String] = []
        if let value = parsed.cause, !value.isEmpty { summary.append("案由：\(value)") }
        if let value = parsed.province, !value.isEmpty { summary.append(value) }
        if let value = parsed.city, !value.isEmpty { summary.append(value) }
        if let value = parsed.dateFrom, !value.isEmpty {
            summary.append("\(value) 至 \(parsed.dateTo ?? value)")
        }
        if let value = parsed.courtName, !value.isEmpty { summary.append("法院：\(value)") }
        if let value = parsed.caseNo, !value.isEmpty { summary.append("案号：\(value)") }
        if let value = parsed.caseType, !value.isEmpty {
            let label = caseTypes.first { $0.0 == value }?.1 ?? value
            summary.append(label)
        }
        if let value = parsed.documentType, !value.isEmpty {
            let label = documentTypes.first { $0.0 == value }?.1 ?? value
            summary.append(label)
        }
        if !summary.isEmpty {
            withAnimation(.easeOut(duration: 0.16)) { showAdvanced = true }
            app.showToast("已识别检索条件：" + summary.joined(separator: " · "))
        }
    }

    private func runSearch() {
        guard !loading else { return }
        applySmartConditionsIfNeeded()
        guard hasAnyFilter else { return }
        searched = true
        needLogin = false
        message = ""
        results = []
        selectedIDs = []
        let request = CaseSearchRequest(
            query: trimmedQuery,
            limit: 50,
            keywordScope: keywordScope,
            cause: cause.trimmingCharacters(in: .whitespacesAndNewlines),
            caseName: caseName.trimmingCharacters(in: .whitespacesAndNewlines),
            caseNo: caseNo.trimmingCharacters(in: .whitespacesAndNewlines),
            courtName: courtName.trimmingCharacters(in: .whitespacesAndNewlines),
            province: province.trimmingCharacters(in: .whitespacesAndNewlines),
            city: city.trimmingCharacters(in: .whitespacesAndNewlines),
            courtLevel: courtLevel,
            caseType: caseType,
            procedureType: procedureType,
            documentType: documentType,
            dateFrom: dateFrom.trimmingCharacters(in: .whitespacesAndNewlines),
            dateTo: dateTo.trimmingCharacters(in: .whitespacesAndNewlines),
            caseLevel: caseLevel,
            publicType: publicType,
            judge: judge.trimmingCharacters(in: .whitespacesAndNewlines),
            party: party.trimmingCharacters(in: .whitespacesAndNewlines),
            lawFirm: lawFirm.trimmingCharacters(in: .whitespacesAndNewlines),
            lawyer: lawyer.trimmingCharacters(in: .whitespacesAndNewlines),
            legalBasis: legalBasis.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        let effectiveRequest = CaseSearchNaturalLanguage.refine(request) ?? request
        let displayQuery = describeSearch(effectiveRequest)
        activeSearchLabel = displayQuery
        searchStartedAt = Date()
        loading = true
        Task {
            let response = await app.searchCasesOnline(effectiveRequest)
            await MainActor.run {
                loading = false
                searchStartedAt = nil
                let responseQuery = response.query?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                searchedQuery = responseQuery.isEmpty ? displayQuery : responseQuery
                results = response.items
                totalCount = response.count
                needLogin = response.needLogin
                if response.needLogin {
                    message = "请先到「设置 → 案例检索」打开中国裁判文书网登录窗口，完成登录后再检索。"
                } else {
                    message = response.ok && !response.items.isEmpty ? "" : (response.message.isEmpty ? "未检索到相关文书" : response.message)
                }
            }
        }
    }

    private func describeSearch(_ request: CaseSearchRequest) -> String {
        var parts: [String] = []
        if !request.query.isEmpty { parts.append(request.query) }
        if let cause = request.cause, !cause.isEmpty { parts.append("案由：\(cause)") }
        if let no = request.caseNo, !no.isEmpty { parts.append("案号：\(no)") }
        if let party = request.party, !party.isEmpty { parts.append("当事人：\(party)") }
        if let firm = request.lawFirm, !firm.isEmpty { parts.append("律所：\(firm)") }
        if let lawyer = request.lawyer, !lawyer.isEmpty { parts.append("律师：\(lawyer)") }
        if let court = request.courtName, !court.isEmpty { parts.append("法院：\(court)") }
        if let province = request.province, !province.isEmpty { parts.append(province) }
        if let city = request.city, !city.isEmpty { parts.append(city) }
        if let name = request.caseName, !name.isEmpty { parts.append("案件名称：\(name)") }
        return parts.isEmpty ? "高级检索" : parts.joined(separator: " · ")
    }
}
