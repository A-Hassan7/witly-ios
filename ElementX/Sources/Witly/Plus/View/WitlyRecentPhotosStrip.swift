//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The camera and the newest photos, at the top of the + menu.
struct WitlyRecentPhotosStrip: View {
    let onCamera: () -> Void
    let onPhoto: (WitlyPhotoFile) -> Void
    
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var photos: WitlyRecentPhotos
    @State private var isPageShown = false
    
    private let radius: CGFloat = 15
    
    /// "Photos are off" has to fit below its icon, on three lines if the text is large.
    private var size: CGSize {
        if dynamicTypeSize >= .accessibility4 {
            .init(width: 190, height: 230)
        } else if dynamicTypeSize.isAccessibilitySize {
            .init(width: 160, height: 190)
        } else {
            .init(width: 100, height: 118)
        }
    }
    
    init(photos: WitlyRecentPhotos, onCamera: @escaping () -> Void, onPhoto: @escaping (WitlyPhotoFile) -> Void) {
        _photos = State(initialValue: photos)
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
                        WitlyRecentPhotoButton(photo: photo, library: photos.library, size: size, radius: radius, isSlow: photos.slowID == photo.id) {
                            photos.tap(photo, onRead: onPhoto)
                        }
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
        .onDisappear { photos.stopReading() }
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
        .alert(L10n.screenRoomErrorFailedProcessingMedia, isPresented: $photos.hasFailed) {
            Button(L10n.actionOk) { }
        }
    }
}

private struct WitlyRecentPhotoButton: View {
    let photo: WitlyRecentPhoto
    let library: WitlyPhotoLibraryProtocol
    let size: CGSize
    let radius: CGFloat
    /// It is being read, and a tap stops that.
    let isSlow: Bool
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
                .overlay {
                    if isSlow {
                        cover
                    }
                }
                .frame(width: size.width, height: size.height)
                .clipShape(.rect(cornerRadius: radius))
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel(isSlow ? L10n.actionCancel : L10n.commonImage)
        .accessibilityValue(spokenValue)
        .accessibilityIdentifier(WitlyPlusA11yIdentifiers.photo)
        .task(id: photo.id) {
            let pixels = CGSize(width: size.width * displayScale, height: size.height * displayScale)
            for await sharper in library.pictures(of: photo, size: pixels) {
                picture = sharper
            }
        }
    }
    
    private var spokenValue: String {
        if isSlow {
            return L10n.commonLoading
        }
        return photo.date?.formatted(date: .abbreviated, time: .shortened) ?? ""
    }
    
    /// Dark in dark mode too, as it lies on a photo.
    private var cover: some View {
        Color.black.opacity(0.55)
            .overlay {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
            }
            .overlay(alignment: .topTrailing) {
                CompoundIcon(\.close, size: .small, relativeTo: WitlyTokens.Fonts.note)
                    .foregroundStyle(.white)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .padding(8)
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
