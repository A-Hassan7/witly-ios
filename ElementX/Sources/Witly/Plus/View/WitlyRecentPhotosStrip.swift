//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The camera and the newest photos, at the top of the + menu.
struct WitlyRecentPhotosStrip: View {
    let onCamera: () -> Void
    let onPhoto: (NSItemProvider) -> Void
    
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var photos: WitlyRecentPhotos
    @State private var isPageShown = false
    
    private let radius: CGFloat = 15
    
    private var size: CGSize {
        dynamicTypeSize.isAccessibilitySize ? .init(width: 150, height: 160) : .init(width: 100, height: 118)
    }
    
    init(library: WitlyPhotoLibraryProtocol, onCamera: @escaping () -> Void, onPhoto: @escaping (NSItemProvider) -> Void) {
        _photos = State(initialValue: WitlyRecentPhotos(library: library))
        self.onCamera = onCamera
        self.onPhoto = onPhoto
    }
    
    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {
                WitlyPlusTile(title: UntranslatedL10n.screenWitlyChatPlusCamera, icon: \.takePhoto, isDark: true, action: onCamera)
                    .frame(width: size.width)
                    .accessibilityIdentifier(A11yIdentifiers.roomScreen.attachmentPickerCamera)
                switch photos.state {
                case .waiting:
                    ForEach(0..<4, id: \.self) { _ in
                        WitlyTokens.soft
                            .frame(width: size.width)
                            .clipShape(.rect(cornerRadius: radius))
                            .accessibilityHidden(true)
                    }
                case .photos(let recent):
                    ForEach(recent) { photo in
                        WitlyRecentPhotoButton(photo: photo, library: photos.library, size: size, radius: radius) { choose(photo) }
                    }
                case .off:
                    WitlyPlusTile(title: UntranslatedL10n.screenWitlyChatPhotosOffTitle, icon: \.image) { isPageShown = true }
                        .frame(width: size.width)
                        .accessibilityIdentifier(WitlyPlusA11yIdentifiers.photosOff)
                }
            }
            .frame(height: size.height)
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
        }
        .scrollIndicators(.hidden)
        .task { await photos.load() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await photos.refresh() }
        }
        .onChange(of: photos.state) { _, state in
            if state != .off {
                isPageShown = false
            }
        }
        .sheet(isPresented: $isPageShown) {
            WitlyPhotosOffPage { isPageShown = false }
        }
    }
    
    private func choose(_ photo: WitlyRecentPhoto) {
        if let file = photos.library.file(of: photo) {
            onPhoto(file)
        }
    }
}

private struct WitlyRecentPhotoButton: View {
    let photo: WitlyRecentPhoto
    let library: WitlyPhotoLibraryProtocol
    let size: CGSize
    let radius: CGFloat
    let action: () -> Void
    
    @Environment(\.displayScale) private var displayScale
    @State private var picture: UIImage?
    
    var body: some View {
        Button(action: action) {
            WitlyTokens.soft
                .overlay {
                    if let picture {
                        Image(uiImage: picture)
                            .resizable()
                            .scaledToFill()
                    }
                }
                .frame(width: size.width, height: size.height)
                .clipShape(.rect(cornerRadius: radius))
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel(L10n.commonImage)
        .accessibilityValue(photo.date?.formatted(date: .abbreviated, time: .shortened) ?? "")
        .accessibilityIdentifier(WitlyPlusA11yIdentifiers.photo)
        .task(id: photo.id) {
            let pixels = CGSize(width: size.width * displayScale, height: size.height * displayScale)
            for await sharper in library.pictures(of: photo, size: pixels) {
                picture = sharper
            }
        }
    }
}

/// Witly may not look at the photos. The other choices in the + menu work without.
struct WitlyPhotosOffPage: View {
    let onClose: () -> Void
    
    @Environment(\.openURL) private var openURL
    
    var body: some View {
        VStack(spacing: 0) {
            WitlySheetHeader(title: UntranslatedL10n.screenWitlyChatPhotosTitle, onClose: onClose)
            ScrollView {
                WitlyQuietState(.none, title: UntranslatedL10n.screenWitlyChatPhotosOffTitle,
                                message: UntranslatedL10n.screenWitlyChatPhotosOffMessage,
                                actionTitle: UIDevice.current.userInterfaceIdiom == .pad
                                    ? UntranslatedL10n.screenWitlySettingsAlertsOpenIpad
                                    : UntranslatedL10n.screenWitlySettingsAlertsOpenIphone) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(WitlyTokens.Radius.sheet)
        .presentationBackground(WitlyTokens.Chat.paper)
    }
}
