import AppKit
@preconcurrency import LocalAuthentication
import SwiftUI

/// 窗口级安全闸门：启动、休眠唤醒、锁屏、隐藏或关闭窗口后必须重新验证身份。
/// 首选 Touch ID；仅当本机没有可用指纹（未录入、锁定或硬件不支持）时才允许 Mac 密码兜底。
@MainActor
final class AppLockController: ObservableObject {
    @Published private(set) var isLocked = true
    @Published private(set) var isAuthenticating = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var canUseBiometrics = false
    @Published private(set) var canUsePassword = false
    @Published private(set) var biometryType: LABiometryType = .none

    private var activeContext: LAContext?
    private var activeAttemptID: UUID?
    private var promptWorkItem: DispatchWorkItem?
    private var autoPromptPending = true
    private var observers: [NSObjectProtocol] = []

    init() {
        refreshAvailability()
        installObservers()
        // 给 SwiftUI 窗口一点时间真正显示并成为活跃窗口，再自动拉起 Touch ID。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
            self?.autoPromptIfNeeded()
        }
    }

    // MARK: - Derived UI state

    var biometryLabel: String {
        switch biometryType {
        case .touchID: return "触控 ID"
        case .faceID: return "面容 ID"
        case .opticID: return "Optic ID"
        default: return "生物识别"
        }
    }

    var primaryButtonTitle: String {
        if isAuthenticating { return "正在等待验证…" }
        if canUseBiometrics { return "使用 \(biometryLabel) 解锁" }
        if canUsePassword { return "使用 Mac 密码解锁" }
        return "无法验证身份"
    }

    var primaryButtonSymbol: String {
        if canUseBiometrics { return biometryType == .faceID ? "faceid" : "touchid" }
        return "key.horizontal"
    }

    /// 有可用指纹时只要求指纹；指纹不可用或被锁定时才显示密码兜底。
    var showsPasswordFallback: Bool {
        canUsePassword && !canUseBiometrics
    }

    var canAttemptUnlock: Bool {
        !isAuthenticating && (canUseBiometrics || canUsePassword)
    }

    var guidanceText: String {
        if isAuthenticating {
            return canUseBiometrics ? "请在系统弹窗中按下指纹。" : "请在系统弹窗中验证 Mac 登录密码。"
        }
        if canUseBiometrics {
            return "验证 Mac 指纹后进入工作台。"
        }
        if canUsePassword {
            return "当前无法使用指纹，请使用 Mac 登录密码验证。"
        }
        return "此 Mac 未配置可用的指纹或登录密码，暂时无法解锁。"
    }

    // MARK: - User actions

    /// 点击主按钮或自动唤醒验证。有指纹走指纹，否则走密码兜底。
    func authenticate() {
        guard !isAuthenticating else { return }
        refreshAvailability()
        if canUseBiometrics {
            beginAuthentication(policy: .deviceOwnerAuthenticationWithBiometrics)
        } else if canUsePassword {
            beginAuthentication(policy: .deviceOwnerAuthentication)
        } else {
            autoPromptPending = false
            errorMessage = "此 Mac 未配置 Touch ID 或登录密码，无法完成身份验证。"
        }
    }

    func authenticateWithPassword() {
        guard !isAuthenticating else { return }
        refreshAvailability()
        guard canUsePassword else {
            errorMessage = "此 Mac 未配置登录密码，无法使用密码验证。"
            return
        }
        beginAuthentication(policy: .deviceOwnerAuthentication)
    }

    /// 菜单“立即锁定”：锁定后不自动弹指纹，由律师本人点击按钮验证。
    func lockManually() {
        autoPromptPending = false
        lockNow()
    }

    /// 页面出现时或系统唤醒/激活时调用；仅在需要自动验证且窗口已就绪时弹窗。
    func autoPromptIfNeeded() {
        guard isLocked, autoPromptPending, !isAuthenticating,
              NSApp.isActive, hasPresentedWindow else { return }
        promptWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            guard self.isLocked, self.autoPromptPending, !self.isAuthenticating,
                  NSApp.isActive, self.hasPresentedWindow else { return }
            self.autoPromptPending = false
            self.authenticate()
        }
        promptWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    // MARK: - Authentication

    private func beginAuthentication(policy: LAPolicy) {
        autoPromptPending = false
        promptWorkItem?.cancel()
        promptWorkItem = nil
        errorMessage = nil

        let context = LAContext()
        context.localizedCancelTitle = "取消"
        // 不复用上一次的指纹结果，休眠回来必须重新按指纹。
        context.touchIDAuthenticationAllowableReuseDuration = 0

        activeContext?.invalidate()
        activeContext = context
        let attemptID = UUID()
        activeAttemptID = attemptID
        isAuthenticating = true

        let usingBiometrics = policy == .deviceOwnerAuthenticationWithBiometrics
        let reason = usingBiometrics
            ? "验证指纹以进入 OpenLawyer"
            : "验证 Mac 登录密码以进入 OpenLawyer"

        context.evaluatePolicy(policy, localizedReason: reason) { [weak self] success, error in
            Task { @MainActor [weak self] in
                guard let self, self.activeAttemptID == attemptID else { return }
                self.finishAuthentication(success: success, error: error)
            }
        }
    }

    private func finishAuthentication(success: Bool, error: Error?) {
        activeContext?.invalidate()
        activeContext = nil
        activeAttemptID = nil
        isAuthenticating = false

        if success {
            refreshAvailability()
            errorMessage = nil
            autoPromptPending = false
            isLocked = false
            return
        }

        refreshAvailability()
        errorMessage = Self.message(for: error)
        isLocked = true
    }

    private func refreshAvailability() {
        let bioContext = LAContext()
        var bioError: NSError?
        let bioAvailable = bioContext.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &bioError)
        biometryType = bioContext.biometryType
        canUseBiometrics = bioAvailable
        canUsePassword = LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    private static func message(for error: Error?) -> String {
        guard let nsError = error as NSError?,
              nsError.domain == LAError.errorDomain,
              let code = LAError.Code(rawValue: nsError.code) else {
            return error?.localizedDescription ?? "验证失败，请重试。"
        }
        switch code {
        case .userCancel, .appCancel, .systemCancel:
            return "验证已取消，点击下方按钮重新验证。"
        case .authenticationFailed:
            return "指纹未通过，请重试。"
        case .biometryLockout:
            return "Touch ID 尝试次数过多，已暂时锁定，请使用 Mac 密码继续。"
        case .biometryNotAvailable:
            return "当前无法使用 Touch ID，请使用 Mac 密码继续。"
        case .biometryNotEnrolled:
            return "此 Mac 尚未录入指纹，请先在系统设置中录入后重试。"
        case .passcodeNotSet:
            return "此 Mac 未设置登录密码，无法完成身份验证。"
        case .notInteractive:
            return "验证窗口未激活，请点击下方按钮重试。"
        default:
            return nsError.localizedDescription
        }
    }

    // MARK: - Locking

    private func lockNow() {
        promptWorkItem?.cancel()
        promptWorkItem = nil
        activeContext?.invalidate()
        activeContext = nil
        activeAttemptID = nil
        isAuthenticating = false
        errorMessage = nil
        isLocked = true
    }

    /// 系统级安全事件：立即盖住内容，下次回到前台自动请求验证。
    private func lockForSystemEvent() {
        autoPromptPending = true
        lockNow()
    }

    private var hasPresentedWindow: Bool {
        NSApp.windows.contains { window in
            window.isVisible
                && window.styleMask.contains(.titled)
                && !window.isSheet
                && !(window is NSPanel)
        }
    }

    // MARK: - System observers

    private func installObservers() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        let workspaceEvents: [NSNotification.Name] = [
            NSWorkspace.willSleepNotification,
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification
        ]
        for name in workspaceEvents {
            observers.append(workspaceCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.lockForSystemEvent() }
            })
        }

        let wakeEvents: [NSNotification.Name] = [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]
        for name in wakeEvents {
            observers.append(workspaceCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.autoPromptIfNeeded() }
            })
        }

        let distributedCenter = DistributedNotificationCenter.default()
        observers.append(distributedCenter.addObserver(
            forName: NSNotification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.lockForSystemEvent() }
        })

        let appCenter = NotificationCenter.default
        observers.append(appCenter.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.autoPromptIfNeeded() }
        })
        observers.append(appCenter.addObserver(
            forName: NSApplication.didUnhideNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.autoPromptIfNeeded() }
        })
        observers.append(appCenter.addObserver(
            forName: NSApplication.didHideNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.lockForSystemEvent() }
        })
        observers.append(appCenter.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.autoPromptIfNeeded() }
        })
        observers.append(appCenter.addObserver(
            forName: NSWindow.willCloseNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let window = note.object as? NSWindow,
                  window.styleMask.contains(.titled),
                  !window.isSheet,
                  !(window is NSPanel) else { return }
            Task { @MainActor in self?.lockForSystemEvent() }
        })
    }
}

// MARK: - Views

struct AppLockGate: View {
    @ObservedObject var lock: AppLockController
    @EnvironmentObject var app: AppState

    var body: some View {
        Group {
            if lock.isLocked {
                LockScreenView(lock: lock)
            } else if !app.onboardingComplete {
                OnboardingView()
            } else {
                RootView()
            }
        }
        .frame(minWidth: 1180, minHeight: 760)
        .background(Theme.bg)
    }
}

struct LockScreenView: View {
    @ObservedObject var lock: AppLockController

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            RadialGradient(
                colors: [Theme.accent.opacity(0.12), Color.clear],
                center: .top,
                startRadius: 10,
                endRadius: 560
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                ZStack {
                    Circle()
                        .fill(Theme.panel)
                        .frame(width: 104, height: 104)
                    Circle()
                        .strokeBorder(Theme.accent.opacity(0.38), lineWidth: 1)
                        .frame(width: 104, height: 104)
                    Image(systemName: "touchid")
                        .font(.system(size: 42, weight: .regular))
                        .foregroundStyle(Theme.accent)
                }

                VStack(spacing: 9) {
                    Text("OpenLawyer 已锁定")
                        .font(.system(size: 25, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.text)
                    Text(lock.guidanceText)
                        .font(.system(size: 13.5))
                        .foregroundStyle(Theme.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                }

                VStack(spacing: 10) {
                    Button {
                        lock.authenticate()
                    } label: {
                        HStack(spacing: 9) {
                            if lock.isAuthenticating {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: lock.primaryButtonSymbol)
                                    .font(.system(size: 14, weight: .semibold))
                            }
                            Text(lock.primaryButtonTitle)
                        }
                        .frame(minWidth: 220)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!lock.canAttemptUnlock)
                    .keyboardShortcut(.defaultAction)

                    if lock.showsPasswordFallback {
                        Button("使用 Mac 密码验证") {
                            lock.authenticateWithPassword()
                        }
                        .buttonStyle(GhostButtonStyle())
                        .disabled(lock.isAuthenticating)
                    }
                }

                if let error = lock.errorMessage {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(error)
                    }
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.amber)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
                }

                Divider()
                    .frame(width: 280)
                    .overlay(Theme.border)

                HStack(spacing: 8) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10.5))
                    Text("启动、休眠唤醒、锁屏或重新打开窗口时，需要重新验证身份。")
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
            }
            .padding(42)
        }
        .task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            lock.autoPromptIfNeeded()
        }
    }
}
