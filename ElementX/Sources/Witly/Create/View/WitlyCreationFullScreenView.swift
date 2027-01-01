//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import AVKit
import Compound
import SwiftUI

/// An image to zoom into, or a video that plays, on the full screen.
struct WitlyCreationFullScreenView: View {
    let creation: WitlyCreation
    let store: WitlyCreationStore
    /// Shown until the video plays.
    let image: UIImage?
    
    @State private var player: AVPlayer?
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()
            if let player {
                // Keeps clear of the bars, as its controls are at the edges.
                VideoPlayer(player: player)
            } else if let image {
                if creation.kind.medium == .image {
                    WitlyZoomableImage(image: image)
                        .ignoresSafeArea()
                        .accessibilityElement()
                        .accessibilityLabel("\(UntranslatedL10n.screenWitlyCreateKindImage), \(creation.prompt ?? "")")
                        .accessibilityAddTraits(.isImage)
                } else {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .accessibilityHidden(true)
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { header }
        // `preferredColorScheme` would stay on the sheet behind it.
        .presentationColorScheme(.dark)
        .task { await play() }
        .onDisappear { player?.pause() }
    }
    
    // MARK: - Private
    
    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                CompoundIcon(\.close, size: .small, relativeTo: .compound.bodyLG)
                    // Larger ones don't fit in the circle.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.18), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.actionClose)
            Spacer()
            WitlyCreationBadge(text: UntranslatedL10n.screenWitlyCreateMadeWithAi)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
    
    private func play() async {
        guard creation.kind == .video, player == nil, let file = try? await store.file(for: creation), !Task.isCancelled else { return }
        // The user asked for it, so it is heard with the ring switch off too.
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        let player = AVPlayer(url: file)
        self.player = player
        player.play()
    }
}

/// Pinch or double tap to zoom, which SwiftUI has nothing for.
private struct WitlyZoomableImage: UIViewRepresentable {
    let image: UIImage
    
    func makeUIView(context: Context) -> WitlyZoomingScrollView {
        WitlyZoomingScrollView(image: image)
    }
    
    func updateUIView(_ view: WitlyZoomingScrollView, context: Context) { }
}

private final class WitlyZoomingScrollView: UIScrollView, UIScrollViewDelegate {
    private let imageView: UIImageView
    
    init(image: UIImage) {
        imageView = UIImageView(image: image)
        super.init(frame: .zero)
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)
        delegate = self
        maximumZoomScale = 5
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        // Not while zoomed, when the frame is the scroll view's to change.
        guard zoomScale == 1, imageView.frame != bounds else { return }
        imageView.frame = CGRect(origin: .zero, size: bounds.size)
        contentSize = bounds.size
    }
    
    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView
    }
    
    @objc private func toggleZoom(_ recognizer: UITapGestureRecognizer) {
        guard zoomScale == 1 else {
            setZoomScale(1, animated: true)
            return
        }
        let point = recognizer.location(in: imageView)
        let size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
        zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
    }
}

// MARK: - Previews

struct WitlyCreationFullScreenView_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        WitlyCreationFullScreenView(creation: WitlyPreviewCreationService.samples[3], store: .init(service: WitlyPreviewCreationService()),
                                    image: .witlyPreview(.systemIndigo))
    }
}
