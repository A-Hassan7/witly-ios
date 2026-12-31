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
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var height = WitlyPhotosOffHeight()
    /// What iOS keeps free at the bottom, where the iPhone has no button.
    @State private var bottomInset: CGFloat = 0
    
    private var isOnItsSide: Bool {
        verticalSizeClass == .compact
    }
    
    var body: some View {
        VStack(spacing: 0) {
            WitlySheetHeader(title: UntranslatedL10n.screenWitlyChatPhotosTitle, onClose: onClose)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height.header = $0 }
            ViewThatFits(in: .vertical) {
                everything(isAnimated: true)
                withoutMascot
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(alignment: .top) {
            // Measured beside what shows, as that may be the one without the mascot.
            everything(isAnimated: false)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height.content = $0 }
                .hidden()
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height.page = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
        // It has a close button, and on its side its words need all of the height.
        .witlySheetHeight(height.needed, or: height.others, standsLowOnItsSide: false)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(WitlyTokens.Radius.sheet)
        .presentationBackground(WitlyTokens.Chat.paper)
    }
    
    private func everything(isAnimated: Bool) -> some View {
        WitlyQuietState(.none, title: UntranslatedL10n.screenWitlyChatPhotosOffTitle,
                        message: UntranslatedL10n.screenWitlyChatPhotosOffMessage,
                        isAnimated: isAnimated,
                        actionTitle: WitlyPhotosOffButton.title,
                        action: openSettings)
    }
    
    /// For the largest text, a small iPhone, or one on its side. The words scroll, and the button is always there.
    private var withoutMascot: some View {
        VStack(spacing: 0) {
            ScrollView {
                WitlyPhotosOffWords(isOnItsSide: isOnItsSide)
            }
            .scrollBounceBehavior(.basedOnSize)
            .witlyFadesWhereCut(height: 24)
            WitlyPhotosOffButton(isOnItsSide: isOnItsSide, bottomInset: bottomInset, action: openSettings)
        }
    }
    
    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
    }
}

/// How high the sheet about photos that are off is: half the screen if everything fits there, otherwise as high as all of it.
struct WitlyPhotosOffHeight {
    /// So that a rounding of iOS doesn't cost the mascot.
    static let spare: CGFloat = 8
    
    var header: CGFloat = 0 { didSet { compare() } }
    /// With the mascot and the button.
    var content: CGFloat = 0 { didSet { compare() } }
    /// What the sheet has now.
    var page: CGFloat = 0 { didSet { compare() } }
    
    /// It stays so, as the sheet is higher from then on.
    private var needsMoreThanHalf = false
    
    /// Nil while half the screen is enough.
    var needed: CGFloat? {
        needsMoreThanHalf ? (header + content).rounded(.up) + Self.spare : nil
    }
    
    /// What the sheet can be pulled to as well.
    var others: Set<PresentationDetent> {
        needsMoreThanHalf ? [.large] : [.medium, .large]
    }
    
    private mutating func compare() {
        guard header > 0, content > 0, page > 0 else { return }
        if header + content > page {
            needsMoreThanHalf = true
        }
    }
}

/// The words by themselves. On its side an iPhone just has room for them with the largest text if no space is kept around them.
/// What is left over then stands between them and the button.
struct WitlyPhotosOffWords: View {
    let isOnItsSide: Bool
    
    var body: some View {
        VStack(spacing: isOnItsSide ? 2 : 10) {
            Text(UntranslatedL10n.screenWitlyChatPhotosOffTitle)
                .font(WitlyTokens.Fonts.message)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
            Text(UntranslatedL10n.screenWitlyChatPhotosOffMessage)
                .font(WitlyTokens.Fonts.preview)
                .foregroundStyle(WitlyTokens.muted)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 14)
        .padding(.vertical, isOnItsSide ? 0 : 8)
    }
}

/// Fixed at the bottom, and looks like the one in `WitlyQuietState`.
struct WitlyPhotosOffButton: View {
    static var title: String {
        UIDevice.current.userInterfaceIdiom == .pad
            ? UntranslatedL10n.screenWitlySettingsAlertsOpenIpad
            : UntranslatedL10n.screenWitlySettingsAlertsOpenIphone
    }
    
    var isOnItsSide = false
    var bottomInset: CGFloat = 0
    let action: () -> Void
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        Button(action: action) {
            Text(Self.title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(accent.onFill)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 9)
                .padding(.horizontal, 18)
                .frame(minWidth: 155, minHeight: 48)
                .background(accent.fill, in: .capsule)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
        .padding(.top, isOnItsSide ? 0 : 12)
        .padding(.bottom, isOnItsSide ? max(0, 12 - bottomInset) : 12)
    }
}
