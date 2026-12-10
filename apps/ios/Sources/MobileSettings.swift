import SwiftUI
import OpenLawyerCore

struct MobileSettings: View {
    @EnvironmentObject var state: MobileState
    @State private var showScanner = false
    @State private var showDouyin = false
    @State private var showManual = false
    @State private var bindings: [String: SocialBinding] = SocialBindingStore.all()

    var body: some View {
        NavigationStack {
            Form {
                Section("个人资料") {
                    TextField("称呼", text: $state.settings.lawyerName)
                    TextField("律所 / 团队", text: $state.settings.firmName)
                }
                .listRowBackground(MTheme.panel)

                Section("模型") {
                    TextField("接口地址", text: $state.settings.baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("模型", text: $state.settings.model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("API Key", text: $state.settings.apiKey)

                    Button("测试连接") { state.testModel() }

                    if !state.modelTestResult.isEmpty {
                        Text(state.modelTestResult)
                            .font(.mono(10))
                            .foregroundStyle(state.modelTestResult.contains("成功") ? MTheme.green : MTheme.red)
                    }

                    Text("Key 保存在钥匙串。未配置时使用本地演示回复。")
                        .font(.system(size: 10))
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
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(MTheme.text)
                                Text(state.hubURL)
                                    .font(.mono(8))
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
                                    .font(.system(size: 20))
                                    .foregroundStyle(MTheme.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("扫码连接 Mac")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(MTheme.text)
                                    Text("扫描桌面端「绑定手机」二维码")
                                        .font(.system(size: 10))
                                        .foregroundStyle(MTheme.muted)
                                }
                                Spacer()
                                if state.hubStatus == "连接中…" {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(MTheme.muted)
                                }
                            }
                            .padding(.vertical, 4)
                        }

                        if state.hubStatus == "连接中…" {
                            HStack(spacing: 7) {
                                ProgressView().controlSize(.small)
                                Text("正在连接…")
                                    .font(.system(size: 11))
                                    .foregroundStyle(MTheme.secondary)
                            }
                        } else {
                            Text("扫码后会自动连接。连不上会直接显示原因。")
                                .font(.system(size: 10))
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
                        .font(.system(size: 10))
                        .foregroundStyle(MTheme.muted)
                }
                .listRowBackground(MTheme.panel)

                Section("自动化") {
                    Toggle("新媒体发布通道", isOn: $state.settings.autoPublish)
                    Stepper(value: $state.settings.dailyIntelLimit, in: 1...20) {
                        Text("每日资讯上限：\(state.settings.dailyIntelLimit) 条")
                    }
                    Text("发送、发布、交付始终需要你确认。")
                        .font(.system(size: 10))
                        .foregroundStyle(MTheme.muted)
                }
                .listRowBackground(MTheme.panel)

                Section("发布平台") {
                    HStack(spacing: 8) {
                        MobilePlatformTile(
                            name: "抖音", symbol: "music.note",
                            tint: Color(hex: 0xFE2C55),
                            bound: bindings["douyin"] != nil,
                            enabled: true
                        ) { showDouyin = true }

                        MobilePlatformTile(name: "视频号", symbol: "play.rectangle",
                                           tint: MTheme.green, bound: false, enabled: false) {}
                        MobilePlatformTile(name: "小红书", symbol: "book.closed",
                                           tint: MTheme.red, bound: false, enabled: false) {}
                        MobilePlatformTile(name: "快手", symbol: "bolt",
                                           tint: MTheme.amber, bound: false, enabled: false) {}
                    }
                    .padding(.vertical, 4)

                    Text("每个平台独立绑定。已绑定显示品牌色，未绑定为灰色；其余平台后续开放。")
                        .font(.system(size: 10))
                        .foregroundStyle(MTheme.muted)
                }
                .listRowBackground(MTheme.panel)

                Section("数据") {
                    Text("本地优先 · 数据保存在本机")
                        .font(.system(size: 11))
                        .foregroundStyle(MTheme.secondary)
                }
                .listRowBackground(MTheme.panel)

                Section("关于") {
                    Text("OpenLawyer v0.1.0 · Apache-2.0")
                        .font(.system(size: 11))
                    Text("总控、内容、客户、文书、日程、资讯六位助理。")
                        .font(.system(size: 10))
                        .foregroundStyle(MTheme.muted)
                }
                .listRowBackground(MTheme.panel)
            }
            .scrollContentBackground(.hidden)
            .background(MTheme.bg)
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showScanner) {
                QRScannerSheet { code in
                    state.pair(with: code)
                }
            }
            .sheet(isPresented: $showDouyin) {
                MobileDouyinBindSheet(existing: bindings["douyin"]) {
                    bindings = SocialBindingStore.all()
                }
            }

            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") { state.saveSettings() }
                }
            }
        }
    }

}
