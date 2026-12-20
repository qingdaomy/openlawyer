import SwiftUI
import AppKit
import OpenLawyerCore

extension Notification.Name {
    static let openLawyerShowAbout = Notification.Name("com.openlawyer.showAbout")
}

/// 居中的软件介绍面板：版本、开源协议、字标、作者、地点、Git 地址与协议入口。
struct AboutOpenLawyerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var copiedGit = false

    private var gitURL: URL? { URL(string: OpenLawyerAbout.gitURLString) }
    private var licenseURL: URL? { URL(string: OpenLawyerAbout.licenseURLString) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            ScrollView {
                VStack(spacing: 0) {
                    Text("Version \(OpenLawyerAbout.version)")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(Theme.text)
                        .padding(.top, 8)

                    Text("Released under the \(OpenLawyerAbout.licenseName)")
                        .scaledFont(size: 12.5)
                        .foregroundStyle(Theme.secondary)
                        .padding(.top, 16)

                    Text(OpenLawyerAbout.appName)
                        .font(.system(size: 48, weight: .heavy, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(Theme.secondary.opacity(0.32))
                        .padding(.top, 22)
                        .padding(.bottom, 24)
                        .accessibilityLabel("\(OpenLawyerAbout.appName) 字标")

                    Text(OpenLawyerAbout.introTitle)
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text(OpenLawyerAbout.intro)
                        .scaledFont(size: 11.5)
                        .foregroundStyle(Theme.secondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .frame(maxWidth: 470)
                        .padding(.top, 7)

                    Text("Written by \(OpenLawyerAbout.authors)")
                        .scaledFont(size: 12.5, weight: .medium)
                        .foregroundStyle(Theme.text)
                        .padding(.top, 26)
                    Text(OpenLawyerAbout.location)
                        .scaledFont(size: 12.5)
                        .foregroundStyle(Theme.secondary)
                        .padding(.top, 12)

                    VStack(spacing: 0) {
                        aboutLinkRow(
                            symbol: "chevron.left.forwardslash.chevron.right",
                            title: "Git 仓库",
                            value: OpenLawyerAbout.gitURLString,
                            actionTitle: "打开",
                            action: { if let gitURL { NSWorkspace.shared.open(gitURL) } }
                        )
                        Divider().overlay(Theme.border.opacity(0.7))
                        aboutLinkRow(
                            symbol: "checkmark.seal",
                            title: "开源协议",
                            value: OpenLawyerAbout.licenseName,
                            actionTitle: "查看协议",
                            action: { if let licenseURL { NSWorkspace.shared.open(licenseURL) } }
                        )
                    }
                    .frame(maxWidth: 500)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panel))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.border, lineWidth: 1))
                    .padding(.top, 24)

                    HStack(spacing: 8) {
                        Button("复制 Git 地址") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(OpenLawyerAbout.gitURLString, forType: .string)
                            copiedGit = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copiedGit = false }
                        }
                        .buttonStyle(GhostButtonStyle())
                        Text(copiedGit ? "已复制" : "")
                            .scaledFont(size: 10.5, weight: .medium)
                            .foregroundStyle(Theme.green)
                    }
                    .padding(.top, 14)

                    Text(OpenLawyerAbout.footerNote)
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 20)
                        .padding(.bottom, 22)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 44)
            }
        }
        .frame(width: 660, height: 620)
        .background(Theme.bg)
    }

    private func aboutLinkRow(
        symbol: String,
        title: String,
        value: String,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.accent.opacity(0.12))
                Image(systemName: symbol)
                    .scaledFont(size: 12, weight: .medium)
                    .foregroundStyle(Theme.accent)
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .scaledFont(size: 11, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text(value)
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 8)
            Button(actionTitle, action: action)
                .buttonStyle(GhostButtonStyle())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }
}
