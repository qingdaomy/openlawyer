import Foundation

public struct EmailProvider: Sendable {
    public let name: String
    public let domains: [String]
    public let smtpHost: String
    public let smtpPort: Int
    public let useSSL: Bool
    public let note: String

    public init(
        name: String,
        domains: [String],
        smtpHost: String,
        smtpPort: Int,
        useSSL: Bool,
        note: String
    ) {
        self.name = name
        self.domains = domains
        self.smtpHost = smtpHost
        self.smtpPort = smtpPort
        self.useSSL = useSSL
        self.note = note
    }

    public static func detect(_ address: String) -> EmailProvider? {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let domain = trimmed.split(separator: "@").last.map(String.init) else { return nil }
        return catalog.first { provider in
            provider.domains.contains { domain == $0 || domain.hasSuffix(".\($0)") }
        }
    }

    public static let catalog: [EmailProvider] = [
        EmailProvider(
            name: "QQ 邮箱",
            domains: ["qq.com", "foxmail.com"],
            smtpHost: "smtp.qq.com",
            smtpPort: 465,
            useSSL: true,
            note: "需在 QQ 邮箱设置中开启 SMTP，并使用「授权码」，不是 QQ 密码。"
        ),
        EmailProvider(
            name: "网易 163",
            domains: ["163.com"],
            smtpHost: "smtp.163.com",
            smtpPort: 465,
            useSSL: true,
            note: "需在 163 邮箱设置中开启 SMTP，并使用「授权码」。"
        ),
        EmailProvider(
            name: "网易 126",
            domains: ["126.com"],
            smtpHost: "smtp.126.com",
            smtpPort: 465,
            useSSL: true,
            note: "需在 126 邮箱设置中开启 SMTP，并使用「授权码」。"
        ),
        EmailProvider(
            name: "网易 yeah",
            domains: ["yeah.net"],
            smtpHost: "smtp.yeah.net",
            smtpPort: 465,
            useSSL: true,
            note: "需开启 SMTP，并使用「授权码」。"
        ),
        EmailProvider(
            name: "新浪邮箱",
            domains: ["sina.com", "sina.cn"],
            smtpHost: "smtp.sina.com",
            smtpPort: 465,
            useSSL: true,
            note: "需在邮箱设置中开启 SMTP 服务。"
        ),
        EmailProvider(
            name: "搜狐邮箱",
            domains: ["sohu.com"],
            smtpHost: "smtp.sohu.com",
            smtpPort: 465,
            useSSL: true,
            note: "需在邮箱设置中开启 SMTP 服务。"
        ),
        EmailProvider(
            name: "移动 139",
            domains: ["139.com"],
            smtpHost: "smtp.139.com",
            smtpPort: 465,
            useSSL: true,
            note: "需在 139 邮箱设置中开启 SMTP 服务。"
        ),
        EmailProvider(
            name: "电信 189",
            domains: ["189.cn"],
            smtpHost: "smtp.189.cn",
            smtpPort: 465,
            useSSL: true,
            note: "需在 189 邮箱设置中开启 SMTP 服务。"
        ),
        EmailProvider(
            name: "腾讯企业邮",
            domains: ["exmail.qq.com"],
            smtpHost: "smtp.exmail.qq.com",
            smtpPort: 465,
            useSSL: true,
            note: "企业邮通常可直接使用登录密码，也可使用客户端专用密码。"
        ),
        EmailProvider(
            name: "阿里企业邮",
            domains: ["aliyun.com"],
            smtpHost: "smtp.qiye.aliyun.com",
            smtpPort: 465,
            useSSL: true,
            note: "需在阿里企业邮后台开启 SMTP。"
        ),
        EmailProvider(
            name: "Gmail",
            domains: ["gmail.com", "googlemail.com"],
            smtpHost: "smtp.gmail.com",
            smtpPort: 465,
            useSSL: true,
            note: "需要开启两步验证并使用「应用专用密码」。"
        ),
        EmailProvider(
            name: "Outlook",
            domains: ["outlook.com", "hotmail.com", "live.com", "msn.com"],
            smtpHost: "smtp-mail.outlook.com",
            smtpPort: 587,
            useSSL: false,
            note: "使用 STARTTLS（587）。部分账号需要应用密码。"
        ),
        EmailProvider(
            name: "iCloud",
            domains: ["icloud.com", "me.com", "mac.com"],
            smtpHost: "smtp.mail.me.com",
            smtpPort: 587,
            useSSL: false,
            note: "需要在 Apple ID 中生成 App 专用密码。"
        )
    ]
}
