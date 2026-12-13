import SwiftUI
import AppKit

/// In-app image viewer. Click the empty area (or press Esc) to go back.
struct ImagePreviewOverlay: View {
    let image: NSImage
    var title: String = ""
    var onClose: () -> Void

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1

    var body: some View {
        ZStack {
            Color.black.opacity(0.86)
                .ignoresSafeArea()
                .onTapGesture { onClose() }

            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .padding(48)
                .scaleEffect(scale)
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            scale = max(1, min(4, lastScale * value))
                        }
                        .onEnded { _ in lastScale = scale }
                )
                .onTapGesture(count: 2) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        scale = scale > 1 ? 1 : 2
                        lastScale = scale
                    }
                }

            VStack {
                HStack(spacing: 10) {
                    if !title.isEmpty {
                        Text(title)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    Spacer()
                    Text("点击空白处返回")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                    Button {
                        onClose()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(.white.opacity(0.16)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
                Spacer()
            }
        }
        .onExitCommand(perform: onClose)
        .transition(.opacity)
    }
}
