import SwiftUI
import AppKit
import OpenLawyerCore

// MARK: - 办案 › 文书模板库

struct LegalDocumentsSection: View {
    @EnvironmentObject var app: AppState
    @State private var query = ""
    @State private var selectedCategory = "全部"
    @State private var showPublicLibrary = false
    @State private var detailTemplate: LegalDocumentTemplate?
    @State private var draftingTemplate: LegalDocumentTemplate?
    @State private var importing = false
    @State private var importMessage = ""

    private var categories: [String] {
        ["全部"] + LegalDocumentTemplateLibrary.categories(in: app.documentTemplates)
    }

    private var filteredTemplates: [LegalDocumentTemplate] {
        LegalDocumentTemplateLibrary.search(query, category: selectedCategory, in: app.documentTemplates)
    }

    private var importedPublicCount: Int {
        app.documentTemplates.filter { $0.isPublicStandard && !$0.builtin }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerPanel
            searchPanel
            gridPanel
        }
        .sheet(isPresented: $showPublicLibrary) {
            PublicDocumentTemplateLibrarySheet()
                .environmentObject(app)
        }
        .sheet(item: $detailTemplate) { template in
            LegalDocumentTemplateDetailSheet(template: template)
                .environmentObject(app)
        }
        .sheet(item: $draftingTemplate) { template in
            DocumentDraftingSheet(reviewRecord: nil, initialTemplate: template)
                .environmentObject(app)
        }
    }

    private var headerPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("文书模板与起草")
                        .scaledFont(size: 12.5, weight: .medium)
                        .foregroundStyle(Theme.text)
                    Text("导入律师自有文书模板、检索模板，或把国内公开标准文书模板导入系统；阅卷分析完成后可直接选择模板起草文书。")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button {
                    pickTemplateFiles()
                } label: {
                    Label("导入模板文件", systemImage: "square.and.arrow.down")
                        .scaledFont(size: 11.5, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(importing)
                .help("支持 PDF、Word、RTF、TXT、Markdown 文书模板，本地解析，不上传原文件")

                Button {
                    showPublicLibrary = true
                } label: {
                    Label("公开标准模板库", systemImage: "building.columns")
                        .scaledFont(size: 11.5, weight: .medium)
                }
                .buttonStyle(PrimaryButtonStyle())
                .help("浏览并导入国内公开常用标准文书模板：起诉状、答辩状、上诉状、保全申请、执行申请、仲裁、律师函、法律意见书等")
            }

            HStack(spacing: 10) {
                statChip("模板总数", value: "\(app.documentTemplates.count)", tint: Theme.accent)
                statChip("内置常用", value: "\(app.documentTemplates.filter(\.builtin).count)", tint: Theme.teal)
                statChip("公开标准已导入", value: "\(importedPublicCount) / \(LegalDocumentTemplateLibrary.publicCatalog.count)", tint: Theme.purple)
                statChip("我的/导入模板", value: "\(app.documentTemplates.filter { !$0.builtin }.count)", tint: Theme.amber)
                Spacer()
                if importing {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text(importMessage)
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .panel(padding: 14)
    }

    private func statChip(_ title: String, value: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text(title)
                .scaledFont(size: 9.5)
                .foregroundStyle(Theme.muted)
            Text(value)
                .scaledMono(10)
                .foregroundStyle(Theme.text)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.panelAlt.opacity(0.75)))
    }

    private var searchPanel: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .scaledFont(size: 11.5)
                    .foregroundStyle(Theme.muted)
                TextField("查询文书模板：输入名称、案由、类别或关键词，例如：起诉状、答辩、保全、劳动仲裁、律师函…", text: $query)
                    .textFieldStyle(.plain)
                    .scaledFont(size: 12)
                    .foregroundStyle(Theme.text)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .scaledFont(size: 11)
                            .foregroundStyle(Theme.muted)
                    }
                    .buttonStyle(.plain)
                }
                Text("\(filteredTemplates.count) / \(app.documentTemplates.count)")
                    .scaledMono(9.5)
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panel))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(categories, id: \.self) { item in
                        let selected = selectedCategory == item
                        Button {
                            selectedCategory = item
                        } label: {
                            HStack(spacing: 5) {
                                if item == "全部" {
                                    Image(systemName: "square.grid.2x2")
                                        .scaledFont(size: 9)
                                }
                                Text(item)
                                    .scaledFont(size: 10.5, weight: selected ? .semibold : .medium)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(
                                Capsule().fill(selected ? Theme.accent.opacity(0.16) : Theme.panelAlt.opacity(0.75))
                            )
                            .foregroundStyle(selected ? Theme.accent : Theme.secondary)
                            .overlay(
                                Capsule().stroke(selected ? Theme.accent.opacity(0.45) : Theme.border.opacity(0.7), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .panel(padding: 14)
    }

    private var gridPanel: some View {
        Group {
            if filteredTemplates.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: app.documentTemplates.isEmpty ? "doc.badge.plus" : "doc.text.magnifyingglass")
                        .scaledFont(size: 28, weight: .light)
                        .foregroundStyle(Theme.muted)
                    Text(app.documentTemplates.isEmpty ? "还没有文书模板" : "没有找到匹配的文书模板")
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text(app.documentTemplates.isEmpty
                         ? "点击「导入模板文件」导入律师自有模板，或从「公开标准模板库」导入国内公开常用标准文书格式。"
                         : "可以更换关键词或清空类别筛选，也可以从「公开标准模板库」继续导入标准模板。")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                    HStack(spacing: 8) {
                        if !query.isEmpty || selectedCategory != "全部" {
                            Button("清空筛选") {
                                query = ""
                                selectedCategory = "全部"
                            }
                            .buttonStyle(GhostButtonStyle())
                        }
                        Button("从公开标准模板库导入") {
                            showPublicLibrary = true
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 42)
                .panel(padding: 16)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text("文书模板")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Text("\(filteredTemplates.count)")
                            .scaledMono(9)
                            .foregroundStyle(Theme.muted)
                        Spacer()
                        Text("导入模板保存在本机；模板仅提供文书结构与体例，不替代律师核验")
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.muted)
                    }
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 310), spacing: 12, alignment: .top)],
                        alignment: .leading,
                        spacing: 12
                    ) {
                        ForEach(filteredTemplates) { template in
                            LegalDocumentTemplateCard(template: template) {
                                detailTemplate = template
                            } onDraft: {
                                draftingTemplate = template
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - 导入模板文件

    private func pickTemplateFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = ContractFileImporter.allowedTypes
        panel.prompt = "导入模板"
        panel.message = "选择一份或多份文书模板文件（PDF、Word、RTF、TXT、Markdown）"
        if panel.runModal() == .OK {
            importTemplateFiles(panel.urls)
        }
    }

    @MainActor
    private func importTemplateFiles(_ urls: [URL]) {
        guard !urls.isEmpty, !importing else { return }
        importing = true
        importMessage = "正在读取模板文件 1/\(urls.count)…"
        Task { @MainActor in
            var templates: [LegalDocumentTemplate] = []
            var failed: [String] = []
            for (index, url) in urls.enumerated() {
                importMessage = "正在读取模板文件 \(index + 1)/\(urls.count)：\(url.lastPathComponent)"
                await Task.yield()
                if let text = ContractFileImporter.read(url) {
                    let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if clean.count >= 10 {
                        let title = url.deletingPathExtension().lastPathComponent
                        templates.append(
                            LegalDocumentTemplateLibrary.importedTemplate(
                                title: title,
                                body: clean,
                                source: "导入模板文件 · \(url.lastPathComponent)"
                            )
                        )
                    } else {
                        failed.append(url.lastPathComponent)
                    }
                } else {
                    failed.append(url.lastPathComponent)
                }
            }
            let added = app.addImportedDocumentTemplates(templates)
            importing = false
            importMessage = ""
            if added > 0 {
                app.showToast(failed.isEmpty ? "已导入 \(added) 个文书模板" : "已导入 \(added) 个文书模板，\(failed.count) 个文件读取失败")
            } else {
                app.showToast("未导入任何模板：\(failed.prefix(2).joined(separator: "、"))")
            }
        }
    }
}

private struct LegalDocumentTemplateCard: View {
    let template: LegalDocumentTemplate
    let onPreview: () -> Void
    let onDraft: () -> Void

    private var badgeText: String {
        if template.builtin { return "内置" }
        if template.isPublicStandard { return "公开标准" }
        return "我的/导入"
    }

    private var badgeTint: Color {
        if template.builtin { return Theme.teal }
        if template.isPublicStandard { return Theme.purple }
        return Theme.amber
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(badgeTint.opacity(0.13))
                    Image(systemName: template.category.contains("刑事") ? "shield.lefthalf.filled" : "doc.text.fill")
                        .scaledFont(size: 12, weight: .semibold)
                        .foregroundStyle(badgeTint)
                }
                .frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 3) {
                    Text(template.name)
                        .scaledFont(size: 13.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                    HStack(spacing: 5) {
                        Text(template.category)
                            .scaledMono(8.5)
                            .foregroundStyle(Theme.accent)
                        Text("·")
                            .foregroundStyle(Theme.muted)
                        Text("\(template.charCount) 字")
                            .scaledMono(8.5)
                            .foregroundStyle(Theme.muted)
                    }
                }
                Spacer()
                Text(badgeText)
                    .scaledMono(8)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(badgeTint.opacity(0.14)))
                    .foregroundStyle(badgeTint)
            }

            Text(template.summary.isEmpty ? "导入文书模板" : template.summary)
                .scaledFont(size: 10.5)
                .foregroundStyle(Theme.secondary)
                .lineSpacing(2)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !template.outline.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(template.outline.prefix(4), id: \.self) { item in
                            Text(item)
                                .scaledFont(size: 9)
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Theme.panelAlt))
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "tray.and.arrow.down")
                    .scaledFont(size: 8.5)
                    .foregroundStyle(Theme.muted)
                Text(template.source)
                    .scaledFont(size: 9)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }

            HStack(spacing: 6) {
                Button("查看模板") { onPreview() }
                    .buttonStyle(GhostButtonStyle())
                Button("起草文书") { onDraft() }
                    .buttonStyle(PrimaryButtonStyle())
                Spacer()
            }
        }
        .panel(padding: 14)
    }
}

// MARK: - 模板详情

struct LegalDocumentTemplateDetailSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let template: LegalDocumentTemplate

    @State private var showDrafting = false
    @State private var confirmDelete = false

    private var liveTemplate: LegalDocumentTemplate {
        app.documentTemplates.first { $0.id == template.id } ?? template
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Text(liveTemplate.name)
                            .scaledFont(size: 17, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Text(liveTemplate.category)
                            .scaledMono(8.5)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Theme.accent.opacity(0.12)))
                            .foregroundStyle(Theme.accent)
                        Text(liveTemplate.builtin ? "内置模板" : (liveTemplate.isPublicStandard ? "公开标准模板" : "我的/导入模板"))
                            .scaledMono(8.5)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Theme.panelAlt))
                            .foregroundStyle(Theme.secondary)
                    }
                    Text("\(liveTemplate.source) · \(liveTemplate.charCount) 字 · \(liveTemplate.outline.count) 个结构段落")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("复制正文") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(liveTemplate.body, forType: .string)
                    app.showToast("模板正文已复制")
                }
                .buttonStyle(GhostButtonStyle())
                if !liveTemplate.builtin {
                    Button("删除") { confirmDelete = true }
                        .buttonStyle(DangerButtonStyle())
                }
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button {
                    showDrafting = true
                } label: {
                    Label("用此模板起草文书", systemImage: "square.and.pencil")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            .padding(18)
            .background(Theme.panel)

            Divider().overlay(Theme.border)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !liveTemplate.summary.isEmpty {
                        Text(liveTemplate.summary)
                            .scaledFont(size: 11.5)
                            .foregroundStyle(Theme.secondary)
                            .lineSpacing(3)
                            .panel(padding: 12)
                    }
                    if !liveTemplate.fields.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("模板关键要素")
                                .scaledFont(size: 12, weight: .semibold)
                                .foregroundStyle(Theme.text)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 8)], alignment: .leading, spacing: 8) {
                                ForEach(liveTemplate.fields) { field in
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(field.label)
                                            .scaledFont(size: 10.5, weight: .semibold)
                                            .foregroundStyle(Theme.text)
                                        Text(field.placeholder.isEmpty ? "按模板要求填写" : field.placeholder)
                                            .scaledFont(size: 9.5)
                                            .foregroundStyle(Theme.muted)
                                            .lineLimit(2)
                                    }
                                    .padding(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.panelAlt.opacity(0.65)))
                                }
                            }
                        }
                        .panel(padding: 12)
                    }
                    if !liveTemplate.outline.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("文书结构")
                                .scaledFont(size: 12, weight: .semibold)
                                .foregroundStyle(Theme.text)
                            ForEach(Array(liveTemplate.outline.enumerated()), id: \.offset) { index, line in
                                HStack(alignment: .top, spacing: 7) {
                                    Text("\(index + 1)")
                                        .scaledMono(8.5)
                                        .foregroundStyle(Theme.accent)
                                        .frame(width: 16, height: 16)
                                        .background(Circle().fill(Theme.accent.opacity(0.12)))
                                    Text(line)
                                        .scaledFont(size: 11)
                                        .foregroundStyle(Theme.secondary)
                                }
                            }
                        }
                        .panel(padding: 12)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("模板正文")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Text(liveTemplate.body)
                            .font(.custom("Songti SC", size: 13))
                            .foregroundStyle(Color(hex: 0x1C2028))
                            .lineSpacing(6)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(18)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white))
                    }
                }
                .padding(18)
            }
            .background(Theme.bg)
        }
        .frame(width: 780, height: 650)
        .background(Theme.bg)
        .sheet(isPresented: $showDrafting) {
            DocumentDraftingSheet(reviewRecord: nil, initialTemplate: liveTemplate)
                .environmentObject(app)
        }
        .alert("删除文书模板？", isPresented: $confirmDelete) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                app.deleteDocumentTemplate(liveTemplate)
                dismiss()
            }
        } message: {
            Text("删除后该模板将从本机模板库移除，不会影响工作文档里已经保存的文书。")
        }
    }
}

// MARK: - 国内公开标准文书模板库

struct PublicDocumentTemplateLibrarySheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var selectedIDs: Set<String> = []

    private var importedIDs: Set<String> {
        Set(app.documentTemplates.map(\.id))
    }

    private var catalog: [LegalDocumentTemplate] {
        let tokens = query.lowercased().split(whereSeparator: { $0.isWhitespace || $0 == "，" || $0 == "," }).map(String.init)
        guard !tokens.isEmpty else { return LegalDocumentTemplateLibrary.publicCatalog }
        return LegalDocumentTemplateLibrary.publicCatalog.filter { item in
            tokens.allSatisfy { item.searchText.contains($0) }
        }
    }

    private var pendingImportable: [LegalDocumentTemplate] {
        catalog.filter { !importedIDs.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("国内公开标准文书模板库")
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("按现行法律文书通行格式整理的常用标准模板；勾选后导入系统，导入后即可在「办案 → 文书」查询、预览和起草。")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.muted)
                TextField("查询公开标准模板，例如：上诉状、保全、执行、劳动仲裁、取保候审、律师函…", text: $query)
                    .textFieldStyle(.plain)
                    .scaledFont(size: 11.5)
                    .foregroundStyle(Theme.text)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .scaledFont(size: 11)
                            .foregroundStyle(Theme.muted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.border, lineWidth: 1))

            HStack(spacing: 8) {
                Button {
                    let selectable = Set(pendingImportable.map(\.id))
                    if selectable.isSubset(of: selectedIDs) {
                        selectedIDs.subtract(selectable)
                    } else {
                        selectedIDs.formUnion(selectable)
                    }
                } label: {
                    Label("选择全部未导入（\(pendingImportable.count)）", systemImage: "checklist")
                        .scaledFont(size: 11, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(pendingImportable.isEmpty)

                Spacer()
                Text("公开标准库 \(catalog.count) 项 · 已导入 \(app.documentTemplates.filter { $0.isPublicStandard && !$0.builtin }.count) 项 · 已选 \(selectedIDs.count) 项")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                Button {
                    let ids = Array(selectedIDs)
                    let added = app.importPublicDocumentTemplates(ids: ids)
                    if added > 0 { selectedIDs.removeAll() }
                } label: {
                    Label("导入所选（\(selectedIDs.count)）", systemImage: "tray.and.arrow.down")
                        .scaledFont(size: 11.5, weight: .semibold)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(selectedIDs.isEmpty)
            }

            Divider().overlay(Theme.border)

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(catalog) { item in
                        publicRow(item)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: .infinity)

            Text("说明：模板为公开通行文书格式整理，具体案件应结合证据、管辖法院及现行法律核验后使用；导入后保存在本机，可随时删除。")
                .scaledFont(size: 9.5)
                .foregroundStyle(Theme.muted)
        }
        .padding(18)
        .frame(width: 760, height: 640)
        .background(Theme.bg)
    }

    private func publicRow(_ item: LegalDocumentTemplate) -> some View {
        let isImported = importedIDs.contains(item.id)
        let isSelected = selectedIDs.contains(item.id)
        return HStack(alignment: .top, spacing: 10) {
            Button {
                guard !isImported else { return }
                if isSelected {
                    selectedIDs.remove(item.id)
                } else {
                    selectedIDs.insert(item.id)
                }
            } label: {
                Image(systemName: isImported ? "checkmark.seal.fill" : (isSelected ? "checkmark.square.fill" : "square"))
                    .scaledFont(size: 15, weight: .medium)
                    .foregroundStyle(isImported ? Theme.green : (isSelected ? Theme.accent : Theme.muted))
                    .padding(.top, 1)
            }
            .buttonStyle(.plain)
            .disabled(isImported)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .scaledFont(size: 12.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text(item.category)
                        .scaledMono(8)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.purple.opacity(0.12)))
                        .foregroundStyle(Theme.purple)
                    if isImported {
                        Text("已导入")
                            .scaledMono(8)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.green.opacity(0.12)))
                            .foregroundStyle(Theme.green)
                    }
                }
                Text(item.summary)
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(2)
                    .lineLimit(2)
                HStack(spacing: 8) {
                    Text("\(item.charCount) 字")
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                    Text(item.source)
                        .scaledFont(size: 9)
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    if !isImported {
                        Button("仅导入此项") {
                            _ = app.importPublicDocumentTemplates(ids: [item.id])
                            selectedIDs.remove(item.id)
                        }
                        .buttonStyle(GhostButtonStyle())
                    }
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isSelected ? Theme.accent.opacity(0.07) : Theme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(isSelected ? Theme.accent.opacity(0.4) : Theme.border, lineWidth: 1)
        )
    }
}

// MARK: - 文书起草流程（选择模板 → 补充要求 → 起草 → 编辑保存）

struct DocumentDraftingSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let reviewRecord: EvidenceReviewRecord?
    var initialTemplate: LegalDocumentTemplate? = nil

    private enum Phase {
        case pick
        case compose
        case result
    }

    @State private var phase: Phase = .pick
    @State private var didInit = false
    @State private var query = ""
    @State private var category = "全部"
    @State private var selectedTemplate: LegalDocumentTemplate?
    @State private var facts = ""
    @State private var extra = ""
    @State private var generating = false
    @State private var status = ""
    @State private var errorMessage = ""
    @State private var draftText = ""
    @State private var draftSourceText = ""
    @State private var draftSourceRTF: String?
    @State private var draftReloadToken = UUID().uuidString
    @State private var draftBridge = EvidenceEditorBridge()
    @State private var draftTask: Task<Void, Never>?
    @State private var showPublicLibrary = false
    @State private var importing = false
    @State private var importMessage = ""
    @State private var savedURL: URL?
    @State private var isDirtyDraft = false

    private var categories: [String] {
        ["全部"] + LegalDocumentTemplateLibrary.categories(in: app.documentTemplates)
    }

    private var filteredTemplates: [LegalDocumentTemplate] {
        LegalDocumentTemplateLibrary.search(query, category: category, in: app.documentTemplates)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Theme.border)
            Group {
                if generating {
                    generatingView
                } else {
                    switch phase {
                    case .pick:
                        pickView
                    case .compose:
                        composeView
                    case .result:
                        resultView
                    }
                }
            }
        }
        .frame(width: 920, height: 720)
        .background(Theme.bg)
        .onAppear {
            guard !didInit else { return }
            didInit = true
            if let initialTemplate {
                selectedTemplate = initialTemplate
                phase = .compose
            }
        }
        .onDisappear {
            draftTask?.cancel()
        }
        .sheet(isPresented: $showPublicLibrary) {
            PublicDocumentTemplateLibrarySheet()
                .environmentObject(app)
        }
    }

    private var currentTemplate: LegalDocumentTemplate? {
        selectedTemplate
    }

    private var header: some View {
        HStack(spacing: 10) {
            if phase != .pick, !generating {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        phase = .pick
                    }
                } label: {
                    Label("重新选择模板", systemImage: "chevron.left")
                        .scaledFont(size: 11, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())
            }
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Theme.accent.opacity(0.14))
                Image(systemName: reviewRecord == nil ? "doc.on.doc.fill" : "doc.text.fill")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(Theme.accent)
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(headerTitle)
                    .scaledFont(size: 15.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text(headerSubtitle)
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer()
            if phase == .pick, !generating {
                Button {
                    showPublicLibrary = true
                } label: {
                    Label("公开标准模板库", systemImage: "building.columns")
                        .scaledFont(size: 11, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())
                Button {
                    pickTemplateFiles()
                } label: {
                    Label("导入模板文件", systemImage: "square.and.arrow.down")
                        .scaledFont(size: 11, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(importing)
            }
            Button("关闭") { dismiss() }
                .buttonStyle(GhostButtonStyle())
                .disabled(generating)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(Theme.panel)
    }

    private var headerTitle: String {
        if generating { return "正在起草文书" }
        switch phase {
        case .pick: return "起草文书 · 选择文书模板"
        case .compose: return currentTemplate.map { "准备起草《\($0.name)》" } ?? "准备起草文书"
        case .result: return currentTemplate.map { "《\($0.name)》起草完成" } ?? "文书起草完成"
        }
    }

    private var headerSubtitle: String {
        if let reviewRecord {
            return "基于本次阅卷分析（\(reviewRecord.caseTypeTitle) · \(reviewRecord.materialTitles.joined(separator: " · ")) · 阅卷报告 \(reviewRecord.result.count) 字）起草"
        }
        return "选择模板并填写案情材料，起草完成后可直接编辑并保存到工作文档"
    }

    // MARK: 选择模板

    private var pickView: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let reviewRecord {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .scaledFont(size: 12)
                        .foregroundStyle(Theme.green)
                    Text("已关联本次阅卷分析：\(reviewRecord.caseTypeTitle) · \(reviewRecord.materialTitles.joined(separator: " · ")) · \(reviewRecord.result.count) 字报告")
                        .scaledFont(size: 10.5, weight: .medium)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                    Spacer()
                    Text("选择模板后可直接起草")
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.green.opacity(0.08)))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.green.opacity(0.25), lineWidth: 1))
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.muted)
                TextField("查询模板名称、类别或关键词，例如：起诉状、答辩、代理词、保全、执行、劳动仲裁…", text: $query)
                    .textFieldStyle(.plain)
                    .scaledFont(size: 11.5)
                    .foregroundStyle(Theme.text)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .scaledFont(size: 11)
                            .foregroundStyle(Theme.muted)
                    }
                    .buttonStyle(.plain)
                }
                Text("\(filteredTemplates.count) / \(app.documentTemplates.count)")
                    .scaledMono(9)
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.border, lineWidth: 1))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(categories, id: \.self) { item in
                        let selected = category == item
                        Button {
                            category = item
                        } label: {
                            Text(item)
                                .scaledFont(size: 10, weight: selected ? .semibold : .medium)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(selected ? Theme.accent.opacity(0.16) : Theme.panelAlt.opacity(0.75)))
                                .foregroundStyle(selected ? Theme.accent : Theme.secondary)
                                .overlay(Capsule().stroke(selected ? Theme.accent.opacity(0.45) : Theme.border.opacity(0.7), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
            }

            if importing {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(importMessage)
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.secondary)
                }
            }

            if filteredTemplates.isEmpty {
                VStack(spacing: 9) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .scaledFont(size: 24, weight: .light)
                        .foregroundStyle(Theme.muted)
                    Text("没有找到匹配的文书模板")
                        .scaledFont(size: 12.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("可以换个关键词，或从公开标准模板库导入更多模板，也可以导入自己的模板文件。")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                    HStack(spacing: 8) {
                        if !query.isEmpty || category != "全部" {
                            Button("清空筛选") {
                                query = ""
                                category = "全部"
                            }
                            .buttonStyle(GhostButtonStyle())
                        }
                        Button("从公开标准模板库导入") {
                            showPublicLibrary = true
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        Button("导入模板文件") {
                            pickTemplateFiles()
                        }
                        .buttonStyle(GhostButtonStyle())
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .panel(padding: 16)
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 270), spacing: 10, alignment: .top)],
                        alignment: .leading,
                        spacing: 10
                    ) {
                        ForEach(filteredTemplates) { item in
                            draftingTemplateCard(item)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: .infinity)
            }
        }
        .padding(18)
    }

    private func draftingTemplateCard(_ item: LegalDocumentTemplate) -> some View {
        let selected = selectedTemplate?.id == item.id
        return Button {
            selectedTemplate = item
            errorMessage = ""
            withAnimation(.easeOut(duration: 0.15)) {
                phase = .compose
            }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .top, spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill((item.builtin ? Theme.teal : (item.isPublicStandard ? Theme.purple : Theme.amber)).opacity(0.13))
                        Image(systemName: "doc.text.fill")
                            .scaledFont(size: 11, weight: .semibold)
                            .foregroundStyle(item.builtin ? Theme.teal : (item.isPublicStandard ? Theme.purple : Theme.amber))
                    }
                    .frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .scaledFont(size: 12.5, weight: .semibold)
                            .foregroundStyle(Theme.text)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text("\(item.category) · \(item.charCount) 字")
                            .scaledMono(8)
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "arrow.right.circle")
                        .scaledFont(size: 13)
                        .foregroundStyle(selected ? Theme.accent : Theme.muted)
                }
                Text(item.summary.isEmpty ? "文书模板" : item.summary)
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(2)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(item.source)
                    .scaledFont(size: 8.5)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            .padding(11)
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Theme.accent.opacity(0.08) : Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(selected ? Theme.accent.opacity(0.45) : Theme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help("选择《\(item.name)》并进入起草准备")
    }

    // MARK: 准备起草

    private var composeView: some View {
        let template = selectedTemplate
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let template {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 7) {
                                Text(template.name)
                                    .scaledFont(size: 15, weight: .semibold)
                                    .foregroundStyle(Theme.text)
                                Text(template.category)
                                    .scaledMono(8.5)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Theme.accent.opacity(0.12)))
                                    .foregroundStyle(Theme.accent)
                                Text(template.builtin ? "内置模板" : (template.isPublicStandard ? "公开标准模板" : "我的/导入模板"))
                                    .scaledMono(8.5)
                                    .foregroundStyle(Theme.muted)
                            }
                            Text(template.summary)
                                .scaledFont(size: 11)
                                .foregroundStyle(Theme.secondary)
                                .lineSpacing(3)
                            if !template.outline.isEmpty {
                                Text("文书结构：" + template.outline.prefix(6).joined(separator: " / "))
                                    .scaledFont(size: 9.5)
                                    .foregroundStyle(Theme.muted)
                                    .lineLimit(2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .panel(padding: 13)
                    }

                    if let reviewRecord {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.seal.fill")
                                    .scaledFont(size: 10.5)
                                    .foregroundStyle(Theme.green)
                                Text("起草依据：本次阅卷分析")
                                    .scaledFont(size: 11.5, weight: .semibold)
                                    .foregroundStyle(Theme.text)
                                Spacer()
                                Text("\(reviewRecord.caseTypeTitle) · 报告 \(reviewRecord.result.count) 字 · 证据摘录 \(reviewRecord.evidenceContext.count) 字")
                                    .scaledMono(8.5)
                                    .foregroundStyle(Theme.muted)
                            }
                            if !reviewRecord.facts.isEmpty {
                                Text("案情说明：\(String(reviewRecord.facts.prefix(300)))\(reviewRecord.facts.count > 300 ? "…" : "")")
                                    .scaledFont(size: 10.5)
                                    .foregroundStyle(Theme.secondary)
                                    .lineSpacing(2)
                                    .lineLimit(3)
                            }
                            Text("系统会自动把閱卷分析报告、案情说明与证据材料摘录带入起草，不会要求重复上传。")
                                .scaledFont(size: 9.5)
                                .foregroundStyle(Theme.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .panel(padding: 12)
                    } else {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("案情与材料（必填）")
                                .scaledFont(size: 11.5, weight: .semibold)
                                .foregroundStyle(Theme.text)
                            ZStack(alignment: .topLeading) {
                                if facts.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Text("请填写当事人、时间经过、合同/事实、证据材料、诉讼请求等；信息缺失处会在文书中标注【待核实】。")
                                        .scaledFont(size: 11)
                                        .foregroundStyle(Theme.muted)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 10)
                                        .allowsHitTesting(false)
                                }
                                TextEditor(text: $facts)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.text)
                                    .scrollContentBackground(.hidden)
                                    .background(Color.clear)
                                    .frame(minHeight: 150, maxHeight: 220)
                                    .padding(4)
                            }
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.bg))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))
                        }
                        .panel(padding: 12)
                    }

                    VStack(alignment: .leading, spacing: 7) {
                        Text("补充要求（选填）")
                            .scaledFont(size: 11.5, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        ZStack(alignment: .topLeading) {
                            if extra.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text("例如：管辖法院写××区人民法院；诉讼请求金额为××元；站在原告/被告立场；重点回应对方关于诉讼时效的抗辩…")
                                    .scaledFont(size: 11)
                                    .foregroundStyle(Theme.muted)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 10)
                                    .allowsHitTesting(false)
                            }
                            TextEditor(text: $extra)
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.text)
                                .scrollContentBackground(.hidden)
                                .background(Color.clear)
                                .frame(minHeight: 78, maxHeight: 110)
                                .padding(4)
                        }
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.bg))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))
                    }
                    .panel(padding: 12)

                    if !errorMessage.isEmpty {
                        HStack(alignment: .top, spacing: 7) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Theme.amber)
                            Text(errorMessage)
                                .scaledFont(size: 11)
                                .foregroundStyle(Theme.red)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                        .panel(padding: 11)
                    }
                }
                .padding(18)
            }

            Divider().overlay(Theme.border)
            HStack(spacing: 9) {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { phase = .pick }
                } label: {
                    Label("重新选择模板", systemImage: "chevron.left")
                        .scaledFont(size: 11.5, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())
                Spacer()
                Text("起草完成后可直接编辑、导出 PDF 或保存 Word 到工作文档")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                Button {
                    startDrafting()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                        Text("开始起草")
                            .scaledFont(size: 12.5, weight: .semibold)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canStartDrafting)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Theme.panel)
        }
    }

    private var canStartDrafting: Bool {
        guard !generating, selectedTemplate != nil else { return false }
        if reviewRecord == nil, facts.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return false
        }
        return true
    }

    private var generatingView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
            Text("正在按《\(selectedTemplate?.name ?? "文书模板")》起草文书…")
                .scaledFont(size: 14, weight: .semibold)
                .foregroundStyle(Theme.text)
            Text(status.isEmpty ? "正在整理案件材料、证据与模板结构，请稍候…" : status)
                .scaledFont(size: 11)
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
            if let reviewRecord {
                Text("已将阅卷分析报告（\(reviewRecord.result.count) 字）与证据材料摘录带入起草")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
            }
            Button("取消起草") {
                draftTask?.cancel()
                draftTask = nil
                generating = false
                status = ""
                phase = .compose
            }
            .buttonStyle(DangerButtonStyle())
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(30)
    }

    // MARK: 起草结果编辑 / 保存

    private var resultView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .scaledFont(size: 12)
                    .foregroundStyle(Theme.green)
                Text("起草完成，可直接编辑")
                    .scaledFont(size: 11.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
                if isDirtyDraft {
                    Text("已修改未保存")
                        .scaledMono(8.5)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.amber.opacity(0.14)))
                        .foregroundStyle(Theme.amber)
                }
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(draftText, forType: .string)
                    app.showToast("文书全文已复制")
                } label: {
                    Label("复制全文", systemImage: "doc.on.doc")
                        .scaledFont(size: 11, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())
                Button {
                    app.exportPDF(title: selectedTemplate?.name ?? "法律文书", body: draftText)
                } label: {
                    Label("导出 PDF", systemImage: "doc.richtext")
                        .scaledFont(size: 11, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())
                Button {
                    phase = .compose
                } label: {
                    Label("调整后重新起草", systemImage: "arrow.clockwise")
                        .scaledFont(size: 11, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())
                Button {
                    saveDraftAndFinish()
                } label: {
                    Label("保存并完成", systemImage: "checkmark.circle.fill")
                        .scaledFont(size: 11.5, weight: .semibold)
                }
                .buttonStyle(PrimaryButtonStyle())
                .help("保存 Word 到工作文档并关闭窗口")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(Theme.panel)

            if !errorMessage.isEmpty {
                Text(errorMessage)
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.red)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.red.opacity(0.08))
            }

            EvidenceDocumentEditor(
                text: $draftText,
                baselineText: "",
                sourceText: draftSourceText,
                sourceRTF: draftSourceRTF,
                isMarkdownSource: false,
                reloadToken: draftReloadToken,
                bridge: draftBridge,
                onEdit: {
                    isDirtyDraft = true
                    savedURL = nil
                    errorMessage = ""
                }
            )
        }
    }

    // MARK: 动作

    private func startDrafting() {
        guard let template = selectedTemplate else { return }
        guard app.settings.isModelConfigured else {
            errorMessage = "模型尚未配置，请先到 设置 → 模型 填写接口地址、模型名称和 API Key。"
            return
        }
        if reviewRecord == nil, facts.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "请先填写案情与材料后再起草文书。"
            return
        }
        errorMessage = ""
        generating = true
        status = "正在整理案件材料与模板结构…"
        let settings = app.settings
        let review = reviewRecord
        let factsSnapshot = facts
        let extraSnapshot = extra
        let skillContext = (review?.skillRefs ?? [])
            .compactMap { app.skillPromptContext(kind: $0.kind, id: $0.refId) }
            .joined(separator: "\n\n")
        draftTask?.cancel()
        draftTask = Task { @MainActor in
            status = "正在按《\(template.name)》起草文书，请稍候…"
            let result = await LegalDocumentDrafter.draft(
                template: template,
                review: review,
                facts: factsSnapshot,
                extra: extraSnapshot,
                settings: settings,
                skillContext: skillContext
            )
            guard !Task.isCancelled else { return }
            generating = false
            status = ""
            switch result {
            case .success(let markdown):
                let attributed = EvidenceDocumentRenderer.markdownAttributed(markdown)
                let plain = attributed.string.trimmingCharacters(in: .whitespacesAndNewlines)
                let docText = plain.isEmpty ? markdown : plain
                draftText = docText
                draftSourceText = docText
                draftSourceRTF = EvidenceDocumentRenderer.cleanRTF(from: attributed)
                draftReloadToken = UUID().uuidString
                isDirtyDraft = false
                savedURL = nil
                errorMessage = ""
                phase = .result
            case .failure(let error):
                errorMessage = "文书起草失败：\(error.localizedDescription)"
                phase = .compose
            }
        }
    }

    private func saveDraftAndFinish() {
        let text = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            errorMessage = "文书内容为空，无法保存。"
            return
        }
        WorkDocumentsFolder.prepare()
        let title = selectedTemplate?.name ?? "法律文书"
        let safeTitle = title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        var url = WorkDocumentsFolder.exports.appendingPathComponent("\(safeTitle)-\(formatter.string(from: Date())).docx")
        var counter = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = WorkDocumentsFolder.exports.appendingPathComponent("\(safeTitle)-\(formatter.string(from: Date()))-\(counter).docx")
            counter += 1
        }
        let ok = MarkdownDocumentExporter.writeWord(
            title: title,
            body: text,
            lawyerName: app.settings.lawyerName,
            firmName: app.settings.firmName,
            to: url
        )
        guard ok else {
            errorMessage = "保存 Word 到工作文档失败，请检查工作文档目录是否可写。"
            return
        }
        WorkDocumentHistoryStore.shared.scanNow()
        savedURL = url
        app.showToast("文书已保存到工作文档：\(url.lastPathComponent)")
        dismiss()
    }

    // MARK: 导入模板文件 / 公开库

    private func pickTemplateFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = ContractFileImporter.allowedTypes
        panel.prompt = "导入模板"
        panel.message = "选择一份或多份文书模板文件（PDF、Word、RTF、TXT、Markdown）"
        if panel.runModal() == .OK {
            importTemplateFiles(panel.urls)
        }
    }

    @MainActor
    private func importTemplateFiles(_ urls: [URL]) {
        guard !urls.isEmpty, !importing else { return }
        importing = true
        importMessage = "正在读取模板文件 1/\(urls.count)…"
        Task { @MainActor in
            var templates: [LegalDocumentTemplate] = []
            var failed: [String] = []
            for (index, url) in urls.enumerated() {
                importMessage = "正在读取模板文件 \(index + 1)/\(urls.count)：\(url.lastPathComponent)"
                await Task.yield()
                if let text = ContractFileImporter.read(url) {
                    let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if clean.count >= 10 {
                        let title = url.deletingPathExtension().lastPathComponent
                        templates.append(
                            LegalDocumentTemplateLibrary.importedTemplate(
                                title: title,
                                body: clean,
                                source: "导入模板文件 · \(url.lastPathComponent)"
                            )
                        )
                    } else {
                        failed.append(url.lastPathComponent)
                    }
                } else {
                    failed.append(url.lastPathComponent)
                }
            }
            let added = app.addImportedDocumentTemplates(templates)
            importing = false
            importMessage = ""
            if added > 0 {
                app.showToast(failed.isEmpty ? "已导入 \(added) 个文书模板" : "已导入 \(added) 个文书模板，\(failed.count) 个文件读取失败")
            } else {
                app.showToast("未导入任何模板：\(failed.prefix(2).joined(separator: "、"))")
            }
        }
    }
}
