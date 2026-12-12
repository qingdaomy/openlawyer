import SwiftUI
import AppKit
import OpenLawyerCore

struct DeliverablesView: View {
    @EnvironmentObject var app: AppState

    @State private var title = "企业法律服务"
    @State private var subtitle = "把复杂法律问题，变成可执行方案"
    @State private var name = ""
    @State private var firm = ""
    @State private var areas = "公司商事、劳动用工、合同审查"
    @State private var phone = ""
    @State private var email = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(
                    title: "交付物",
                    subtitle: "海报 · 介绍 PPT · 对外 H5，一处生成"
                )

                profileCard

                HStack(alignment: .top, spacing: 12) {
                    actionCard(
                        symbol: "photo.on.rectangle",
                        tint: Theme.purple,
                        title: "专属海报",
                        detail: "竖版 1080×1350，适合朋友圈与公众号封面"
                    ) {
                        app.generatePoster(title: title, subtitle: subtitle)
                    }

                    actionCard(
                        symbol: "rectangle.on.rectangle",
                        tint: Theme.accent,
                        title: "介绍 PPT",
                        detail: "16:9 个人介绍，含服务内容、流程与联系方式"
                    ) {
                        app.generatePPT(
                            title: title, subtitle: subtitle, name: displayedName,
                            firm: displayedFirm, areas: areas, phone: phone, email: email
                        )
                    }

                    actionCard(
                        symbol: "safari",
                        tint: Theme.green,
                        title: "对外 H5",
                        detail: "生成展示页，通过本地服务 + Tailscale 打开"
                    ) {
                        app.generateH5(
                            title: title, subtitle: subtitle, name: displayedName,
                            firm: displayedFirm, areas: areas, phone: phone, email: email
                        )
                    }
                }

                if app.h5Running {
                    h5Card
                }
            }
            .padding(24)
        }
        .onAppear {
            if name.isEmpty { name = app.settings.lawyerName }
            if firm.isEmpty { firm = app.settings.firmName }
            if phone.isEmpty { phone = "" }
        }
    }

    private var displayedName: String { name.isEmpty ? app.settings.lawyerName : name }
    private var displayedFirm: String { firm.isEmpty ? app.settings.firmName : firm }

    private var profileCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("展示信息")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.text)
            Text("这些字段会同时用于海报、PPT 和 H5。")
                .font(.system(size: 10))
                .foregroundStyle(Theme.muted)

            HStack(spacing: 10) {
                field("主标题", $title, "企业法律服务")
                field("副标题", $subtitle, "把复杂法律问题，变成可执行方案")
            }
            HStack(spacing: 10) {
                field("律师姓名", $name, "王律师")
                field("律所 / 团队", $firm, "某某律师事务所")
            }
            HStack(spacing: 10) {
                field("执业方向", $areas, "公司商事、劳动用工、合同审查")
                field("电话", $phone, "13800000000")
            }
            field("邮箱", $email, "lawyer@example.com")
        }
        .panel(padding: 16)
    }

    private func field(_ label: String, _ text: Binding<String>, _ placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(Theme.muted)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func actionCard(
        symbol: String,
        tint: Color,
        title: String,
        detail: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.text)
            Text(detail)
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.secondary)
                .lineSpacing(3)
            Spacer(minLength: 8)
            Button("生成") { action() }
                .buttonStyle(PrimaryButtonStyle())
        }
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .leading)
        .panel(padding: 16)
    }

    private var h5Card: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("H5 对外展示")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Circle().fill(Theme.green).frame(width: 6, height: 6)
                Spacer()
                Button("停止服务") { app.stopH5() }
                    .buttonStyle(DangerButtonStyle())
            }

            HStack(spacing: 12) {
                if let qr = AppState.makeQRCode(app.h5URL) {
                    Image(nsImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 110, height: 110)
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(.white))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(app.h5URL)
                        .font(.mono(10))
                        .foregroundStyle(Theme.accent)
                        .textSelection(.enabled)
                    Text("手机连接同一 Tailscale 网络即可打开。把链接发给客户也能直接演示。")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.muted)
                    HStack(spacing: 8) {
                        Button("复制链接") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(app.h5URL, forType: .string)
                            app.showToast("链接已复制")
                        }
                        .buttonStyle(GhostButtonStyle())
                        Button("在浏览器打开") {
                            if let url = URL(string: app.h5URL) {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .buttonStyle(GhostButtonStyle())
                    }
                }
                Spacer()
            }
        }
        .panel(padding: 16)
    }
}
