import SwiftUI
import UIKit
import OpenLawyerCore

/// Loads a Hub-hosted image once and keeps it in memory so scrolling the chat
/// does not re-download it.
@MainActor
final class RemoteImageStore {
    static let shared = RemoteImageStore()
    private var cache: [String: UIImage] = [:]
    private var inFlight: Set<String> = []

    func cached(_ path: String) -> UIImage? { cache[path] }

    func load(path: String, client: HubClient?) async -> UIImage? {
        if let hit = cache[path] { return hit }
        guard let client, !inFlight.contains(path) else { return nil }
        inFlight.insert(path)
        defer { inFlight.remove(path) }
        guard let data = try? await client.downloadMedia(path: path),
              let image = UIImage(data: data) else { return nil }
        cache[path] = image
        return image
    }
}

struct RemoteImage: View {
    let path: String
    var maxWidth: CGFloat = 220
    var maxHeight: CGFloat = 280
    var onTap: ((UIImage) -> Void)?

    @EnvironmentObject var state: MobileState
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(MTheme.panelAlt)

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: maxWidth, height: size(for: image).height)
                    .clipped()
                    .onTapGesture { onTap?(image) }
            } else if failed {
                VStack(spacing: 6) {
                    Image(systemName: "photo")
                        .font(.system(size: 18))
                    Text("图片加载失败")
                        .font(.system(size: 10))
                }
                .foregroundStyle(MTheme.muted)
            } else {
                ProgressView()
                    .tint(MTheme.accent)
            }
        }
        .frame(width: maxWidth, height: image.map { size(for: $0).height } ?? 150)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(MTheme.border, lineWidth: 1)
        )
        .task(id: path) {
            if let hit = RemoteImageStore.shared.cached(path) {
                image = hit
                return
            }
            let loaded = await RemoteImageStore.shared.load(path: path, client: state.hubClient)
            if let loaded {
                image = loaded
            } else {
                failed = true
            }
        }
    }

    private func size(for image: UIImage) -> CGSize {
        let ratio = image.size.height / max(image.size.width, 1)
        let height = min(maxHeight, max(120, maxWidth * ratio))
        return CGSize(width: maxWidth, height: height)
    }
}

struct ImageViewerSheet: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()
                .onTapGesture { dismiss() }
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale)
                .offset(offset)
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in scale = max(1, min(4, lastScale * value)) }
                        .onEnded { _ in lastScale = scale }
                )
                .simultaneousGesture(
                    DragGesture()
                        .onChanged { value in
                            offset = CGSize(width: lastOffset.width + value.translation.width,
                                            height: lastOffset.height + value.translation.height)
                        }
                        .onEnded { _ in lastOffset = offset }
                )
                .onTapGesture(count: 2) {
                    withAnimation(.easeOut(duration: 0.2)) {
                        scale = scale > 1 ? 1 : 2
                        lastScale = scale
                        if scale == 1 { offset = .zero; lastOffset = .zero }
                    }
                }

            VStack {
                HStack {
                    Text("点击空白处返回")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(.white.opacity(0.15)))
                    }
                }
                .padding(16)
                Spacer()
            }
        }
    }
}


struct PreviewImageBox: Identifiable {
    let id = UUID()
    let image: UIImage
}
