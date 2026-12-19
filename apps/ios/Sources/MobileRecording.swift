import SwiftUI
import UIKit
import AVFoundation
import Speech
import Translation
import OpenLawyerCore

// MARK: - 模式与语言

enum MobileRecordingMode: String, Identifiable {
    case screenOff
    case interpret

    var id: String { rawValue }

    var title: String {
        switch self {
        case .screenOff: return "熄屏录音"
        case .interpret: return "同声传译"
        }
    }

    var symbol: String {
        switch self {
        case .screenOff: return "waveform"
        case .interpret: return "character.bubble.fill"
        }
    }

    var subtitle: String {
        switch self {
        case .screenOff: return "关闭屏幕（黑屏）或锁屏后仍继续录音，并实时转写文字"
        case .interpret: return "边说边识别，并实时翻译成目标语言（中英互译）"
        }
    }

    var accent: Color {
        switch self {
        case .screenOff: return MTheme.accent
        case .interpret: return MTheme.purple
        }
    }
}

enum RecordingSpeechLanguage: String, CaseIterable, Hashable {
    case chinese
    case english

    var label: String {
        self == .chinese ? "中文" : "English"
    }

    var other: RecordingSpeechLanguage {
        self == .chinese ? .english : .chinese
    }

    var locale: Locale {
        Locale(identifier: self == .chinese ? "zh-CN" : "en-US")
    }

    @available(iOS 16.0, *)
    var translationLocale: Locale.Language {
        Locale.Language(identifier: self == .chinese ? "zh-Hans" : "en")
    }
}

struct RecordingSegmentItem: Identifiable {
    let id = UUID()
    let text: String
    var translation: String?
    var translating: Bool = false
    var translationFailed: Bool = false
}

extension TimeInterval {
    var recordingClock: String {
        let total = max(0, Int(self))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

// MARK: - 模式选择提示面板

struct MobileRecordModeSheet: View {
    let onSelect: (MobileRecordingMode) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("录音")
                .scaledFont(size: 17, weight: .semibold)
                .foregroundStyle(MTheme.text)
                .padding(.top, 16)
            Text("选择录音方式，录音同时会实时识别语音文字并保存。")
                .scaledFont(size: 11.5)
                .foregroundStyle(MTheme.secondary)

            HStack(alignment: .top, spacing: 10) {
                modeCard(.screenOff)
                modeCard(.interpret)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MTheme.bg)
    }

    private func modeCard(_ mode: MobileRecordingMode) -> some View {
        Button {
            onSelect(mode)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    Circle().fill(mode.accent.opacity(0.15))
                    Image(systemName: mode.symbol)
                        .scaledFont(size: 19, weight: .medium)
                        .foregroundStyle(mode.accent)
                }
                .frame(width: 42, height: 42)

                Text(mode.title)
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                Text(mode.subtitle)
                    .scaledFont(size: 10.5)
                    .foregroundStyle(MTheme.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(13)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MTheme.panel))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(MTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 录音控制器

final class MobileRecordingController: NSObject, ObservableObject {
    enum Phase: Equatable {
        case ready
        case recording
        case saving
        case finished
    }

    let mode: MobileRecordingMode
    @Published var phase: Phase = .ready
    @Published var sourceLanguage: RecordingSpeechLanguage = .chinese
    @Published var segments: [RecordingSegmentItem] = []
    @Published var partialText: String = ""
    @Published var elapsed: TimeInterval = 0
    @Published var level: Double = 0
    @Published var starting: Bool = false
    @Published var savedAudioURL: URL?
    @Published var savedTextURL: URL?
    @Published var savedDuration: TimeInterval = 0
    @Published var errorMessage: String?
    @Published var translationStatus: String = ""
    @Published var translationUnavailable: Bool = false
    @Published var translationPreparing: Bool = false
    @Published var onDeviceRecognition: Bool = false

    private let audioEngine = AVAudioEngine()
    private let tapLock = NSLock()
    private var audioFile: AVAudioFile?
    private var audioConverter: AVAudioConverter?
    private var recordingFormat: AVAudioFormat?
    private var recordingCAFURL: URL?
    private var tapInstalled = false
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var speechRecognizer: SFSpeechRecognizer?
    private var requestGeneration = 0
    private var requestStartedAt = Date()
    private var recordingStartedAt: Date?
    private var timerTask: Task<Void, Never>?
    private var lastCommittedAt = Date.distantPast

    private var translationSessionBox: AnyObject?
    private var translationRequested = false
    private var translationLoopRunning = false
    private var translationSessionReady = false
    private var translationOSUnsupported = false

    init(mode: MobileRecordingMode) {
        self.mode = mode
        super.init()
    }

    // MARK: 权限与启动

    private func requestPermissions() async -> Bool {
        let micGranted: Bool = await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
        guard micGranted else {
            await MainActor.run {
                self.errorMessage = "没有麦克风权限，请在系统设置中允许 OpenLawyer 使用麦克风。"
            }
            return false
        }
        let status = SFSpeechRecognizer.authorizationStatus()
        let speechGranted: Bool
        if status == .authorized {
            speechGranted = true
        } else if status == .notDetermined {
            speechGranted = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { newStatus in
                    continuation.resume(returning: newStatus == .authorized)
                }
            }
        } else {
            speechGranted = false
        }
        guard speechGranted else {
            await MainActor.run {
                self.errorMessage = "需要语音识别权限才能实时转写文字，请在系统设置中允许「语音识别」。"
            }
            return false
        }
        return true
    }

    func startRecording() {
        guard phase == .ready, !starting else { return }
        starting = true
        errorMessage = nil
        Task {
            let permitted = await requestPermissions()
            guard permitted else {
                await MainActor.run { self.starting = false }
                return
            }
            do {
                try await MainActor.run { try self.configureSessionAndPrepare() }
                await MainActor.run {
                    self.phase = .recording
                    self.starting = false
                    self.recordingStartedAt = Date()
                    self.elapsed = 0
                    self.level = 0
                    if self.mode == .interpret {
                        self.translationRequested = true
                        if !self.translationUnavailable && !self.translationOSUnsupported {
                            self.translationStatus = "正在准备离线翻译…"
                        }
                    }
                    self.startTimer()
                }
            } catch {
                await MainActor.run {
                    self.starting = false
                    self.errorMessage = "无法开始录音：\(error.localizedDescription)"
                    self.cleanupAudio()
                }
            }
        }
    }

    private func configureSessionAndPrepare() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.allowBluetooth, .defaultToSpeaker])
        try session.setActive(true)
        guard let recognizer = SFSpeechRecognizer(locale: sourceLanguage.locale) else {
            throw NSError(domain: "OpenLawyerRecording", code: 1, userInfo: [NSLocalizedDescriptionKey: "当前语言暂不支持语音识别"])
        }
        speechRecognizer = recognizer
        onDeviceRecognition = recognizer.supportsOnDeviceRecognition
        let inputNode = audioEngine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw NSError(domain: "OpenLawyerRecording", code: 2, userInfo: [NSLocalizedDescriptionKey: "未检测到可用的麦克风"])
        }
        guard let fileFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true) else {
            throw NSError(domain: "OpenLawyerRecording", code: 3, userInfo: [NSLocalizedDescriptionKey: "音频格式初始化失败"])
        }
        let cafURL = FileManager.default.temporaryDirectory.appendingPathComponent("openlawyer-rec-\(UUID().uuidString).caf")
        recordingCAFURL = cafURL
        // 写入 CAF 的磁盘格式是 16kHz/单声道/Int16，但 AVAudioFile.processingFormat 是
        // Float32 非交错格式。AVAudioFile.write(from:) 只接受 processingFormat，传入 Int16 缓冲会在
        // ExtAudioFileWrite 内部触发 C++ 断言闪退。因此转换目标必须使用 audioFile.processingFormat。
        let file = try AVAudioFile(forWriting: cafURL, settings: fileFormat.settings)
        let processingFormat = file.processingFormat
        guard processingFormat.sampleRate > 0, processingFormat.channelCount > 0,
              let converter = AVAudioConverter(from: inputFormat, to: processingFormat) else {
            throw NSError(domain: "OpenLawyerRecording", code: 3, userInfo: [NSLocalizedDescriptionKey: "音频格式初始化失败"])
        }
        audioFile = file
        recordingFormat = processingFormat
        audioConverter = converter
        startRecognitionRequest()
        tapInstalled = true
        inputNode.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
            self?.handleAudioBuffer(buffer, inputFormat: inputFormat)
        }
        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            removeAudioTapIfNeeded()
            throw error
        }
    }

    private func cleanupAudio() {
        requestGeneration += 1
        recognitionTask?.cancel()
        recognitionTask = nil
        tapLock.lock()
        recognitionRequest = nil
        audioFile = nil
        tapLock.unlock()
        audioConverter = nil
        recordingFormat = nil
        audioEngine.stop()
        removeAudioTapIfNeeded()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func removeAudioTapIfNeeded() {
        guard tapInstalled else { return }
        tapInstalled = false
        audioEngine.inputNode.removeTap(onBus: 0)
    }

    // MARK: 音频采集

    private func handleAudioBuffer(_ buffer: AVAudioPCMBuffer, inputFormat: AVAudioFormat) {
        let currentLevel = computeLevel(buffer)
        guard let targetFormat = recordingFormat, let converter = audioConverter else { return }
        // 注意：AVAudioConverter.convert(to:from:) 只能做简单转换，不能带采样率转换（48k→16k 会抛
        // NSException 直接闪退）。带采样率转换必须使用 withInputFrom 输入回调版本。
        let ratio = 16000.0 / max(inputFormat.sampleRate, 1)
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 512
        if let outBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) {
            var supplied = false
            var conversionError: NSError?
            let status = converter.convert(to: outBuffer, error: &conversionError) { _, inputStatus in
                if supplied {
                    inputStatus.pointee = .noDataNow
                    return nil
                }
                supplied = true
                inputStatus.pointee = .haveData
                return buffer
            }
            tapLock.lock()
            if (status == .haveData || status == .inputRanDry), outBuffer.frameLength > 0 {
                try? audioFile?.write(from: outBuffer)
            }
            // 语音识别直接喂原始 tap buffer（与硬件输入格式一致），避免识别框架对 16k Int16 缓冲的格式限制。
            recognitionRequest?.append(buffer)
            tapLock.unlock()
        } else {
            tapLock.lock()
            recognitionRequest?.append(buffer)
            tapLock.unlock()
        }
        DispatchQueue.main.async { [weak self] in
            self?.level = currentLevel
        }
    }

    private func computeLevel(_ buffer: AVAudioPCMBuffer) -> Double {
        guard let data = buffer.floatChannelData?[0] else { return 0 }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return 0 }
        var sum = 0.0
        for i in 0..<count {
            let value = Double(data[i])
            sum += value * value
        }
        let rms = sqrt(sum / Double(count))
        return min(1.0, max(0.0, rms * 14.0))
    }

    // MARK: 实时识别

    private func startRecognitionRequest() {
        guard let recognizer = speechRecognizer ?? SFSpeechRecognizer(locale: sourceLanguage.locale) else { return }
        speechRecognizer = recognizer
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        request.taskHint = .dictation
        if #available(iOS 16.0, *) {
            request.addsPunctuation = true
        }
        requestGeneration += 1
        let generation = requestGeneration
        tapLock.lock()
        recognitionRequest = request
        tapLock.unlock()
        requestStartedAt = Date()
        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            DispatchQueue.main.async {
                self?.handleRecognitionCallback(generation: generation, text: text, isFinal: isFinal, error: error)
            }
        }
    }

    private func handleRecognitionCallback(generation: Int, text: String?, isFinal: Bool, error: Error?) {
        guard generation == requestGeneration, phase == .recording else { return }
        if let text {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if isFinal {
                if !trimmed.isEmpty { commitSegment(trimmed) }
                partialText = ""
            } else {
                partialText = trimmed
            }
        }
        if isFinal || error != nil {
            if error != nil {
                let leftover = partialText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !leftover.isEmpty {
                    commitSegment(leftover)
                    partialText = ""
                }
            }
            scheduleRecognitionRestart()
        }
    }

    private func scheduleRecognitionRestart() {
        requestGeneration += 1
        recognitionTask?.cancel()
        recognitionTask = nil
        tapLock.lock()
        let oldRequest = recognitionRequest
        recognitionRequest = nil
        tapLock.unlock()
        oldRequest?.endAudio()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.phase == .recording else { return }
            self.startRecognitionRequest()
        }
    }

    private func checkpointRecognition() {
        guard phase == .recording else { return }
        let leftover = partialText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !leftover.isEmpty {
            commitSegment(leftover)
            partialText = ""
        }
        requestGeneration += 1
        recognitionTask?.cancel()
        recognitionTask = nil
        tapLock.lock()
        let oldRequest = recognitionRequest
        recognitionRequest = nil
        tapLock.unlock()
        oldRequest?.endAudio()
        startRecognitionRequest()
    }

    private func commitSegment(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if let last = segments.last, last.text == text, Date().timeIntervalSince(lastCommittedAt) < 0.8 {
            return
        }
        var segment = RecordingSegmentItem(text: text)
        if mode == .interpret {
            if translationUnavailable || translationOSUnsupported {
                segment.translating = false
                segment.translationFailed = true
            } else {
                segment.translating = true
            }
        }
        segments.append(segment)
        lastCommittedAt = Date()
        if mode == .interpret {
            drainTranslations()
        }
    }

    // MARK: 计时与停止

    private func startTimer() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                if Task.isCancelled { break }
                await MainActor.run {
                    guard let self, let started = self.recordingStartedAt else { return }
                    let now = Date()
                    self.elapsed = now.timeIntervalSince(started)
                    if self.phase == .recording && now.timeIntervalSince(self.requestStartedAt) > 45 {
                        self.checkpointRecognition()
                    }
                }
            }
        }
    }

    func stopRecording() {
        guard phase == .recording else { return }
        phase = .saving
        savedDuration = elapsed
        timerTask?.cancel()
        timerTask = nil
        requestGeneration += 1
        let leftover = partialText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !leftover.isEmpty {
            commitSegment(leftover)
        }
        partialText = ""
        recognitionTask?.cancel()
        recognitionTask = nil
        tapLock.lock()
        let oldRequest = recognitionRequest
        recognitionRequest = nil
        tapLock.unlock()
        oldRequest?.endAudio()
        audioEngine.stop()
        removeAudioTapIfNeeded()
        tapLock.lock()
        audioFile = nil
        tapLock.unlock()
        audioConverter = nil
        recordingFormat = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        let cafURL = recordingCAFURL
        Task { @MainActor [weak self] in
            await self?.finishRecording(cafURL: cafURL)
        }
    }

    @MainActor
    private func finishRecording(cafURL: URL?) async {
        let deadline = Date().addingTimeInterval(2.5)
        while Date() < deadline {
            if !translationLoopRunning && !segments.contains(where: { $0.translating }) {
                break
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        let finalSegments = segments
        guard let cafURL, FileManager.default.fileExists(atPath: cafURL.path) else {
            phase = .ready
            errorMessage = "录音文件保存失败，请重试。"
            return
        }
        do {
            let dir = try Self.recordingsDirectory()
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd-HHmmss"
            let prefix = mode == .interpret ? "同传" : "录音"
            let base = "\(prefix)-\(formatter.string(from: Date()))"
            var candidate = dir.appendingPathComponent("\(base).m4a")
            var counter = 2
            while FileManager.default.fileExists(atPath: candidate.path) {
                candidate = dir.appendingPathComponent("\(base)-\(counter).m4a")
                counter += 1
            }
            var audioURL = candidate
            let exported = await exportToM4A(cafURL: cafURL, m4aURL: candidate)
            if exported {
                try? FileManager.default.removeItem(at: cafURL)
            } else {
                var fallback = dir.appendingPathComponent("\(base).caf")
                var fallbackCounter = 2
                while FileManager.default.fileExists(atPath: fallback.path) {
                    fallback = dir.appendingPathComponent("\(base)-\(fallbackCounter).caf")
                    fallbackCounter += 1
                }
                try FileManager.default.moveItem(at: cafURL, to: fallback)
                audioURL = fallback
            }
            let transcript = Self.buildTranscript(
                mode: mode,
                source: sourceLanguage,
                segments: finalSegments,
                duration: savedDuration
            )
            var textURL = dir.appendingPathComponent("\(base).txt")
            var textCounter = 2
            while FileManager.default.fileExists(atPath: textURL.path) {
                textURL = dir.appendingPathComponent("\(base)-\(textCounter).txt")
                textCounter += 1
            }
            try transcript.write(to: textURL, atomically: true, encoding: .utf8)
            savedAudioURL = audioURL
            savedTextURL = textURL
            translationStatus = ""
            phase = .finished
        } catch {
            phase = .ready
            errorMessage = "保存失败：\(error.localizedDescription)"
        }
    }

    private func exportToM4A(cafURL: URL, m4aURL: URL) async -> Bool {
        let asset = AVURLAsset(url: cafURL)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            return false
        }
        session.outputURL = m4aURL
        session.outputFileType = .m4a
        session.shouldOptimizeForNetworkUse = false
        return await withCheckedContinuation { continuation in
            session.exportAsynchronously {
                continuation.resume(returning: session.status == .completed)
            }
        }
    }

    static func recordingsDirectory() throws -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("录音", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func buildTranscript(
        mode: MobileRecordingMode,
        source: RecordingSpeechLanguage,
        segments: [RecordingSegmentItem],
        duration: TimeInterval
    ) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        var lines: [String] = ["OpenLawyer 录音文字稿"]
        if mode == .interpret {
            lines.append("模式：同声传译（\(source.label) → \(source.other.label)）")
        } else {
            lines.append("模式：熄屏录音")
        }
        lines.append("时间：\(formatter.string(from: Date()))")
        lines.append("时长：\(duration.recordingClock)")
        lines.append("")
        if mode == .interpret {
            let body = segments.map { segment -> String in
                if let translation = segment.translation, !translation.isEmpty {
                    return "原文：\(segment.text)\n译文：\(translation)"
                }
                return "原文：\(segment.text)"
            }.joined(separator: "\n\n")
            lines.append(body)
        } else {
            lines.append(segments.map(\.text).joined(separator: "\n"))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: 同声传译

    func handleUnsupportedTranslationOS() {
        translationOSUnsupported = true
        translationUnavailable = true
        translationStatus = "当前系统版本不支持离线同声传译，将继续实时转写并保存原文"
        markPendingTranslationFailed()
    }

    func setSourceLanguage(_ language: RecordingSpeechLanguage) {
        guard phase == .ready, !starting, language != sourceLanguage else { return }
        sourceLanguage = language
        translationSessionReady = false
        translationPreparing = false
        if mode == .interpret {
            if translationOSUnsupported {
                translationUnavailable = true
                translationStatus = "当前系统版本不支持离线同声传译，将继续实时转写并保存原文"
            } else if !translationUnavailable {
                translationStatus = ""
            }
        }
        markPendingTranslationFailed()
    }

    private func markPendingTranslationFailed() {
        for index in segments.indices where segments[index].translation == nil {
            segments[index].translating = false
            segments[index].translationFailed = true
        }
    }

    @available(iOS 18.0, *)
    @MainActor
    func runTranslationSession(_ session: TranslationSession) async {
        let box: TranslationSessionBox
        if let existing = translationSessionBox as? TranslationSessionBox {
            box = existing
        } else {
            box = TranslationSessionBox()
            translationSessionBox = box
        }
        box.session = session
        translationSessionReady = false
        while !Task.isCancelled && !translationRequested && phase != .finished && phase != .saving {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        guard !Task.isCancelled, translationRequested, phase != .finished else {
            box.session = nil
            translationSessionBox = nil
            return
        }
        translationPreparing = true
        translationUnavailable = false
        translationStatus = "正在准备离线翻译…"
        do {
            try await session.prepareTranslation()
            translationPreparing = false
            translationSessionReady = true
            translationUnavailable = false
            translationStatus = ""
            drainTranslations()
        } catch {
            translationPreparing = false
            translationSessionReady = false
            translationUnavailable = true
            translationStatus = "离线翻译准备失败：\(error.localizedDescription)"
            markPendingTranslationFailed()
        }
        while !Task.isCancelled && phase != .finished {
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        box.session = nil
        translationSessionBox = nil
        translationSessionReady = false
    }

    private func drainTranslations() {
        guard mode == .interpret,
              !translationUnavailable,
              translationSessionReady,
              !translationLoopRunning else { return }
        if #available(iOS 18.0, *),
           let box = translationSessionBox as? TranslationSessionBox,
           let session = box.session {
            translationLoopRunning = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.translationLoopRunning = false }
                while let index = self.segments.firstIndex(where: { $0.translation == nil && $0.translating }) {
                    let id = self.segments[index].id
                    let text = self.segments[index].text
                    do {
                        let response = try await session.translate(text)
                        if let updatedIndex = self.segments.firstIndex(where: { $0.id == id }) {
                            self.segments[updatedIndex].translation = response.targetText
                            self.segments[updatedIndex].translating = false
                        }
                    } catch {
                        if let updatedIndex = self.segments.firstIndex(where: { $0.id == id }) {
                            self.segments[updatedIndex].translating = false
                            self.segments[updatedIndex].translationFailed = true
                        }
                    }
                }
            }
        }
    }
}

@available(iOS 18.0, *)
private final class TranslationSessionBox {
    var session: TranslationSession?
}

@available(iOS 18.0, *)
private struct TranslationTaskBridge: ViewModifier {
    let configuration: TranslationSession.Configuration
    let controller: MobileRecordingController

    func body(content: Content) -> some View {
        content.translationTask(configuration) { session in
            await controller.runTranslationSession(session)
        }
    }
}

// MARK: - 录音全屏界面

struct MobileRecordingFlow: View {
    let mode: MobileRecordingMode
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller: MobileRecordingController
    @State private var showShare = false
    @State private var shareItems: [Any] = []
    @State private var showCloseConfirm = false

    init(mode: MobileRecordingMode) {
        self.mode = mode
        _controller = StateObject(wrappedValue: MobileRecordingController(mode: mode))
    }

    var body: some View {
        Group {
            if #available(iOS 18.0, *), mode == .interpret {
                navigationContent.modifier(
                    TranslationTaskBridge(
                        configuration: TranslationSession.Configuration(
                            source: controller.sourceLanguage.translationLocale,
                            target: controller.sourceLanguage.other.translationLocale
                        ),
                        controller: controller
                    )
                )
            } else {
                navigationContent
            }
        }
        .onAppear {
            if mode == .interpret {
                if #available(iOS 18.0, *) {
                    // 由 translationTask 准备离线翻译
                } else {
                    controller.handleUnsupportedTranslationOS()
                }
            }
        }
    }

    private var navigationContent: some View {
        NavigationStack {
            Group {
                switch controller.phase {
                case .finished:
                    savedView
                case .recording, .saving:
                    recordingView
                case .ready:
                    readyView
                }
            }
            .background(MTheme.bg.ignoresSafeArea())
            .navigationTitle(mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(controller.phase == .finished ? "完成" : "关闭") {
                        handleClose()
                    }
                    .disabled(controller.phase == .saving || controller.starting)
                }
            }
            .sheet(isPresented: $showShare) {
                ActivityView(items: shareItems)
            }
            .confirmationDialog("正在录音", isPresented: $showCloseConfirm, titleVisibility: .visible) {
                Button("停止并保存") { controller.stopRecording() }
                Button("继续录音", role: .cancel) {}
            } message: {
                Text("停止后会保存音频与文字稿到本机。")
            }
            .alert("录音提示", isPresented: Binding(
                get: { controller.errorMessage != nil },
                set: { if !$0 { controller.errorMessage = nil } }
            )) {
                Button("知道了", role: .cancel) { controller.errorMessage = nil }
            } message: {
                Text(controller.errorMessage ?? "")
            }
        }
    }

    private func handleClose() {
        switch controller.phase {
        case .recording:
            showCloseConfirm = true
        case .ready, .finished:
            dismiss()
        case .saving:
            break
        }
    }

    // MARK: 准备 / 开始

    private var readyView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                modeIntroCard
                if mode == .interpret {
                    directionSection
                }
                localFeatureCard
                startButton
                Text(
                    mode == .interpret
                        ? "录音期间关闭屏幕（黑屏）、锁屏或切到后台，录音与识别会继续；点亮返回 App 或点顶部状态栏可查看。"
                        : "开始后可按电源键关闭屏幕（黑屏）或锁屏，录音与转写会继续；点亮返回 App 可查看实时文字并结束保存。"
                )
                .scaledFont(size: 10.5)
                .foregroundStyle(MTheme.muted)
                .lineSpacing(2)
                .padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
    }

    private var modeIntroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(mode.accent.opacity(0.15))
                    Image(systemName: mode.symbol)
                        .scaledFont(size: 23, weight: .medium)
                        .foregroundStyle(mode.accent)
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 3) {
                    Text(mode.title)
                        .scaledFont(size: 18, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    Text(mode.subtitle)
                        .scaledFont(size: 11)
                        .foregroundStyle(MTheme.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                featureRow("手机关闭屏幕（黑屏）、锁屏或切到后台后仍继续录音与转写")
                featureRow("一边录音，一边实时识别语音文字并自动分段")
                featureRow("结束后保存音频与文字稿到本机「文件 → OpenLawyer → 录音」")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(MTheme.panel))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(MTheme.border, lineWidth: 1))
    }

    private func featureRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(mode.accent).frame(width: 5, height: 5).padding(.top, 6)
            Text(text)
                .scaledFont(size: 12)
                .foregroundStyle(MTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var directionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("翻译方向")
                .scaledFont(size: 11)
                .foregroundStyle(MTheme.secondary)
                .padding(.leading, 4)
            HStack(spacing: 10) {
                ForEach(RecordingSpeechLanguage.allCases, id: \.self) { language in
                    let selected = controller.sourceLanguage == language
                    Button {
                        controller.setSourceLanguage(language)
                    } label: {
                        VStack(spacing: 5) {
                            Text("\(language.label) → \(language.other.label)")
                                .scaledFont(size: 13, weight: selected ? .semibold : .medium)
                                .foregroundStyle(selected ? MTheme.accent : MTheme.text)
                            Text(language == .chinese ? "说中文，翻译成英文" : "Speak English, translate to Chinese")
                                .scaledFont(size: 9.5)
                                .foregroundStyle(MTheme.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .padding(.horizontal, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(selected ? MTheme.accent.opacity(0.14) : MTheme.panel)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(selected ? MTheme.accent : MTheme.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(controller.starting)
                }
            }
            if controller.translationUnavailable {
                Text(controller.translationStatus)
                    .scaledFont(size: 11)
                    .foregroundStyle(MTheme.amber)
                    .padding(.horizontal, 4)
            } else if !controller.translationStatus.isEmpty && !controller.translationPreparing {
                Text(controller.translationStatus)
                    .scaledFont(size: 11)
                    .foregroundStyle(MTheme.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }

    private var localFeatureCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .scaledFont(size: 13)
                    .foregroundStyle(MTheme.green)
                Text(mode == .interpret ? "离线识别与系统翻译" : "离线语音识别")
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(MTheme.text)
            }
            Text(
                mode == .interpret
                    ? "语音识别优先在本机离线完成；同声传译使用系统离线翻译（iOS 18 及以上，首次会准备中英语言包），录音内容不会上传第三方。"
                    : "语音识别优先在本机离线完成，录音与文字稿只保存在本机，不会上传第三方。"
            )
            .scaledFont(size: 11)
            .foregroundStyle(MTheme.secondary)
            .lineSpacing(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MTheme.panel))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(MTheme.border, lineWidth: 1))
    }

    private var startButton: some View {
        Button {
            controller.startRecording()
        } label: {
            HStack(spacing: 8) {
                if controller.starting {
                    ProgressView().tint(MTheme.onAccent)
                } else {
                    Image(systemName: "mic.fill")
                        .scaledFont(size: 16, weight: .medium)
                }
                Text(controller.starting ? "正在启动录音…" : "开始录音")
                    .scaledFont(size: 15, weight: .semibold)
            }
            .foregroundStyle(MTheme.onAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MTheme.accent))
        }
        .buttonStyle(.plain)
        .disabled(controller.starting)
        .opacity(controller.starting ? 0.7 : 1)
    }

    // MARK: 录音进行中

    private var recordingView: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(controller.phase == .saving ? MTheme.amber : MTheme.red)
                        .frame(width: 9, height: 9)
                    Text(statusTitle)
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                }
                .padding(.top, 6)

                Text(controller.elapsed.recordingClock)
                    .scaledFont(size: 38, weight: .semibold, design: .monospaced)
                    .foregroundStyle(MTheme.text)

                levelBars

                Text(
                    controller.phase == .saving
                        ? "正在保存音频与文字稿…"
                        : "手机黑屏/锁屏中，录音与实时转写会继续"
                )
                .scaledFont(size: 10.5)
                .foregroundStyle(MTheme.muted)

                if mode == .interpret, !controller.translationStatus.isEmpty {
                    Text(controller.translationStatus)
                        .scaledFont(size: 10.5)
                        .foregroundStyle(controller.translationUnavailable ? MTheme.amber : MTheme.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }
            }
            .padding(.bottom, 12)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if controller.segments.isEmpty && controller.partialText.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "waveform")
                                    .scaledFont(size: 26)
                                    .foregroundStyle(MTheme.muted)
                                Text("开始说话，文字会实时出现在这里…")
                                    .scaledFont(size: 12)
                                    .foregroundStyle(MTheme.muted)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 48)
                        }
                        ForEach(controller.segments) { segment in
                            segmentRow(segment)
                        }
                        if !controller.partialText.isEmpty {
                            Text(controller.partialText)
                                .scaledFont(size: 14)
                                .foregroundStyle(mode == .interpret ? MTheme.purple.opacity(0.85) : MTheme.secondary)
                                .lineSpacing(4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Color.clear.frame(height: 1).id("recordingBottom")
                    }
                    .padding(14)
                }
                .onChange(of: controller.segments.count) { _, _ in
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo("recordingBottom", anchor: .bottom)
                    }
                }
                .onChange(of: controller.partialText) { _, _ in
                    proxy.scrollTo("recordingBottom", anchor: .bottom)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MTheme.panel))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(MTheme.border, lineWidth: 1))
            .padding(.horizontal, 16)

            Button {
                if controller.phase == .recording {
                    controller.stopRecording()
                }
            } label: {
                HStack(spacing: 8) {
                    if controller.phase == .saving {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "stop.fill")
                            .scaledFont(size: 14)
                    }
                    Text(controller.phase == .saving ? "正在保存…" : "结束并保存")
                        .scaledFont(size: 15, weight: .semibold)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(controller.phase == .saving ? MTheme.red.opacity(0.5) : MTheme.red)
                )
            }
            .buttonStyle(.plain)
            .disabled(controller.phase == .saving)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 10)
        }
    }

    private var statusTitle: String {
        if controller.phase == .saving { return "正在保存…" }
        if mode == .interpret {
            return "同声传译中 · \(controller.sourceLanguage.label) → \(controller.sourceLanguage.other.label)"
        }
        return "正在录音"
    }

    private var levelBars: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(0..<26, id: \.self) { index in
                let wave = 0.5 + 0.5 * sin(Double(index) * 0.72 + controller.elapsed * 5.0)
                let factor = controller.phase == .recording
                    ? 0.18 + controller.level * (0.5 + 0.5 * wave)
                    : 0.12
                Capsule()
                    .fill(mode.accent.opacity(controller.phase == .saving ? 0.45 : 0.85))
                    .frame(width: 3, height: max(4, 34 * factor))
            }
        }
        .frame(height: 36)
        .animation(.easeOut(duration: 0.12), value: controller.level)
    }

    @ViewBuilder
    private func segmentRow(_ segment: RecordingSegmentItem) -> some View {
        if mode == .interpret {
            VStack(alignment: .leading, spacing: 4) {
                Text(segment.text)
                    .scaledFont(size: 14, weight: .medium)
                    .foregroundStyle(MTheme.text)
                    .lineSpacing(3)
                if let translation = segment.translation, !translation.isEmpty {
                    Text(translation)
                        .scaledFont(size: 13)
                        .foregroundStyle(MTheme.purple)
                        .lineSpacing(3)
                } else if segment.translating {
                    Text("翻译中…")
                        .scaledFont(size: 11)
                        .foregroundStyle(MTheme.muted)
                } else {
                    Text("未获得译文")
                        .scaledFont(size: 11)
                        .foregroundStyle(MTheme.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(segment.text)
                .scaledFont(size: 14)
                .foregroundStyle(MTheme.text)
                .lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: 保存结果

    private var savedView: some View {
        ScrollView {
            VStack(spacing: 16) {
                ZStack {
                    Circle().fill(MTheme.green.opacity(0.15))
                    Image(systemName: "checkmark.circle.fill")
                        .scaledFont(size: 40)
                        .foregroundStyle(MTheme.green)
                }
                .frame(width: 76, height: 76)
                .padding(.top, 18)

                Text("录音已保存")
                    .scaledFont(size: 20, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                Text("\(mode.title) · 时长 \(controller.savedDuration.recordingClock) · 共 \(controller.segments.count) 段文字")
                    .scaledFont(size: 12)
                    .foregroundStyle(MTheme.secondary)

                VStack(spacing: 12) {
                    savedRow(
                        symbol: "waveform",
                        tint: MTheme.accent,
                        title: "录音音频",
                        fileName: controller.savedAudioURL?.lastPathComponent ?? "",
                        detail: controller.savedAudioURL?.pathExtension.uppercased() ?? ""
                    )
                    Divider().overlay(MTheme.border.opacity(0.6))
                    savedRow(
                        symbol: mode == .interpret ? "character.bubble.fill" : "doc.text",
                        tint: MTheme.green,
                        title: mode == .interpret ? "双语文字稿" : "录音文字稿",
                        fileName: controller.savedTextURL?.lastPathComponent ?? "",
                        detail: "\(controller.segments.count) 段"
                    )
                }
                .padding(14)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MTheme.panel))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(MTheme.border, lineWidth: 1))

                VStack(alignment: .leading, spacing: 4) {
                    Text("保存位置")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(MTheme.secondary)
                    Text("文件 App → 我的 iPhone → OpenLawyer → 录音（音频与文字稿各一份）")
                        .scaledFont(size: 11.5)
                        .foregroundStyle(MTheme.text)
                        .lineSpacing(2)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MTheme.panelAlt))

                HStack(spacing: 10) {
                    shareButton(title: "分享音频", symbol: "square.and.arrow.up") {
                        if let url = controller.savedAudioURL {
                            shareItems = [url]
                            showShare = true
                        }
                    }
                    shareButton(title: "分享文字稿", symbol: "doc.on.doc") {
                        if let url = controller.savedTextURL {
                            shareItems = [url]
                            showShare = true
                        }
                    }
                }

                Button {
                    dismiss()
                } label: {
                    Text("完成")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(MTheme.onAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(MTheme.accent))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 28)
        }
    }

    private func savedRow(symbol: String, tint: Color, title: String, fileName: String, detail: String) -> some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.opacity(0.14))
                Image(systemName: symbol)
                    .scaledFont(size: 16, weight: .medium)
                    .foregroundStyle(tint)
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .scaledFont(size: 12.5, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                Text(fileName)
                    .scaledFont(size: 11)
                    .foregroundStyle(MTheme.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Text(detail)
                .scaledFont(size: 10)
                .foregroundStyle(MTheme.muted)
        }
    }

    private func shareButton(title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .scaledFont(size: 13, weight: .medium)
                Text(title)
                    .scaledFont(size: 12.5, weight: .medium)
            }
            .foregroundStyle(MTheme.text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MTheme.panel))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
