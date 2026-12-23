import SwiftUI
import UIKit
import PhotosUI
import Vision
import VisionKit
import CoreImage
import CoreText
import OpenLawyerCore

// MARK: - 移动端「+」菜单

struct MobilePlusMenuSheet: View {
    let onScan: () -> Void
    let onQR: () -> Void
    let onRecord: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("添加")
                .scaledFont(size: 16, weight: .semibold)
                .foregroundStyle(MTheme.text)
                .padding(.top, 18)

            HStack(alignment: .top, spacing: 10) {
                actionCard(
                    title: "扫描文档",
                    subtitle: "拍照 · 修正 · 识别成 PDF",
                    symbol: "doc.viewfinder",
                    tint: MTheme.accent,
                    action: onScan
                )
                actionCard(
                    title: "扫码",
                    subtitle: "扫描桌面端二维码连接 Mac",
                    symbol: "qrcode.viewfinder",
                    tint: MTheme.teal,
                    action: onQR
                )
                actionCard(
                    title: "录音",
                    subtitle: "黑屏熄屏录音 · 同声传译",
                    symbol: "mic.fill",
                    tint: MTheme.red,
                    action: onRecord
                )
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MTheme.bg)
    }

    private func actionCard(
        title: String,
        subtitle: String,
        symbol: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    Circle().fill(tint.opacity(0.14))
                    Image(systemName: symbol)
                        .scaledFont(size: 19, weight: .medium)
                        .foregroundStyle(tint)
                }
                .frame(width: 42, height: 42)

                Text(title)
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                Text(subtitle)
                    .scaledFont(size: 10)
                    .foregroundStyle(MTheme.secondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(MTheme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(MTheme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 扫描流程数据与图像处理

enum ScanImageFilter: String, CaseIterable, Identifiable {
    case original = "原图"
    case enhance = "增强"
    case gray = "灰度"
    case bw = "黑白"

    var id: String { rawValue }
}

struct ScanTextBox: Identifiable {
    let id = UUID()
    let text: String
    /// 归一化坐标（左上角为原点）
    let rect: CGRect
}

struct ScanPageItem: Identifiable {
    let id = UUID()
    let corrected: UIImage
    var filter: ScanImageFilter = .enhance
    var text: String = ""
    var boxes: [ScanTextBox] = []
    var filteredImage: UIImage?

    var preview: UIImage { filteredImage ?? corrected }
}

enum ScanImageProcessor {
    static func resized(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let maxSide = max(size.width, size.height)
        guard maxSide > maxDimension, maxSide > 0 else { return image }
        let ratio = maxDimension / maxSide
        let target = CGSize(width: size.width * ratio, height: size.height * ratio)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    static func rotate90(_ image: UIImage) -> UIImage {
        let size = image.size
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = image.scale
        format.opaque = true
        let target = CGSize(width: size.height, height: size.width)
        return UIGraphicsImageRenderer(size: target, format: format).image { ctx in
            let cg = ctx.cgContext
            cg.translateBy(x: target.width / 2, y: target.height / 2)
            cg.rotate(by: .pi / 2)
            image.draw(in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
        }
    }

    static func applyFilter(_ image: UIImage, filter: ScanImageFilter) -> UIImage {
        guard filter != .original, let ci = CIImage(image: image) else { return image }
        var output = ci
        switch filter {
        case .original:
            return image
        case .enhance:
            output = output.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 0.12])
            output = output.applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 0.22,
                kCIInputContrastKey: 1.22,
                kCIInputBrightnessKey: 0.05
            ])
            output = output.applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: 0.42])
        case .gray:
            output = output.applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 0.0,
                kCIInputContrastKey: 1.2,
                kCIInputBrightnessKey: 0.04
            ])
        case .bw:
            output = output.applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 0.0,
                kCIInputContrastKey: 2.1,
                kCIInputBrightnessKey: 0.14
            ])
            output = output.applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
            ])
        }
        let context = CIContext(options: [.useSoftwareRenderer: false])
        guard let cg = context.createCGImage(output, from: output.extent) else { return image }
        return UIImage(cgImage: cg, scale: 1, orientation: .up)
    }

    /// corners: 归一化坐标，顺序为左上、右上、右下、左下（原点在左上角）
    static func perspectiveCorrect(_ image: UIImage, corners: [CGPoint]) -> UIImage {
        guard corners.count == 4, let ci = CIImage(image: image) else { return image }
        let extent = ci.extent
        let width = extent.width
        let height = extent.height
        func vector(_ point: CGPoint) -> CIVector {
            CIVector(x: extent.minX + point.x * width, y: extent.minY + (1 - point.y) * height)
        }
        guard let filter = CIFilter(name: "CIPerspectiveCorrection") else { return image }
        filter.setValue(ci, forKey: kCIInputImageKey)
        filter.setValue(vector(corners[0]), forKey: "inputTopLeft")
        filter.setValue(vector(corners[1]), forKey: "inputTopRight")
        filter.setValue(vector(corners[2]), forKey: "inputBottomRight")
        filter.setValue(vector(corners[3]), forKey: "inputBottomLeft")
        guard let output = filter.outputImage else { return image }
        let rect = output.extent.integral
        guard rect.width > 1, rect.height > 1 else { return image }
        let context = CIContext(options: [.useSoftwareRenderer: false])
        guard let cg = context.createCGImage(output, from: rect) else { return image }
        return UIImage(cgImage: cg, scale: 1, orientation: .up)
    }

    /// 使用 Vision 自动检测文档四角，返回归一化坐标（左上角为原点）
    static func detectCorners(_ image: UIImage) -> [CGPoint]? {
        guard let cg = image.cgImage else { return nil }
        let request = VNDetectDocumentSegmentationRequest()
        let handler = VNImageRequestHandler(cgImage: cg, orientation: .up, options: [:])
        try? handler.perform([request])
        guard let observation = request.results?.first else { return nil }
        return [
            CGPoint(x: observation.topLeft.x, y: 1 - observation.topLeft.y),
            CGPoint(x: observation.topRight.x, y: 1 - observation.topRight.y),
            CGPoint(x: observation.bottomRight.x, y: 1 - observation.bottomRight.y),
            CGPoint(x: observation.bottomLeft.x, y: 1 - observation.bottomLeft.y)
        ]
    }

    static func recognizeText(_ image: UIImage) -> (String, [ScanTextBox]) {
        guard let cg = image.cgImage else { return ("", []) }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: cg, orientation: .up, options: [:])
        try? handler.perform([request])
        let observations = request.results ?? []
        var boxes: [ScanTextBox] = []
        for observation in observations {
            guard let candidate = observation.topCandidates(1).first else { continue }
            let rect = observation.boundingBox
            let normalized = CGRect(
                x: rect.minX,
                y: 1 - rect.maxY,
                width: rect.width,
                height: rect.height
            )
            boxes.append(ScanTextBox(text: candidate.string, rect: normalized))
        }
        boxes.sort { a, b in
            if abs(a.rect.minY - b.rect.minY) > 0.012 {
                return a.rect.minY < b.rect.minY
            }
            return a.rect.minX < b.rect.minX
        }
        let text = boxes.map(\.text).joined(separator: "\n")
        return (text, boxes)
    }

    static func makePDF(pages: [ScanPageItem]) -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: "扫描件",
            kCGPDFContextCreator as String: "OpenLawyer"
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)
        return renderer.pdfData { context in
            for page in pages {
                context.beginPage()
                let margin: CGFloat = 18
                let area = pageRect.insetBy(dx: margin, dy: margin)
                let image = page.preview
                let ratio = min(area.width / max(image.size.width, 1), area.height / max(image.size.height, 1))
                let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
                let rect = CGRect(
                    x: area.midX - size.width / 2,
                    y: area.midY - size.height / 2,
                    width: size.width,
                    height: size.height
                )
                UIColor.white.setFill()
                UIRectFill(pageRect)
                image.draw(in: rect)

                // 不可见的 OCR 文字层，让 Mac 端 PDF 可直接搜索/复制
                if !page.boxes.isEmpty {
                    let cg = context.cgContext
                    cg.saveGState()
                    cg.setTextDrawingMode(.invisible)
                    for box in page.boxes {
                        let boxRect = CGRect(
                            x: rect.minX + box.rect.minX * rect.width,
                            y: rect.minY + box.rect.minY * rect.height,
                            width: max(box.rect.width * rect.width, 4),
                            height: max(box.rect.height * rect.height, 4)
                        )
                        let fontSize = max(5, boxRect.height * 0.82)
                        let attributes: [NSAttributedString.Key: Any] = [
                            .font: UIFont.systemFont(ofSize: fontSize)
                        ]
                        let attributed = NSAttributedString(string: box.text, attributes: attributes)
                        let line = CTLineCreateWithAttributedString(attributed)
                        cg.textMatrix = .identity
                        cg.textPosition = CGPoint(x: boxRect.minX, y: boxRect.maxY - fontSize * 0.22)
                        CTLineDraw(line, cg)
                    }
                    cg.restoreGState()
                }
            }
        }
    }
}

enum ScanDocumentStorage {
    static var directory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("扫描件", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func sanitize(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = trimmed
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "*", with: "-")
            .replacingOccurrences(of: "?", with: "-")
            .replacingOccurrences(of: "\"", with: "-")
            .replacingOccurrences(of: "<", with: "-")
            .replacingOccurrences(of: ">", with: "-")
            .replacingOccurrences(of: "|", with: "-")
        var base = cleaned.isEmpty ? "扫描件" : cleaned
        if base.lowercased().hasSuffix(".pdf") {
            base = String(base.dropLast(4))
        }
        return base.isEmpty ? "扫描件" : base
    }

    static func save(pdf: Data, text: String, baseName: String) throws -> URL {
        let dir = directory
        let base = sanitize(baseName)
        var candidate = dir.appendingPathComponent("\(base).pdf")
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(base)-\(counter).pdf")
            counter += 1
        }
        try pdf.write(to: candidate, options: .atomic)
        if !text.isEmpty {
            let txt = candidate.deletingPathExtension().appendingPathExtension("txt")
            try? text.write(to: txt, atomically: true, encoding: .utf8)
        }
        return candidate
    }
}

// MARK: - 系统文档相机（VisionKit）

struct DocumentCameraView: UIViewControllerRepresentable {
    let onFinish: ([UIImage]) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        private let parent: DocumentCameraView

        init(_ parent: DocumentCameraView) {
            self.parent = parent
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            var images: [UIImage] = []
            for index in 0..<scan.pageCount {
                images.append(scan.imageOfPage(at: index))
            }
            parent.onFinish(images)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            parent.onCancel()
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            parent.onCancel()
        }
    }
}

/// 手动单张拍摄相机（UIImagePickerController 相机模式），拍完一张进入四角确认。
struct ManualCameraView: UIViewControllerRepresentable {
    let onFinish: (UIImage) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: ManualCameraView
        init(_ parent: ManualCameraView) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onFinish(image)
            } else {
                parent.onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onCancel()
        }
    }
}

// MARK: - 手动四角修正（相册导入 / 回退模式）

private struct CropRequest: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct ScanCropView: View {
    let image: UIImage
    let onCancel: () -> Void
    let onDone: (UIImage) -> Void

    @State private var working: UIImage
    @State private var corners: [CGPoint] = [
        CGPoint(x: 0.06, y: 0.06),
        CGPoint(x: 0.94, y: 0.06),
        CGPoint(x: 0.94, y: 0.94),
        CGPoint(x: 0.06, y: 0.94)
    ]
    @State private var draggingIndex = -1
    @State private var detecting = true
    @State private var processing = false

    init(image: UIImage, onCancel: @escaping () -> Void, onDone: @escaping (UIImage) -> Void) {
        self.image = image
        self.onCancel = onCancel
        self.onDone = onDone
        _working = State(initialValue: image)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                GeometryReader { proxy in
                    let fit = aspectFitRect(imageSize: working.size, in: proxy.size)
                    ZStack {
                        Color.black
                        ZStack {
                            Image(uiImage: working)
                                .resizable()
                                .scaledToFit()
                                .frame(width: fit.width, height: fit.height)
                                .overlay(
                                    GeometryReader { imageProxy in
                                        let size = imageProxy.size
                                        ZStack {
                                            Path { path in
                                                path.addRect(CGRect(origin: .zero, size: size))
                                                let pts = corners.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
                                                path.move(to: pts[0])
                                                path.addLine(to: pts[1])
                                                path.addLine(to: pts[2])
                                                path.addLine(to: pts[3])
                                                path.closeSubpath()
                                            }
                                            .fill(Color.black.opacity(0.52), style: FillStyle(eoFill: true))

                                            Path { path in
                                                let pts = corners.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
                                                path.move(to: pts[0])
                                                path.addLine(to: pts[1])
                                                path.addLine(to: pts[2])
                                                path.addLine(to: pts[3])
                                                path.closeSubpath()
                                            }
                                            .stroke(MTheme.accent, lineWidth: 2)

                                            ForEach(Array(corners.enumerated()), id: \.offset) { index, point in
                                                Circle()
                                                    .fill(Color.white)
                                                    .overlay(Circle().stroke(MTheme.accent, lineWidth: 2))
                                                    .frame(width: 20, height: 20)
                                                    .position(x: point.x * size.width, y: point.y * size.height)
                                                    .shadow(radius: 2)
                                            }
                                        }
                                        .contentShape(Rectangle())
                                        .gesture(
                                            DragGesture(minimumDistance: 0)
                                                .onChanged { value in
                                                    if draggingIndex < 0 {
                                                        let start = value.startLocation
                                                        var best = -1
                                                        var bestDistance = CGFloat.greatestFiniteMagnitude
                                                        for (index, corner) in corners.enumerated() {
                                                            let p = CGPoint(x: corner.x * size.width, y: corner.y * size.height)
                                                            let d = hypot(p.x - start.x, p.y - start.y)
                                                            if d < bestDistance {
                                                                bestDistance = d
                                                                best = index
                                                            }
                                                        }
                                                        draggingIndex = bestDistance < 64 ? best : -1
                                                    }
                                                    guard draggingIndex >= 0 else { return }
                                                    let nx = (value.location.x / max(size.width, 1)).clamped(to: 0...1)
                                                    let ny = (value.location.y / max(size.height, 1)).clamped(to: 0...1)
                                                    corners[draggingIndex] = CGPoint(x: nx, y: ny)
                                                }
                                                .onEnded { _ in draggingIndex = -1 }
                                        )
                                    }
                                )
                                .frame(width: fit.width, height: fit.height)
                                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                        }
                        if detecting {
                            ProgressView("正在识别文档边缘…")
                                .tint(.white)
                                .foregroundStyle(.white)
                                .padding(14)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.6)))
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                VStack(spacing: 10) {
                    Text(detecting ? "正在自动识别边框" : "拖动四个圆点，贴合文档四角；完成后自动透视矫正")
                        .scaledFont(size: 11)
                        .foregroundStyle(MTheme.secondary)
                    HStack(spacing: 10) {
                        cropButton("全选") {
                            corners = [
                                CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0),
                                CGPoint(x: 1, y: 1), CGPoint(x: 0, y: 1)
                            ]
                        }
                        cropButton("自动识别") { runDetection() }
                        cropButton("旋转") {
                            working = ScanImageProcessor.rotate90(working)
                            runDetection()
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .background(MTheme.bg)
            .navigationTitle("修正边框")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { onCancel() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(processing ? "处理中…" : "完成") {
                        applyCrop()
                    }
                    .disabled(detecting || processing)
                }
            }
            .onAppear { runDetection() }
            .overlay {
                if processing {
                    ZStack {
                        Color.black.opacity(0.35).ignoresSafeArea()
                        ProgressView("正在矫正…")
                            .padding(16)
                            .background(RoundedRectangle(cornerRadius: 12).fill(MTheme.panel))
                    }
                }
            }
        }
    }

    private func cropButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .scaledFont(size: 12, weight: .medium)
            .foregroundStyle(MTheme.text)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule().fill(MTheme.panel))
            .overlay(Capsule().stroke(MTheme.border, lineWidth: 1))
            .buttonStyle(.plain)
    }

    private func runDetection() {
        detecting = true
        let current = working
        Task.detached(priority: .userInitiated) {
            let detected = ScanImageProcessor.detectCorners(current)
            await MainActor.run {
                if let detected {
                    corners = detected
                }
                detecting = false
            }
        }
    }

    private func applyCrop() {
        processing = true
        let current = working
        let currentCorners = corners
        Task.detached(priority: .userInitiated) {
            let corrected = ScanImageProcessor.perspectiveCorrect(current, corners: currentCorners)
            await MainActor.run {
                processing = false
                onDone(corrected)
            }
        }
    }

    private func aspectFitRect(imageSize: CGSize, in container: CGSize) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0, container.width > 0, container.height > 0 else {
            return CGSize(width: 1, height: 1)
        }
        let ratio = min(container.width / imageSize.width, container.height / imageSize.height)
        return CGSize(width: imageSize.width * ratio, height: imageSize.height * ratio)
    }
}

private extension CGFloat {
    func clamped(to range: ClosedRange<CGFloat>) -> CGFloat {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

// MARK: - 扫描主流程

private struct ScanResultAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

struct MobileScanFlow: View {
    @EnvironmentObject var state: MobileState
    @Environment(\.dismiss) private var dismiss

    private enum Stage {
        case landing
        case camera
        case review
    }

    @State private var stage: Stage = .landing
    @State private var pages: [ScanPageItem] = []
    @State private var selectedIndex = 0
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var cropQueue: [UIImage] = []
    @State private var cropRequest: CropRequest?
    @State private var processingCount = 0
    @State private var progressText = ""
    @State private var fileName: String = MobileScanFlow.defaultName()
    @State private var busy = false
    @State private var busyText = ""
    @State private var resultAlert: ScanResultAlert?
    @State private var savedURL: URL?
    @State private var showShare = false
    @State private var activeTemplate: MobileScanTemplate?
    @State private var templateSlotImages: [UIImage] = []
    @State private var templateSlotIndex = 0
    @State private var cameraSessionID = UUID()
    @State private var captureMode: CaptureMode = .auto
    @State private var showManualCamera = false

    private enum CaptureMode: String, CaseIterable, Identifiable {
        case auto = "自动连续拍摄"
        case manual = "手动拍摄"
        var id: String { rawValue }
    }

    private static func defaultName() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyyMMdd-HHmm"
        return "扫描件-\(formatter.string(from: Date()))"
    }

    var body: some View {
        NavigationStack {
            Group {
                switch stage {
                case .landing:
                    landingView
                case .camera:
                    DocumentCameraView(onFinish: { images in
                        handleCameraFinish(images)
                    }, onCancel: {
                        activeTemplate = nil
                        templateSlotImages = []
                        templateSlotIndex = 0
                        if pages.isEmpty { stage = .landing } else { stage = .review }
                    })
                    .id(cameraSessionID)
                    .ignoresSafeArea()
                    .overlay(alignment: .top) {
                        if let tpl = activeTemplate {
                            let slot = tpl.slots.indices.contains(templateSlotIndex) ? tpl.slots[templateSlotIndex] : nil
                            HStack(spacing: 6) {
                                Image(systemName: "doc.viewfinder")
                                    .scaledFont(size: 11, weight: .semibold)
                                Text("证件模板：\(tpl.title) · 请拍摄 \(slot?.label ?? "证件")（第 \(templateSlotIndex + 1)/\(tpl.slots.count) 张）")
                                    .scaledFont(size: 11.5, weight: .semibold)
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Color.black.opacity(0.62)))
                            .padding(.top, 8)
                            .allowsHitTesting(false)
                        }
                    }
                case .review:
                    reviewView
                }
            }
            .background(MTheme.bg.ignoresSafeArea())
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(stage == .camera ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(stage == .camera ? "取消" : "关闭") {
                        if busy { return }
                        onDismissRequest()
                    }
                    .disabled(busy)
                }
                if stage == .review {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("分享") {
                            if let savedURL { showShare = true }
                        }
                        .disabled(savedURL == nil || busy)
                    }
                }
            }
            .overlay {
                if busy {
                    ZStack {
                        Color.black.opacity(0.35).ignoresSafeArea()
                        VStack(spacing: 10) {
                            ProgressView()
                            Text(busyText)
                                .scaledFont(size: 12, weight: .medium)
                                .foregroundStyle(MTheme.text)
                        }
                        .padding(20)
                        .background(RoundedRectangle(cornerRadius: 14).fill(MTheme.panel))
                    }
                }
            }
        }
        .onAppear {
            if pages.isEmpty && VNDocumentCameraViewController.isSupported {
                stage = .camera
            }
        }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            loadPhotoItems(items)
            photoItems = []
        }
        .fullScreenCover(item: $cropRequest) { request in
            ScanCropView(image: request.image, onCancel: {
                cropRequest = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { advanceCropQueue() }
            }, onDone: { corrected in
                cropRequest = nil
                addPages([corrected])
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { advanceCropQueue() }
            })
        }
        .sheet(isPresented: $showShare) {
            if let savedURL {
                ActivityView(items: [savedURL])
            }
        }
        .fullScreenCover(isPresented: $showManualCamera) {
            ManualCameraView(onFinish: { image in
                showManualCamera = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    cropRequest = CropRequest(image: image)
                }
            }, onCancel: {
                showManualCamera = false
            })
            .ignoresSafeArea()
        }
        .alert(item: $resultAlert) { alert in
            if let savedURL {
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    primaryButton: .default(Text("分享 / 导出")) { showShare = true },
                    secondaryButton: .default(Text("完成")) { dismiss() }
                )
            }
            return Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text("完成")) { dismiss() }
            )
        }
    }

    private var navigationTitle: String {
        switch stage {
        case .landing: return "扫描文档"
        case .camera:
            if let tpl = activeTemplate {
                let slot = tpl.slots.indices.contains(templateSlotIndex) ? tpl.slots[templateSlotIndex].label : "证件"
                return "\(tpl.title) · \(slot)"
            }
            return "拍摄文档"
        case .review: return "扫描件预览"
        }
    }

    /// VisionKit 扫描完成回调：证件模板模式下逐面/逐页收集，集齐后自动拼成 A4。
    private func handleCameraFinish(_ images: [UIImage]) {
        guard let tpl = activeTemplate else {
            addPages(images)
            return
        }
        guard let first = images.first else { return }
        templateSlotImages.append(first)
        if templateSlotImages.count >= tpl.slots.count {
            let composed = MobileScanTemplateComposer.compose(template: tpl, images: templateSlotImages)
            activeTemplate = nil
            templateSlotImages = []
            templateSlotIndex = 0
            addPages([composed])
        } else {
            templateSlotIndex = templateSlotImages.count
            cameraSessionID = UUID()
        }
    }

    private func startTemplate(_ template: MobileScanTemplate) {
        activeTemplate = template
        templateSlotImages = []
        templateSlotIndex = 0
        cameraSessionID = UUID()
        stage = .camera
    }

    private func onDismissRequest() {
        switch stage {
        case .camera:
            stage = pages.isEmpty ? .landing : .review
        case .landing, .review:
            dismiss()
        }
    }

    // MARK: 入口页

    private var landingView: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(MTheme.accentSoft)
                        Image(systemName: "doc.viewfinder")
                            .scaledFont(size: 38, weight: .medium)
                            .foregroundStyle(MTheme.accent)
                    }
                    .frame(width: 86, height: 86)

                    Text("文档扫描")
                        .scaledFont(size: 21, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    Text("自动识别边缘 · 透视矫正 · OCR 转 PDF\n保存到本机，并可直接传到 Mac 工作文档")
                        .scaledFont(size: 12)
                        .foregroundStyle(MTheme.secondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                }
                .padding(.top, 24)

                VStack(spacing: 12) {
                    if VNDocumentCameraViewController.isSupported {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("拍摄方式")
                                .scaledFont(size: 11, weight: .medium)
                                .foregroundStyle(MTheme.secondary)
                            HStack(spacing: 8) {
                                ForEach(CaptureMode.allCases) { mode in
                                    let selected = captureMode == mode
                                    Button {
                                        captureMode = mode
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: mode == .auto ? "camera.viewfinder" : "camera.fill")
                                                .scaledFont(size: 11.5, weight: .semibold)
                                            Text(mode.rawValue)
                                                .scaledFont(size: 12, weight: selected ? .semibold : .medium)
                                        }
                                        .foregroundStyle(selected ? MTheme.accent : MTheme.secondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(selected ? MTheme.accent.opacity(0.14) : MTheme.panel))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(selected ? MTheme.accent.opacity(0.55) : MTheme.border, lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            Text(captureMode == .auto
                                 ? "自动识别纸张边缘并连续拍摄，适合多页文档"
                                 : "逐张手动按快门拍摄，拍完每张可手动调整四角再确认")
                                .scaledFont(size: 9.5)
                                .foregroundStyle(MTheme.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        primaryAction(captureMode == .auto ? "拍摄文档（自动连续）" : "拍摄文档（手动拍摄）",
                                      symbol: "camera.viewfinder") {
                            if captureMode == .auto {
                                stage = .camera
                            } else {
                                showManualCamera = true
                            }
                        }
                    }
                    PhotosPicker(selection: $photoItems, maxSelectionCount: 20, matching: .images) {
                        HStack(spacing: 10) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .scaledFont(size: 16, weight: .medium)
                            Text("从相册导入")
                                .scaledFont(size: 14, weight: .semibold)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .scaledFont(size: 11, weight: .semibold)
                                .foregroundStyle(MTheme.muted)
                        }
                        .foregroundStyle(MTheme.text)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 14).fill(MTheme.panel))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(MTheme.border, lineWidth: 1))
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 7) {
                        Image(systemName: "rectangle.stack.fill")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(MTheme.teal)
                        Text("证件模板扫描")
                            .scaledFont(size: 13, weight: .semibold)
                            .foregroundStyle(MTheme.text)
                        Text("按引导拍各面/各页，自动拼成 A4")
                            .scaledFont(size: 10)
                            .foregroundStyle(MTheme.muted)
                        Spacer()
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(MobileScanTemplate.all) { template in
                            Button {
                                startTemplate(template)
                            } label: {
                                VStack(spacing: 7) {
                                    MobileScanTemplatePreview(template: template)
                                        .padding(6)
                                    VStack(spacing: 2) {
                                        Text(template.title)
                                            .scaledFont(size: 12, weight: .semibold)
                                            .foregroundStyle(MTheme.text)
                                        Text(template.subtitle)
                                            .scaledFont(size: 9)
                                            .foregroundStyle(MTheme.muted)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MTheme.panel))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MTheme.border, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !pages.isEmpty {
                    Button {
                        stage = .review
                    } label: {
                        Text("继续编辑已扫描的 \(pages.count) 页")
                            .scaledFont(size: 13, weight: .medium)
                            .foregroundStyle(MTheme.accent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 30)
        }
        .background(MTheme.bg)
    }

    private func primaryAction(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .scaledFont(size: 18, weight: .medium)
                Text(title)
                    .scaledFont(size: 15, weight: .semibold)
                Spacer()
                Image(systemName: "chevron.right")
                    .scaledFont(size: 11, weight: .semibold)
            }
            .foregroundStyle(MTheme.onAccent)
            .padding(15)
            .background(RoundedRectangle(cornerRadius: 14).fill(MTheme.accent))
        }
        .buttonStyle(.plain)
    }

    // MARK: 预览与导出

    private var currentPage: ScanPageItem? {
        guard pages.indices.contains(selectedIndex) else { return nil }
        return pages[selectedIndex]
    }

    private var reviewView: some View {
        ScrollView {
            VStack(spacing: 14) {
                previewCard
                filterBar
                thumbnailStrip
                ocrCard
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 14)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomBar
        }
        .background(MTheme.bg)
    }

    private var previewCard: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white)
                .overlay {
                    if let page = currentPage {
                        Image(uiImage: page.preview)
                            .resizable()
                            .scaledToFit()
                            .padding(6)
                    } else {
                        ProgressView()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .frame(maxWidth: .infinity)
                .frame(height: 320)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(MTheme.border, lineWidth: 1)
                )

            if !pages.isEmpty {
                Text("\(selectedIndex + 1) / \(pages.count)")
                    .scaledFont(size: 10, weight: .semibold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
                    .padding(10)
            }
            if !progressText.isEmpty {
                Text(progressText)
                    .scaledFont(size: 10, weight: .medium)
                    .foregroundStyle(MTheme.text)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(MTheme.panelAlt))
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            ForEach(ScanImageFilter.allCases) { item in
                let selected = currentPage?.filter == item
                Button {
                    applyFilterToCurrent(item)
                } label: {
                    Text(item.rawValue)
                        .scaledFont(size: 12, weight: selected ? .semibold : .regular)
                        .foregroundStyle(selected ? MTheme.onAccent : MTheme.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(selected ? MTheme.accent : MTheme.panel)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(selected ? Color.clear : MTheme.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var thumbnailStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                    ZStack(alignment: .topTrailing) {
                        Button {
                            selectedIndex = index
                            savedURL = nil
                        } label: {
                            Image(uiImage: page.preview)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 68, height: 88)
                                .clipped()
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(index == selectedIndex ? MTheme.accent : MTheme.border, lineWidth: index == selectedIndex ? 2 : 1)
                                )
                        }
                        .buttonStyle(.plain)

                        Button {
                            removePage(at: index)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Color.white, MTheme.red)
                                .scaledFont(size: 15)
                        }
                        .buttonStyle(.plain)
                        .offset(x: 5, y: -5)
                    }
                }

                Button {
                    stage = .camera
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "plus")
                            .scaledFont(size: 16, weight: .medium)
                        Text("加一页")
                            .scaledFont(size: 9)
                    }
                    .foregroundStyle(MTheme.accent)
                    .frame(width: 68, height: 88)
                    .background(RoundedRectangle(cornerRadius: 8).fill(MTheme.accentSoft))
                }
                .buttonStyle(.plain)

                PhotosPicker(selection: $photoItems, maxSelectionCount: 20, matching: .images) {
                    VStack(spacing: 5) {
                        Image(systemName: "photo")
                            .scaledFont(size: 16, weight: .medium)
                        Text("相册")
                            .scaledFont(size: 9)
                    }
                    .foregroundStyle(MTheme.secondary)
                    .frame(width: 68, height: 88)
                    .background(RoundedRectangle(cornerRadius: 8).fill(MTheme.panel))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(MTheme.border, lineWidth: 1))
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 4)
        }
    }

    private var ocrCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("识别文字")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                Spacer()
                if let page = currentPage, !page.text.isEmpty {
                    Button("复制") {
                        UIPasteboard.general.string = page.text
                        state.show(ToastText: "已复制识别文字")
                    }
                    .scaledFont(size: 11, weight: .medium)
                    .foregroundStyle(MTheme.accent)
                }
            }
            if let page = currentPage {
                if page.text.isEmpty {
                    Text(progressText.isEmpty ? "本页没有识别到文字，可切换更清晰的滤镜重试" : "正在识别文字…")
                        .scaledFont(size: 11)
                        .foregroundStyle(MTheme.secondary)
                } else {
                    Text(page.text)
                        .scaledFont(size: 11.5)
                        .foregroundStyle(MTheme.secondary)
                        .lineSpacing(3)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(MTheme.panel))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(MTheme.border, lineWidth: 1))
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            Divider().overlay(MTheme.border)
            HStack(spacing: 8) {
                Text("文件名")
                    .scaledFont(size: 11)
                    .foregroundStyle(MTheme.secondary)
                TextField("扫描件", text: $fileName)
                    .scaledFont(size: 12)
                    .foregroundStyle(MTheme.text)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(MTheme.panel))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(MTheme.border, lineWidth: 1))
                Text(".pdf")
                    .scaledFont(size: 11)
                    .foregroundStyle(MTheme.muted)
            }
            .padding(.horizontal, 14)

            Button {
                saveDocument()
            } label: {
                HStack(spacing: 8) {
                    if busy {
                        ProgressView().tint(MTheme.onAccent)
                    } else {
                        Image(systemName: "square.and.arrow.up.on.square")
                            .scaledFont(size: 14, weight: .medium)
                    }
                    Text(saveButtonTitle)
                        .scaledFont(size: 14, weight: .semibold)
                }
                .foregroundStyle(MTheme.onAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 12).fill(MTheme.accent))
            }
            .buttonStyle(.plain)
            .disabled(busy || pages.isEmpty || processingCount > 0)
            .opacity(busy || pages.isEmpty || processingCount > 0 ? 0.65 : 1)
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity)
        .background(MTheme.bg.ignoresSafeArea(edges: .bottom))
    }

    private var saveButtonTitle: String {
        let pageCount = pages.count
        let hasHub = state.hubClient != nil && !state.hubURL.isEmpty && !state.hubToken.isEmpty
        return hasHub ? "保存 PDF 并发送到 Mac（\(pageCount) 页）" : "保存 PDF 到本机（\(pageCount) 页）"
    }

    // MARK: 操作

    private func addPages(_ images: [UIImage], autoAdvance: Bool = true) {
        guard !images.isEmpty else { return }
        let items = images.map { image in
            ScanPageItem(corrected: ScanImageProcessor.resized(image, maxDimension: 2200), filter: .enhance)
        }
        let startIndex = pages.count
        pages.append(contentsOf: items)
        selectedIndex = startIndex
        processingCount += items.count
        if autoAdvance {
            stage = .review
        } else if self.stage == .landing || self.stage == .review {
            self.stage = .review
        }
        processPages(items.map(\.id))
    }

    private func processPages(_ ids: [UUID]) {
        let snapshots = ids.compactMap { id in pages.first(where: { $0.id == id }) }
        Task {
            for snapshot in snapshots {
                let id = snapshot.id
                let source = snapshot.corrected
                let filter = snapshot.filter
                let filtered = await Task.detached(priority: .userInitiated) {
                    ScanImageProcessor.applyFilter(source, filter: filter)
                }.value
                let ocr = await Task.detached(priority: .userInitiated) {
                    ScanImageProcessor.recognizeText(filtered)
                }.value
                await MainActor.run {
                    if let index = pages.firstIndex(where: { $0.id == id }) {
                        pages[index].filteredImage = filtered
                        pages[index].text = ocr.0
                        pages[index].boxes = ocr.1
                    }
                    processingCount = max(0, processingCount - 1)
                    progressText = processingCount > 0 ? "正在识别文字（剩余 \(processingCount) 页）…" : ""
                }
            }
            await MainActor.run {
                processingCount = 0
                progressText = ""
            }
        }
    }

    private func applyFilterToCurrent(_ filter: ScanImageFilter) {
        guard pages.indices.contains(selectedIndex) else { return }
        let index = selectedIndex
        let id = pages[index].id
        let source = pages[index].corrected
        pages[index].filter = filter
        let needsOCR = pages[index].text.isEmpty
        Task {
            let filtered = await Task.detached(priority: .userInitiated) {
                ScanImageProcessor.applyFilter(source, filter: filter)
            }.value
            var recognized: (String, [ScanTextBox])?
            if needsOCR {
                recognized = await Task.detached(priority: .userInitiated) {
                    ScanImageProcessor.recognizeText(filtered)
                }.value
            }
            await MainActor.run {
                guard let i = pages.firstIndex(where: { $0.id == id }) else { return }
                pages[i].filteredImage = filtered
                if let recognized {
                    pages[i].text = recognized.0
                    pages[i].boxes = recognized.1
                }
            }
        }
    }

    private func removePage(at index: Int) {
        guard pages.indices.contains(index) else { return }
        pages.remove(at: index)
        if pages.isEmpty {
            selectedIndex = 0
            savedURL = nil
            stage = .landing
            return
        }
        selectedIndex = min(selectedIndex, pages.count - 1)
        savedURL = nil
    }

    private func loadPhotoItems(_ items: [PhotosPickerItem]) {
        Task {
            var images: [UIImage] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    images.append(image)
                }
            }
            await MainActor.run {
                guard !images.isEmpty else {
                    state.show(ToastText: "没有读取到图片")
                    return
                }
                cropQueue.append(contentsOf: images)
                advanceCropQueue()
            }
        }
    }

    private func advanceCropQueue() {
        guard cropRequest == nil, !cropQueue.isEmpty else { return }
        let next = cropQueue.removeFirst()
        cropRequest = CropRequest(image: next)
    }

    private func saveDocument() {
        guard !pages.isEmpty, !busy else { return }
        busy = true
        busyText = "正在生成 PDF…"
        let snapshot = pages
        let baseName = fileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Self.defaultName() : fileName
        let ocrText = snapshot.map(\.text).filter { !$0.isEmpty }.joined(separator: "\n\n")

        Task {
            let pdfData = await Task.detached(priority: .userInitiated) {
                ScanImageProcessor.makePDF(pages: snapshot)
            }.value
            guard !pdfData.isEmpty else {
                await MainActor.run {
                    busy = false
                    resultAlert = ScanResultAlert(title: "生成失败", message: "PDF 生成失败，请重试")
                }
                return
            }
            var localURL: URL?
            do {
                localURL = try ScanDocumentStorage.save(pdf: pdfData, text: ocrText, baseName: baseName)
            } catch {
                await MainActor.run {
                    busy = false
                    resultAlert = ScanResultAlert(title: "保存失败", message: "无法保存到本机：\(error.localizedDescription)")
                }
                return
            }
            await MainActor.run {
                savedURL = localURL
                busyText = "正在上传到 Mac 工作文档…"
            }

            var uploadMessage = ""
            let hasHub = state.hubClient != nil && !state.hubURL.isEmpty && !state.hubToken.isEmpty
            if hasHub, let client = state.hubClient {
                do {
                    let response = try await client.uploadScan(
                        fileName: localURL?.lastPathComponent ?? "\(baseName).pdf",
                        pdfData: pdfData
                    )
                    if response.ok {
                        uploadMessage = "并已传到 Mac 工作文档：\(response.fileName)"
                    } else {
                        uploadMessage = "；传到 Mac 失败：\(response.message)"
                    }
                } catch {
                    uploadMessage = "；传到 Mac 失败：\(error.localizedDescription)"
                }
            } else {
                uploadMessage = "；尚未连接 Mac，未上传到工作文档"
            }

            let savedName = localURL?.lastPathComponent ?? "\(baseName).pdf"
            let message = "已保存到本机「文件 → OpenLawyer → 扫描件/\(savedName)」\(uploadMessage)"
            await MainActor.run {
                busy = false
                busyText = ""
                resultAlert = ScanResultAlert(title: "PDF 已生成", message: message)
            }
        }
    }
}
