import SwiftUI
import OpenLawyerCore

struct MobileSettings: View {
    @EnvironmentObject var state: MobileState
    @State private var showScanner = false
    @State private var showDouyin = false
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

                Section("连接 Hub") {
                    TextField("Hub 地址", text: $state.hubURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    SecureField("配对令牌", text: $state.hubToken)

                    HStack {
                        Button(state.hubConnected ? "断开" : "连接") {
                            state.hubConnected ? state.disconnectHub() : state.connectHub()
                        }

                        Button("扫码连接") { showScanner = true }

                        Spacer()
                        Text(state.hubStatus)
                            .font(.mono(9))
                            .foregroundStyle(state.hubConnected ? MTheme.green : MTheme.muted)
                    }

                    if state.hubConnected {
                        Button("从 Hub 重新同步") {
                            Task { await state.refreshFromHub() }
                        }
                    }

                    Text("在 Mac 的 设置 → Hub 服务 中查看地址与令牌。手机与 Mac 需在同一 Tailscale 网络或局域网。")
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
                    handlePairing(code)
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

    private func handlePairing(_ code: String) {
        guard let components = URLComponents(string: code),
              components.scheme == "openlawyer",
              components.host == "pair" else {
            state.hubStatus = "二维码格式不正确"
            return
        }

        let items = components.queryItems ?? []
        guard let url = items.first(where: { $0.name == "url" })?.value,
              let token = items.first(where: { $0.name == "token" })?.value,
              !url.isEmpty, !token.isEmpty else {
            state.hubStatus = "二维码缺少地址或令牌"
            return
        }

        state.hubURL = url
        state.hubToken = token
        state.connectHub()
    }
}
