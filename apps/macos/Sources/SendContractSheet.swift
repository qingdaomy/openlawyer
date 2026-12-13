import SwiftUI
import AppKit
import OpenLawyerCore

struct SendContractSheet: View {
    let title: String
    let contractBody: String
    let reference: String
    var initialContactID: String? = nil

    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var selectedID: String?
    @State private var subject = ""
    @State private var mailBody = ""
    @State private var sending = false
    @State private var showConfirm = false
    @State private var errorText: String?

    private var contact: Contact? {
        app.contacts.first { $0.id == selectedID } ?? app.contacts.first
    }

    private var hasEmail: Bool {
        !(contact?.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    private var account: EmailAccount? {
        EmailAccountStore.load()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("发送给客户")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text("客户有邮箱可直接发送；没有邮箱时下载 PDF 后自行发送。")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }

            HStack(alignment: .top, spacing: 12) {
                contactList
                    .frame(width: 250)

                VStack(alignment: .leading, spacing: 10) {
                    if let contact {
                        HStack(spacing: 8) {
                            Text(contact.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.text)
                            Text(contact.displayCompany)
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.muted)
                            Spacer()
                            if hasEmail {
                                Text(contact.email)
                                    .font(.mono(9))
                                    .foregroundStyle(Theme.green)
                            } else {
                                Text("无邮箱")
                                    .font(.mono(9))
                                    .foregroundStyle(Theme.amber)
                            }
                        }

                        if hasEmail {
                            TextField("邮件主题", text: $subject)
                                .textFieldStyle(.roundedBorder)
                            TextEditor(text: $mailBody)
                                .font(.system(size: 11.5))
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .frame(height: 180)
                                .background(Theme.panel)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(Theme.border, lineWidth: 1)
                                )

                            if account?.isValid != true {
                                Text("尚未绑定发件邮箱，请先到 设置 → 邮件 完成绑定。")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Theme.amber)
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 7) {
                                Text("这位客户还没有邮箱地址。")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Theme.text)
                                Text("可以下载 PDF 后通过微信、当面或其他方式发送。需要邮件发送时，请先在客户资料中补充邮箱。")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Theme.secondary)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.panel)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(Theme.border, lineWidth: 1)
                            )
                        }

                        if let errorText {
                            Text(errorText)
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.red)
                        }

                        HStack(spacing: 8) {
                            Spacer()
                            Button("下载 PDF") { downloadPDF() }
                                .buttonStyle(GhostButtonStyle())
                                .disabled(sending)

                            if hasEmail {
                                Button(sending ? "正在发送…" : "确认发送") {
                                    showConfirm = true
                                }
                                .buttonStyle(PrimaryButtonStyle())
                                .disabled(sending || account?.isValid != true)
                            } else {
                                Button("下载 PDF 并关闭") {
                                    downloadPDF()
                                    dismiss()
                                }
                                .buttonStyle(PrimaryButtonStyle())
                            }
                        }
                    } else {
                        Text("还没有客户，请先在客户页添加。")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, minHeight: 220)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20)
        .frame(width: 800, height: 500)
        .background(Theme.bg)
        .onAppear {
            if selectedID == nil {
                selectedID = initialContactID ?? app.contacts.first?.id
            }
            if subject.isEmpty { subject = "《\(title)》请查收" }
            if mailBody.isEmpty { resetMailBody() }
        }
        .alert("确认发送", isPresented: $showConfirm) {
            Button("取消", role: .cancel) {}
            Button("发送") { sendEmail() }
        } message: {
            Text("将《\(title)》作为 PDF 附件发送给 \(contact?.name ?? "")（\(contact?.email ?? "")）？")
        }
    }

    private var contactList: some View {
        ScrollView {
            VStack(spacing: 5) {
                ForEach(app.contacts) { item in
                    Button {
                        selectedID = item.id
                        errorText = nil
                        mailBody = ""
                        resetMailBody()
                    } label: {
                        HStack(spacing: 7) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.system(size: 11.5, weight: item.id == contact?.id ? .semibold : .regular))
                                    .foregroundStyle(Theme.text)
                                Text(item.email.isEmpty ? "无邮箱 · 可下载" : item.email)
                                    .font(.system(size: 9))
                                    .foregroundStyle(item.email.isEmpty ? Theme.muted : Theme.green)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(item.id == contact?.id ? Theme.accentSoft : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
        }
        .background(Theme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    private func resetMailBody() {
        let rawName = app.settings.lawyerName
        let lawyer = rawName.hasSuffix("律师") ? rawName : rawName + "律师"
        var lines: [String] = []
        lines.append("\(contact?.name ?? "")您好：")
        lines.append("")
        lines.append("附件为《\(title)》，请查收。如有疑问，随时联系我。")
        lines.append("")
        lines.append(lawyer)
        if !app.settings.firmName.isEmpty {
            lines.append(app.settings.firmName)
        }
        mailBody = lines.joined(separator: "\n")
    }

    private func pdfData() -> Data? {
        let options = ContractPDFExporter.Options(
            title: title,
            body: contractBody,
            reference: reference,
            footerNote: ""
        )
        return ContractPDFExporter.data(options)
    }

    private func downloadPDF() {
        guard let data = pdfData() else {
            errorText = "PDF 生成失败"
            return
        }
        let safeTitle = title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .prefix(24)
        let folder = ContractPDFExporter.outputDirectory
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(safeTitle)-\(Int(Date().timeIntervalSince1970)).pdf")
        do {
            try data.write(to: url)
            NSWorkspace.shared.open(url)
            if let contact {
                app.logClientActivity(
                    contactID: contact.id,
                    kind: "document",
                    title: "合同 PDF 下载 · \(title)",
                    detail: contact.email.isEmpty ? "客户无邮箱，已保存 PDF" : "已保存 PDF"
                )
            }
            app.showToast("PDF 已生成，已打开")
        } catch {
            errorText = "下载失败：\(error.localizedDescription)"
        }
    }

    private func sendEmail() {
        guard let contact, let account, account.isValid else {
            errorText = "邮箱未配置"
            return
        }
        guard let data = pdfData() else {
            errorText = "PDF 生成失败"
            return
        }

        sending = true
        errorText = nil
        let recipient = contact.email
        let mailSubject = subject
        let mailText = mailBody
        let fileName = "\(title).pdf"

        Task.detached {
            do {
                try EmailSender.send(
                    account: account,
                    to: recipient,
                    subject: mailSubject,
                    body: mailText,
                    attachments: [(name: fileName, data: data)]
                )
                await MainActor.run {
                    self.sending = false
                    let event = WorkEvent(
                        title: "合同发送 · \(contact.name)",
                        detail: "《\(title)》已通过邮件发送至 \(recipient)",
                        kind: "document",
                        assistantId: "document",
                        start: Date(),
                        end: Date()
                    )
                    try? self.app.store.addEvent(event)
                    self.app.logClientActivity(
                        contactID: contact.id,
                        kind: "email",
                        title: "合同发送 · \(title)",
                        detail: "已通过邮件发送至 \(recipient)"
                    )
                    self.app.showToast("已发送给 \(contact.name)")
                    self.dismiss()
                }
            } catch {
                await MainActor.run {
                    self.sending = false
                    self.errorText = "发送失败：\(error.localizedDescription)"
                }
            }
        }
    }
}
