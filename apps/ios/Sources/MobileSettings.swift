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

                Section("案例检索") {
                    Button {
                        state.openCaseSearchLogin()
                    } label: {
                        Label("打开中国裁判文书网登录", systemImage: "building.columns.fill")
                    }
                    Button {
                        state.openChat(threadId: "group")
                    } label: {
                        Label("去对话里查", systemImage: "bubble.left.and.bubble.right.fill")
                    }
                    Text("案例检索通过 Mac 上你本人已登录的浏览器会话进行（浏览器可在 Mac 设置 → 案例检索中选择），不保存本地案例库。")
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
                    NavigationLink {
                        MobileAboutView()
                            .environmentObject(state)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "info.circle.fill")
                                .scaledFont(size: 15)
                                .foregroundStyle(MTheme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("关于 OpenLawyer")
                                    .scaledFont(size: 12.5, weight: .medium)
                                    .foregroundStyle(MTheme.text)
                                Text("v\(OpenLawyerAbout.version) · \(OpenLawyerAbout.licenseName) · \(OpenLawyerAbout.authors)")
                                    .scaledFont(size: 9.5)
                                    .foregroundStyle(MTheme.muted)
                                    .lineLimit(1)
                            }
                        }
                    }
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
                Button("保存") { state.saveSettings() }
            }
        }
    }
}
