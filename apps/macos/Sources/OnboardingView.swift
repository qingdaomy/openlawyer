import SwiftUI
import AppKit

struct OnboardingView: View {
    @EnvironmentObject var app: AppState
    @State private var step = 1
    @State private var testing = false
    @State private var errorMessage: String?
    @State private var hubNote = ""
    @State private var advanceTask: Task<Void, Never>?

    private var canConnect: Bool {
        !app.settings.baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !app.settings.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !app.settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            RadialGradient(
                colors: [Theme.accent.opacity(0.13), Color.clear],
                center: .top,
                startRadius: 10,
                endRadius: 640
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                header
                if step == 1 {
                    apiStep
                } else {
                    bindStep
                }
            }
            .padding(32)
        }
        .frame(minWidth: 1180, minHeight: 760)
        .background(Theme.bg)
        .onDisappear {
            advanceTask?.cancel()
            advanceTask = nil
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 12) {
            HStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Theme.accent.opacity(0.16))
                    .overlay(
                        Image(systemName: "scale.3d")
                            .scaledFont(size: 18, weight: .semibold)
                            .foregroundStyle(Theme.accent)
                    )
                    .frame(width: 38, height: 38)
                Text("OpenLawyer")
                    .scaledFont(size: 20, weight: .semibold, design: .rounded)
                    .foregroundStyle(Theme.text)
            }

            Text(step == 1 ? "连接模型 API" : "绑定你的手机")
                .scaledFont(size: 25, weight: .semibold, design: .rounded)
                .foregroundStyle(Theme.text)
            Text(step == 1 ? "填写你自己的模型接口，测试连接成功后进入下一步。" : "用手机扫码连接这台 Mac，随后进入工作台。")
                .scaledFont(size: 13)
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 8) {
                stepPill(index: 1, title: "接入 API", active: step == 1, done: step > 1)
                Capsule()
                    .fill(step > 1 ? Theme.green.opacity(0.7) : Theme.border)
                    .frame(width: 34, height: 2)
                stepPill(index: 2, title: "绑定手机", active: step == 2, done: false)
            }
            .padding(.top, 2)
        }
    }

    private func stepPill(index: Int, title: String, active: Bool, done: Bool) -> some View {
        HStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(done ? Theme.green.opacity(0.16) : (active ? Theme.accent.opacity(0.16) : Theme.panel))
                    .frame(width: 20, height: 20)
                if done {
                    Image(systemName: "checkmark")
                        .scaledFont(size: 9, weight: .bold)
                        .foregroundStyle(Theme.green)
                } else {
                    Text("\(index)")
                        .scaledMono(9)
                        .foregroundStyle(active ? Theme.accent : Theme.muted)
                }
            }
            Text(title)
                .scaledFont(size: 11, weight: active || done ? .semibold : .regular)
                .foregroundStyle(active || done ? Theme.text : Theme.muted)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule(style: .continuous)
                .fill(active ? Theme.panelAlt : Theme.panel)
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(active ? Theme.accent.opacity(0.35) : Theme.border, lineWidth: 1)
        )
    }

    // MARK: - Step 1: API

    private var apiStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "cpu")
                    .scaledFont(size: 14, weight: .medium)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.accent.opacity(0.12)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("模型接入配置")
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("支持 OpenAI 兼容接口。连接成功前不会进入工作台。")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                }
            }

            LabeledInput(
                label: "接口地址（OpenAI 兼容）",
                text: $app.settings.baseURL,
                placeholder: "填写你自己的模型接口地址"
            )

            HStack(spacing: 12) {
                LabeledInput(
                    label: "模型",
                    text: $app.settings.model,
                    placeholder: "填写你的模型名称"
                )
                LabeledInput(
                    label: "API Key",
                    text: $app.settings.apiKey,
                    placeholder: "填写你的 API Key",
                    secure: true
                )
            }

            HStack(spacing: 8) {
                Text("快捷预设")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.muted)
                ForEach(ModelProviderPresets.all) { preset in
                    Button(preset.name) {
                        app.settings.baseURL = preset.baseURL
                        app.settings.model = preset.model
                    }
                    .buttonStyle(GhostButtonStyle())
                }
                Spacer()
            }

            if let errorMessage {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(errorMessage)
                }
                .scaledFont(size: 11.5)
                .foregroundStyle(Theme.red)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.red.opacity(0.10)))
            }

            Text("模型接口地址、模型名称与 API Key 均由你自行填写，应用不预置任何模型地址；API Key 仅保存在本机。")
                .scaledFont(size: 10)
                .foregroundStyle(Theme.muted)
                .lineSpacing(3)

            HStack {
                Spacer()
                Button {
                    connect()
                } label: {
                    HStack(spacing: 8) {
                        if testing {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "bolt.fill")
                                .scaledFont(size: 11)
                        }
                        Text(testing ? "正在连接…" : "连接并继续")
                    }
                    .frame(minWidth: 150)
                    .padding(.vertical, 3)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canConnect || testing)
                .keyboardShortcut(.defaultAction)
            }
        }
        .panel(padding: 22)
        .frame(maxWidth: 560)
    }

    private func connect() {
        guard canConnect, !testing else { return }
        testing = true
        errorMessage = nil
        Task { @MainActor in
            let result = await app.verifyModelForOnboarding()
            testing = false
            if result.success {
                app.refreshQRCode()
                withAnimation(.easeInOut(duration: 0.22)) {
                    step = 2
                }
            } else {
                errorMessage = result.message
            }
        }
    }

    // MARK: - Step 2: Bind phone

    private var bindStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "qrcode")
                    .scaledFont(size: 14, weight: .medium)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.accent.opacity(0.12)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("手机扫码绑定")
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("绑定后手机可与这台 Mac 同步客户、日程、对话和交付物。")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                }
            }

            HStack(alignment: .top, spacing: 22) {
                VStack(spacing: 10) {
                    if let qr = app.hubQR {
                        Image(nsImage: qr)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 232, height: 232)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(.white)
                            )
                    } else {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Theme.panelAlt)
                            .frame(width: 256, height: 256)
                            .overlay(
                                VStack(spacing: 8) {
                                    Image(systemName: "qrcode")
                                        .scaledFont(size: 28)
                                        .foregroundStyle(Theme.muted)
                                    Text(app.hubRunning ? "正在生成二维码…" : "Hub 未运行")
                                        .scaledFont(size: 11)
                                        .foregroundStyle(Theme.muted)
                                }
                            )
                    }

                    HStack(spacing: 7) {
                        Circle()
                            .fill(app.remoteClientConnected ? Theme.green : Theme.amber)
                            .frame(width: 6, height: 6)
                        Text(app.remoteClientConnected ? "已检测到手机连接" : "等待手机扫码…")
                            .scaledMono(9.5)
                            .foregroundStyle(app.remoteClientConnected ? Theme.green : Theme.muted)
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    onboardingStep("1", "手机安装 Tailscale，并登录与这台 Mac 相同的账号")
                    onboardingStep("2", "打开手机端 OpenLawyer → 设置 → 连接 Mac")
                    onboardingStep("3", "扫描二维码，手机连接成功后会自动进入工作台")

                    Divider().overlay(Theme.border)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("Hub 地址")
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.muted)
                        Text(app.hubURL.isEmpty ? "尚未生成" : app.hubURL)
                            .scaledMono(10)
                            .foregroundStyle(Theme.secondary)
                            .textSelection(.enabled)
                            .lineLimit(2)
                    }

                    HStack(spacing: 8) {
                        Button("复制地址") {
                            copyToPasteboard(app.hubURL)
                            hubNote = "地址已复制"
                        }
                        .buttonStyle(GhostButtonStyle())
                        .disabled(app.hubURL.isEmpty)

                        Button("复制令牌") {
                            copyToPasteboard(app.hubToken)
                            hubNote = "令牌已复制"
                        }
                        .buttonStyle(GhostButtonStyle())
                        .disabled(app.hubToken.isEmpty)

                        Button("使用 Tailscale 地址") {
                            if let ip = app.tailscaleIPv4() {
                                app.hubURL = "http://\(ip):8787"
                                app.updateHubURL()
                                app.refreshQRCode()
                                hubNote = "已切换为 Tailscale 地址"
                            } else {
                                hubNote = "未检测到 Tailscale，请先打开并登录 Tailscale"
                            }
                        }
                        .buttonStyle(GhostButtonStyle())
                    }

                    if !hubNote.isEmpty {
                        Text(hubNote)
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider().overlay(Theme.border)

            HStack(spacing: 10) {
                Button("返回修改 API") {
                    advanceTask?.cancel()
                    advanceTask = nil
                    withAnimation(.easeInOut(duration: 0.22)) {
                        step = 1
                    }
                }
                .buttonStyle(GhostButtonStyle())

                Spacer()

                Text("进入后可在「设置 → Hub 服务」重新查看二维码")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)

                Button {
                    finishOnboarding()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: app.remoteClientConnected ? "checkmark.circle.fill" : "arrow.right.circle.fill")
                            .scaledFont(size: 12)
                        Text(app.remoteClientConnected ? "手机已连接，进入工作台" : "已完成，进入工作台")
                    }
                    .padding(.vertical, 3)
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .panel(padding: 22)
        .frame(maxWidth: 720)
        .onAppear {
            if app.hubQR == nil {
                app.refreshQRCode()
            }
        }
        .onChange(of: app.remoteClientConnected) { _, connected in
            guard connected, step == 2 else { return }
            hubNote = "手机已连接，即将进入工作台…"
            advanceTask?.cancel()
            advanceTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 900_000_000)
                guard !Task.isCancelled else { return }
                finishOnboarding()
            }
        }
    }

    private func onboardingStep(_ index: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(index)
                .scaledMono(9)
                .foregroundStyle(Theme.accent)
                .frame(width: 17, height: 17)
                .background(Circle().fill(Theme.accent.opacity(0.14)))
            Text(text)
                .scaledFont(size: 11.5)
                .foregroundStyle(Theme.secondary)
                .lineSpacing(3)
        }
    }

    private func copyToPasteboard(_ value: String) {
        guard !value.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }

    private func finishOnboarding() {
        advanceTask?.cancel()
        advanceTask = nil
        app.completeOnboarding()
    }
}
