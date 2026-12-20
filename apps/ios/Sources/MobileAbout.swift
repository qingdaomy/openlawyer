import SwiftUI
import UIKit
import OpenLawyerCore

struct MobileAboutView: View {
    @State private var copiedGit = false

    private var gitURL: URL? { URL(string: OpenLawyerAbout.gitURLString) }
    private var licenseURL: URL? { URL(string: OpenLawyerAbout.licenseURLString) }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Text("Version \(OpenLawyerAbout.version)")
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                    .padding(.top, 26)

                Text("Released under the \(OpenLawyerAbout.licenseName)")
                    .scaledFont(size: 12)
                    .foregroundStyle(MTheme.secondary)
                    .padding(.top, 14)

                Text(OpenLawyerAbout.appName)
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(MTheme.secondary.opacity(0.32))
                    .padding(.top, 24)
                    .padding(.bottom, 24)
                    .accessibilityLabel("\(OpenLawyerAbout.appName) 字标")

                Text(OpenLawyerAbout.introTitle)
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                Text(OpenLawyerAbout.intro)
                    .scaledFont(size: 11.5)
                    .foregroundStyle(MTheme.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, 24)
                    .padding(.top, 7)

                Text("Written by \(OpenLawyerAbout.authors)")
                    .scaledFont(size: 12.5, weight: .medium)
                    .foregroundStyle(MTheme.text)
                    .padding(.top, 26)
                Text(OpenLawyerAbout.location)
                    .scaledFont(size: 12.5)
                    .foregroundStyle(MTheme.secondary)
                    .padding(.top, 12)

                VStack(spacing: 0) {
                    aboutLinkRow(
                        symbol: "chevron.left.forwardslash.chevron.right",
                        title: "Git 仓库",
                        value: OpenLawyerAbout.gitURLString,
                        actionTitle: "打开",
                        url: gitURL
                    )
                    Divider().overlay(MTheme.border.opacity(0.7))
                    aboutLinkRow(
                        symbol: "checkmark.seal",
                        title: "开源协议",
                        value: OpenLawyerAbout.licenseName,
                        actionTitle: "查看协议",
                        url: licenseURL
                    )
                }
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(MTheme.panel))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(MTheme.border, lineWidth: 1))
                .padding(.horizontal, 18)
                .padding(.top, 24)

                Button {
                    UIPasteboard.general.string = OpenLawyerAbout.gitURLString
                    copiedGit = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copiedGit = false }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.on.doc")
                            .scaledFont(size: 11, weight: .medium)
                        Text(copiedGit ? "Git 地址已复制" : "复制 Git 地址")
                            .scaledFont(size: 11.5, weight: .medium)
                    }
                    .foregroundStyle(MTheme.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(MTheme.accent.opacity(0.11)))
                }
                .buttonStyle(.plain)
                .padding(.top, 16)

                Text(OpenLawyerAbout.footerNote)
                    .scaledFont(size: 10)
                    .foregroundStyle(MTheme.muted)
                    .padding(.top, 20)
                    .padding(.bottom, 34)
            }
            .frame(maxWidth: .infinity)
        }
        .background(MTheme.bg)
        .navigationTitle("关于 OpenLawyer")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }

    private func aboutLinkRow(
        symbol: String,
        title: String,
        value: String,
        actionTitle: String,
        url: URL?
    ) -> some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(MTheme.accent.opacity(0.12))
                Image(systemName: symbol)
                    .scaledFont(size: 12, weight: .medium)
                    .foregroundStyle(MTheme.accent)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .scaledFont(size: 11, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                Text(value)
                    .scaledFont(size: 10.5)
                    .foregroundStyle(MTheme.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if let url {
                Link(actionTitle, destination: url)
                    .scaledFont(size: 11.5, weight: .medium)
                    .foregroundStyle(MTheme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(MTheme.accent.opacity(0.11)))
            }
        }
        .padding(12)
    }
}
