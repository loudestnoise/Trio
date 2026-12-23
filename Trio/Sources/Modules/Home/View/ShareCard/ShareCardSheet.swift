import SwiftUI
import UIKit

/// Sheet opened from "Share" in the snooze sheet: previews the share image and offers the share sheet.
///
/// Two styles: the full card (bobble, graph, IOB/COB/eventual, times), or the bobble alone on a
/// transparent background for laying over a photo in a social post. The New Year's Eve card adds a
/// third: the card with moving fireworks, shared as a short looping video.
struct ShareCardSheet: View {
    enum Style: Hashable {
        case animated
        case card
        case bobble
    }

    let snapshot: ShareCardSnapshot
    var theme: ShareTheme = .standard

    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var style: Style = .card
    @State private var videoURL: URL?
    @State private var videoFailed = false
    @State private var cardImage: UIImage?
    @State private var bobbleImage: UIImage?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Picker("Style", selection: $style) {
                    if theme.hasFireworks {
                        Text("Animated").tag(Style.animated)
                    }
                    Text("Card").tag(Style.card)
                    Text("Bobble").tag(Style.bobble)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                GeometryReader { geo in
                    preview(in: geo.size)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(.top, 8)
            .navigationTitle(Text(theme.name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    shareButton
                }
            }
        }
        .onAppear {
            renderImages()
            if theme.hasFireworks, !reduceMotion { style = .animated }
        }
        .task { await renderVideo() }
        .presentationDragIndicator(.visible)
    }

    // MARK: - Preview

    @ViewBuilder private func preview(in available: CGSize) -> some View {
        switch style {
        case .animated,
             .card:
            let size = ShareCardView.size
            let fit = min(1, (available.width - 32) / size.width, (available.height - 24) / size.height)
            ShareCardView(snapshot: snapshot, theme: theme, isAnimated: style == .animated)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .scaleEffect(fit)
                .frame(width: size.width * fit, height: size.height * fit)
        case .bobble:
            let side = ShareBobbleView.overlaySide
            let fit = min(1, (available.width - 32) / side, (available.height - 24) / side)
            // Shown over the sheet's own background; the shared PNG is transparent outside the ring.
            ShareBobbleView(snapshot: snapshot, side: side, theme: theme)
                .scaleEffect(fit)
                .frame(width: side * fit, height: side * fit)
        }
    }

    // MARK: - Sharing

    /// What the share sheet gets: the video's file, or a `UIImage` so "Save Image" is offered.
    private var currentItem: Any? {
        switch style {
        case .animated: return videoURL
        case .card: return cardImage.flatMap(Self.pngImage)
        case .bobble: return bobbleImage.flatMap(Self.pngImage)
        }
    }

    /// Rebuilt from PNG data so the bobble's transparent background survives saving and copying.
    private static func pngImage(_ image: UIImage) -> UIImage? {
        image.pngData().flatMap(UIImage.init(data:))
    }

    private var isReady: Bool {
        switch style {
        case .animated: return videoURL != nil
        case .card: return cardImage != nil
        case .bobble: return bobbleImage != nil
        }
    }

    @ViewBuilder private var shareButton: some View {
        if isReady {
            Button(action: presentShareSheet) {
                Image(systemName: "square.and.arrow.up")
            }
            .accessibilityLabel(Text("Share"))
        } else if style == .animated, !videoFailed {
            ProgressView()
        } else {
            Image(systemName: "square.and.arrow.up")
                .foregroundStyle(.secondary)
        }
    }

    /// Presents the system share sheet directly (rather than `ShareLink`) for two reasons: it offers
    /// "Save Image" because the item is a real `UIImage`, and its completion handler tells us when an
    /// action finished, so this sheet can close itself. Cancelling leaves it open.
    private func presentShareSheet() {
        guard let item = currentItem, let presenter = Self.topViewController() else { return }

        let controller = UIActivityViewController(activityItems: [item], applicationActivities: nil)
        let dismiss = self.dismiss
        controller.completionWithItemsHandler = { _, completed, _, _ in
            guard completed else { return }
            Task { @MainActor in dismiss() }
        }
        controller.popoverPresentationController?.sourceView = presenter.view
        presenter.present(controller, animated: true)
    }

    /// Top-most view controller of the key window, i.e. the controller hosting this sheet.
    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }

    /// Renders both styles once at the screen's scale: the card at 1080 × 1350 px and the bobble at
    /// 1080 × 1080 px on a 3x device. The bobble keeps a transparent background.
    private func renderImages() {
        if cardImage == nil {
            let renderer = ImageRenderer(content: ShareCardView(snapshot: snapshot, theme: theme))
            renderer.scale = displayScale
            renderer.isOpaque = true
            cardImage = renderer.uiImage
        }
        if bobbleImage == nil {
            let renderer = ImageRenderer(
                content: ShareBobbleView(snapshot: snapshot, side: ShareBobbleView.overlaySide, theme: theme)
            )
            renderer.scale = displayScale
            renderer.isOpaque = false
            bobbleImage = renderer.uiImage
        }
    }

    /// Renders the animated card to a temporary file, replacing the one from last time.
    private func renderVideo() async {
        guard theme.hasFireworks, videoURL == nil,
              let background = layerImage(.background), let foreground = layerImage(.foreground)
        else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Trio New Year.mp4")
        do {
            try await ShareCardVideo.write(background: background, foreground: foreground, to: url)
            videoURL = url
        } catch is CancellationError {
            // The sheet was closed while rendering
        } catch {
            videoFailed = true
            warning(.ui, "Rendering the share video failed", error: error)
        }
    }

    /// Always 1080 × 1350 px, whatever the screen's scale.
    private func layerImage(_ layer: ShareCardView.Layer) -> CGImage? {
        let renderer = ImageRenderer(content: ShareCardView(snapshot: snapshot, theme: theme, layer: layer))
        renderer.scale = 3
        renderer.isOpaque = layer == .background
        return renderer.cgImage
    }
}
