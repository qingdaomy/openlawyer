import SwiftUI
import OpenLawyerCore

struct MobileSettings: View {
    @EnvironmentObject var state: MobileState
    @State private var showScanner = false
    @State private var showDouyin = false
    @State private var showManual = false
    @State private var bindings: [String: SocialBinding] = SocialBindingStore.all()

    var body: some View {
        Form {
                Section("个人资料") {
                    TextField("称呼", text: $state.settings.lawyerName)
                    TextField("律所 / 团队", text: $state.settings.firmName)
                }
                .listRowBackground(MTheme.panel)

                Section("外观") {
                    ForEach(AppAppearance.allCases) { option in
                        let selected = state.appearance == option
                        Button {
                            state.setAppearance(option)
                        } label: {
                            HStack(spacing: 11) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(selected ? MTheme.accent.opacity(0.18) : MTheme.panelAlt)
                                    Image(systemName: option.symbol)
                                        .scaledFont(size: 12, weight: .semibold)
                                        .foregroundStyle(selected ? MTheme.accent : MTheme.secondary)
                                }
                                .frame(width: 30, height: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option.title)
                                        .scaledFont(size: 13, weight: selected ? .semibold : .medium)
                                        .foregroundStyle(MTheme.text)
                                    Text(option.detail)
                                        .scaledFont(size: 10)
                                        .foregroundStyle(MTheme.muted)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .scaledFont(size: 15, weight: .semibold)
                                    .foregroundStyle(selected ? MTheme.accent : MTheme.muted.opacity(0.55))
                            }
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Text("外观仅保存在本机，更改立即生效。")
                        .scaledFont(size: 10)
                        .foregroundStyle(MTheme.muted)
                }
                .listRowBackground(MTheme.panel)

                Section("字体大小") {
                    ForEach(AppFontSize.allCases) { option in
                        let selected = state.fontSize == option
                        Button {
                            state.setFontSize(option)
                        } label: {
                            HStack(spacing: 11) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(selected ? MTheme.accent.opacity(0.18) : MTheme.panelAlt)
                                    Text("A")
                                        .font(.system(size: 10 * CGFloat(option.scale), weight: .semibold))
                                        .foregroundStyle(selected ? MTheme.accent : MTheme.secondary)
                                }
                                .frame(width: 30, height: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option.title)
                                        .scaledFont(size: 13, weight: selected ? .semibold : .medium)
                                        .foregroundStyle(MTheme.text)
                                    Text(option.detail)
                                        .scaledFont(size: 10)
                                        .foregroundStyle(MTheme.muted)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .scaledFont(size: 15, weight: .semibold)
                                    .foregroundStyle(selected ? MTheme.accent : MTheme.muted.opacity(0.55))
                            }
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Text("字体大小仅保存在本机，更改立即生效。")
                        .scaledFont(size: 10)
                        .foregroundStyle(MTheme.muted)
                }
                .listRowBackground(MTheme.panel)

                Section("模型") {
                    TextField("填写你自己的模型接口地址", text: $state.settings.baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("填写你的模型名称", text: $state.settings.model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("填写你的 API Key", text: $state.settings.apiKey)

                    Button("测试连接") { state.testModel() }

                    if !state.modelTestResult.isEmpty {
                        Text(state.modelTestResult)
                            .scaledMono(10)
                            .foregroundStyle(state.modelTestResult.contains("成功") ? MTheme.green : MTheme.red)
                    }

                    Text("接口地址与模型名称由律师填写自有配置，应用不预置任何模型地址。API Key 仅保存在本机。")
                        .scaledFont(size: 10)
                        .foregroundStyle(MTheme.muted)
                }
                .listRowBackground(MTheme.panel)

                Section("连接 Mac") {
                    if state.hubConnected {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(MTheme.green)
                                .frame(width: 6, height: 6)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("已连接 Mac")
                                    .scaledFont(size: 12, weight: .medium)
                                    .foregroundStyle(MTheme.text)
                                Text(state.hubURL)
                                    .scaledMono(8)
                                    .foregroundStyle(MTheme.muted)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                        Button("重新同步") {
                            Task { await state.refreshFromHub() }
                        }
                        Button("断开连接", role: .destructive) {
                            state.disconnectHub()
                        }
                    } else {
                        Button {
                            showScanner = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "qrcode.viewfinder")
                                    .scaledFont(size: 20)
                                    .foregroundStyle(MTheme.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("连接 Mac")
                                        .scaledFont(size: 13, weight: .semibold)
                                        .foregroundStyle(MTheme.text)
                                    Text("扫描桌面端「绑定手机」二维码")
                                        .scaledFont(size: 10)
                                        .foregroundStyle(MTheme.muted)
                                }
                                Spacer()
                                if state.hubStatus == "连接中…" {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "chevron.right")
                                        .scaledFont(size: 10, weight: .semibold)
                                        .foregroundStyle(MTheme.muted)
                                }
                            }
                            .padding(.vertical, 4)
                        }

                        if state.hubStatus == "连接中…" {
                            HStack(spacing: 7) {
                                ProgressView().controlSize(.small)
                                Text("正在连接…")
                                    .scaledFont(size: 11)
                                    .foregroundStyle(MTheme.secondary)
                            }
                        } else {
                            Text("扫码后会自动连接。连不上会直接显示原因。")
                                .scaledFont(size: 10)
                                .foregroundStyle(MTheme.muted)
                        }

                        DisclosureGroup("手动输入地址与令牌", isExpanded: $showManual) {
                            TextField("http://100.x.x.x:8787", text: $state.hubURL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                            SecureField("配对令牌", text: $state.hubToken)
                            Button("连接") { state.connectHub() }
                        }
                    }

                    Text("手机与 Mac 需在同一 Tailscale 网络或同一局域网。")
                        .scaledFont(size: 10)
                        .foregroundStyle(MTheme.muted)
                }
                .listRowBackground(MTheme.panel)

                Section("自动化") {
                    Toggle("新媒体发布通道", isOn: $state.settings.autoPublish)
                    Stepper(value: $state.settings.dailyIntelLimit, in: 1...20) {
                        Text("每日资讯上限：\(state.settings.dailyIntelLimit) 条")
                    }
                    Text("发送、发布、交付始终需要你确认。")
                        .scaledFont(size: 10)
                        .foregroundStyle(MTheme.muted)
                }
                .listRowBackground(MTheme.panel)

                Section("数据") {
                    Text("本地优先 · 数据保存在本机")
                        .scaledFont(size: 11)
                        .foregroundStyle(MTheme.secondary)
                }
                .listRowBackground(MTheme.panel)

                Section("关于") {
                    Text("OpenLawyer v0.1.0 · Apache-2.0")
                        .scaledFont(size: 11)
                    Text("总控、内容、客户、文书、日程、资讯六位助理。")
                        .scaledFont(size: 10)
                        .foregroundStyle(MTheme.muted)
                }
                .listRowBackground(MTheme.panel)
            }
            .scrollContentBackground(.hidden)
            .background(MTheme.bg)
            .navigationTitle("设置")
        .toolbar(.hidden, for: .tabBar)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showScanner) {
                QRScannerSheet { code in
                    state.pair(with: code)
                }
            }

        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("保存") { state.saveSettings(syncModel: true) }
            }
        }
    }
}
