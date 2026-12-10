import OpenLawyerCore
import Foundation

enum EmailSenderError: Error, LocalizedError {
    case invalidAccount
    case curlFailed(String)
    case missingRecipient

    var errorDescription: String? {
        switch self {
        case .invalidAccount: return "邮箱配置不完整，请先在设置中绑定。"
        case .curlFailed(let message): return message.isEmpty ? "邮件发送失败。" : message
        case .missingRecipient: return "这位客户还没有邮箱地址。"
        }
    }
}

enum EmailSender {
    static func send(
        account: EmailAccount,
        to recipient: String,
        subject: String,
        body: String,
        attachments: [(name: String, data: Data)] = []
    ) throws {
        guard account.isValid else { throw EmailSenderError.invalidAccount }
        guard recipient.contains("@") else { throw EmailSenderError.missingRecipient }

        let boundary = "OpenLawyer-\(UUID().uuidString)"
        let message = buildMessage(
            account: account,
            to: recipient,
            subject: subject,
            body: body,
            attachments: attachments,
            boundary: boundary
        )

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenLawyerMail-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let messageURL = tempDir.appendingPathComponent("message.eml")
        try message.write(to: messageURL, atomically: true, encoding: .utf8)

        let netrcURL = tempDir.appendingPathComponent("netrc")
        let netrc = "machine \(account.smtpHost) login \(account.username) password \(account.password)\n"
        try netrc.write(to: netrcURL, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: netrcURL.path)

        let scheme = account.useSSL ? "smtps" : "smtp"
        var arguments = [
            "--url", "\(scheme)://\(account.smtpHost):\(account.smtpPort)",
            "--mail-from", account.address,
            "--mail-rcpt", recipient,
            "--upload-file", messageURL.path,
            "--netrc-file", netrcURL.path,
            "--silent", "--show-error", "--fail",
            "--max-time", "45"
        ]
        if !account.useSSL {
            arguments.append("--ssl-reqd")
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        process.arguments = arguments
        let stderr = Pipe()
        process.standardError = stderr
        process.standardOutput = Pipe()

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            let message = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw EmailSenderError.curlFailed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private static func buildMessage(
        account: EmailAccount,
        to: String,
        subject: String,
        body: String,
        attachments: [(name: String, data: Data)],
        boundary: String
    ) -> String {
        let fromName = account.displayName.isEmpty ? account.address : account.displayName
        var lines: [String] = []
        lines.append("From: \(encodedWord(fromName)) <\(account.address)>")
        lines.append("To: \(to)")
        lines.append("Subject: \(encodedWord(subject))")
        lines.append("MIME-Version: 1.0")
        lines.append("Content-Type: multipart/mixed; boundary=\"\(boundary)\"")
        lines.append("")
        lines.append("--\(boundary)")
        lines.append("Content-Type: text/plain; charset=UTF-8")
        lines.append("Content-Transfer-Encoding: base64")
        lines.append("")
        lines.append(wrappedBase64(Data(body.utf8)))
        lines.append("")

        for (index, attachment) in attachments.enumerated() {
            let ext = (attachment.name as NSString).pathExtension
            let safeName = ext.isEmpty ? "attachment-\(index + 1)" : "attachment-\(index + 1).\(ext)"
            lines.append("--\(boundary)")
            lines.append("Content-Type: application/octet-stream; name=\"\(safeName)\"")
            lines.append("Content-Disposition: attachment; filename=\"\(safeName)\"")
            lines.append("Content-Transfer-Encoding: base64")
            lines.append("")
            lines.append(wrappedBase64(attachment.data))
            lines.append("")
        }

        lines.append("--\(boundary)--")
        return lines.joined(separator: "\r\n")
    }

    private static func encodedWord(_ value: String) -> String {
        "=?UTF-8?B?\(Data(value.utf8).base64EncodedString())?="
    }

    private static func wrappedBase64(_ data: Data) -> String {
        let base = data.base64EncodedString()
        var result: [String] = []
        var index = base.startIndex
        while index < base.endIndex {
            let end = base.index(index, offsetBy: 76, limitedBy: base.endIndex) ?? base.endIndex
            result.append(String(base[index..<end]))
            index = end
        }
        return result.joined(separator: "\r\n")
    }
}
