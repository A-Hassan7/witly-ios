//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

/// The + menu, open in a WhatsApp chat. The photos are drawn, and what is tapped only closes it.
class WitlyMadeUpPlusScreen: WitlyMadeUpScreen {
    override class var name: String {
        "plus"
    }
    
    fileprivate var chat: WitlyPlusChat {
        .init(name: WitlyMadeUp.chats[0].name, platform: .whatsapp)
    }
    
    fileprivate var hasStickers: Bool {
        false
    }
    
    fileprivate var library: WitlyMadeUpPhotoLibrary {
        .init(access: .full)
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpPlusView(chat: chat, hasStickers: hasStickers, photos: photos))
    }
    
    fileprivate var photos: WitlyRecentPhotos {
        .init(library: library)
    }
}

final class WitlyMadeUpPlusInstagramScreen: WitlyMadeUpPlusScreen {
    override class var name: String {
        "plus-instagram"
    }
    
    override fileprivate var chat: WitlyPlusChat {
        .init(name: "Kofi", platform: .instagram)
    }
}

final class WitlyMadeUpPlusSlackScreen: WitlyMadeUpPlusScreen {
    override class var name: String {
        "plus-slack"
    }
    
    override fileprivate var chat: WitlyPlusChat {
        .init(name: "Design crew and everybody who sits on the third floor", platform: .slack)
    }
}

/// A chat of Witly's own, with stickers.
final class WitlyMadeUpPlusOwnScreen: WitlyMadeUpPlusScreen {
    override class var name: String {
        "plus-own"
    }
    
    override fileprivate var chat: WitlyPlusChat {
        .init(name: "Flat 4")
    }
    
    override fileprivate var hasStickers: Bool {
        true
    }
}

/// While iOS asks.
final class WitlyMadeUpPlusAskingScreen: WitlyMadeUpPlusScreen {
    override class var name: String {
        "plus-asking"
    }
    
    override fileprivate var library: WitlyMadeUpPhotoLibrary {
        .init(access: .notAsked)
    }
}

/// Without access to the photos. A tap on "Photos are off" opens its page.
final class WitlyMadeUpPlusOffScreen: WitlyMadeUpPlusScreen {
    override class var name: String {
        "plus-off"
    }
    
    override fileprivate var library: WitlyMadeUpPhotoLibrary {
        .init(access: .denied)
    }
}

/// The user let Witly see some photos, but picked none.
final class WitlyMadeUpPlusNoPhotosScreen: WitlyMadeUpPlusScreen {
    override class var name: String {
        "plus-no-photos"
    }
    
    override fileprivate var library: WitlyMadeUpPhotoLibrary {
        .init(access: .limited, count: 0)
    }
}

/// The second photo was tapped, and iCloud takes its time. A tap on it stops that.
final class WitlyMadeUpPlusLoadingScreen: WitlyMadeUpPlusScreen {
    override class var name: String {
        "plus-loading"
    }
    
    override fileprivate var photos: WitlyRecentPhotos {
        let photos = WitlyRecentPhotos(library: WitlyMadeUpPhotoLibrary(access: .full, reading: .endless))
        photos.tap(.init(id: "1", date: nil)) { _ in }
        return photos
    }
}

/// The page "Photos are off".
final class WitlyMadeUpPhotosOffScreen: WitlyMadeUpScreen {
    override class var name: String {
        "photos-off"
    }
    
    override var view: AnyView {
        AnyView(WitlyWallpaper(color: WitlyTokens.Chat.wall)
            .ignoresSafeArea()
            .sheet(isPresented: .constant(true)) { WitlyPhotosOffPage { } })
    }
}

private struct WitlyMadeUpPlusView: View {
    let chat: WitlyPlusChat
    let hasStickers: Bool
    let photos: WitlyRecentPhotos
    
    @State private var isPresented = true
    
    var body: some View {
        WitlyWallpaper(color: WitlyTokens.Chat.wall)
            .ignoresSafeArea()
            .sheet(isPresented: $isPresented) {
                WitlyPlusSheet(chat: chat, choices: WitlyPlusChoice.offered(in: chat, takesLocation: WitlyLocationSharing.isOffered, hasStickers: hasStickers),
                               photos: photos) { _ in isPresented = false }
            }
    }
}

/// Drawn pictures. If it hasn't asked, nobody answers.
final class WitlyMadeUpPhotoLibrary: WitlyPhotoLibraryProtocol {
    /// How reading a whole photo goes.
    enum Reading {
        case quick
        case endless
        case failing
    }
    
    var access: WitlyPhotoAccess
    /// What the user answers. Nil for no answer.
    var answer: WitlyPhotoAccess?
    var count: Int
    var reading: Reading
    private(set) var askedCount = 0
    
    private static let drawings: [(symbol: String, color: UIColor)] = [("🎤", .systemIndigo), ("🍜", .systemOrange), ("🏖️", .systemTeal), ("🐈", .systemPink), ("⚽️", .systemGreen)]
    
    init(access: WitlyPhotoAccess, answer: WitlyPhotoAccess? = nil, count: Int = 5, reading: Reading = .quick) {
        self.access = access
        self.answer = answer
        self.count = count
        self.reading = reading
    }
    
    func askForAccess() async -> WitlyPhotoAccess {
        askedCount += 1
        if let answer {
            access = answer
        } else {
            try? await Task.sleep(for: .seconds(3600))
        }
        return access
    }
    
    func newest(_ count: Int) async -> [WitlyRecentPhoto] {
        (0..<min(count, self.count)).map { (index: Int) -> WitlyRecentPhoto in
            let age: TimeInterval = Double(index) * 3600
            return WitlyRecentPhoto(id: "\(index)", date: Date.now.addingTimeInterval(-age))
        }
    }
    
    func pictures(of photo: WitlyRecentPhoto, size: CGSize) -> AsyncStream<UIImage> {
        let picture = Self.picture(of: photo, size: size)
        return AsyncStream { continuation in
            continuation.yield(picture)
            continuation.finish()
        }
    }
    
    private static func picture(of photo: WitlyRecentPhoto, size: CGSize) -> UIImage {
        let drawing = drawings[(Int(photo.id) ?? 0) % drawings.count]
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            drawing.color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let side: CGFloat = min(size.width, size.height)
            let symbolSide: CGFloat = side * 0.6
            let x: CGFloat = (size.width - symbolSide) / 2
            let y: CGFloat = (size.height - symbolSide) / 2
            (drawing.symbol as NSString).draw(at: CGPoint(x: x, y: y),
                                              withAttributes: [.font: UIFont.systemFont(ofSize: side * 0.48)])
        }
    }
    
    func file(of photo: WitlyRecentPhoto) async throws -> WitlyPhotoFile {
        switch reading {
        case .quick: break
        case .endless: try await Task.sleep(for: .seconds(3600))
        case .failing: throw CocoaError(.fileNoSuchFile)
        }
        return .init(name: photo.id, type: .jpeg, data: Self.picture(of: photo, size: .init(width: 600, height: 600)).jpegData(compressionQuality: 0.8) ?? Data())
    }
    
    func changes() -> AsyncStream<Void> {
        AsyncStream { $0.finish() }
    }
}

// MARK: - Voice message

/// The bar for a voice message in a chat, while it records.
class WitlyMadeUpVoiceRecordingScreen: WitlyMadeUpScreen {
    override class var name: String {
        "voice-recording"
    }
    
    fileprivate var shown: WitlyMadeUpVoiceMessage.Shown {
        .recording
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpVoiceView(shown: shown))
    }
}

/// Stopped, to be listened to.
final class WitlyMadeUpVoiceReviewScreen: WitlyMadeUpVoiceRecordingScreen {
    override class var name: String {
        "voice-review"
    }
    
    override fileprivate var shown: WitlyMadeUpVoiceMessage.Shown {
        .review
    }
}

final class WitlyMadeUpVoicePlayingScreen: WitlyMadeUpVoiceRecordingScreen {
    override class var name: String {
        "voice-playing"
    }
    
    override fileprivate var shown: WitlyMadeUpVoiceMessage.Shown {
        .playing
    }
}

final class WitlyMadeUpVoiceSendingScreen: WitlyMadeUpVoiceRecordingScreen {
    override class var name: String {
        "voice-sending"
    }
    
    override fileprivate var shown: WitlyMadeUpVoiceMessage.Shown {
        .sending
    }
}

/// As a reply to a message.
final class WitlyMadeUpVoiceReplyScreen: WitlyMadeUpVoiceRecordingScreen {
    override class var name: String {
        "voice-reply"
    }
    
    override fileprivate var shown: WitlyMadeUpVoiceMessage.Shown {
        .reply
    }
}

private struct WitlyMadeUpVoiceView: View {
    @State private var message: WitlyMadeUpVoiceMessage
    
    init(shown: WitlyMadeUpVoiceMessage.Shown) {
        _message = State(initialValue: WitlyMadeUpVoiceMessage(shown: shown))
    }
    
    var body: some View {
        WitlyWallpaper(color: WitlyTokens.Chat.wall)
            .ignoresSafeArea()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ComposerToolbar(context: message.composer.context)
                    .padding(.top, 8)
                    .background(WitlyTokens.Chat.paper.ignoresSafeArea())
                    .environmentObject(message.timeline.context)
                    .environment(\.timelineContext, message.timeline.context)
                    .environment(\.witlyShowsPlusMenu, true)
            }
            .onAppear { message.start() }
    }
}

/// A recording that nobody made: 12 seconds long.
private final class WitlyMadeUpVoiceMessage {
    enum Shown {
        case recording
        case review
        case playing
        case sending
        case reply
    }
    
    let composer = ComposerToolbarViewModel.mock()
    let timeline = TimelineViewModel.mock
    private let shown: Shown
    private let recorder = AudioRecorderMock()
    private let player = AudioPlayerMock()
    private let playerActions = PassthroughSubject<AudioPlayerAction, Never>()
    
    private static let seconds: TimeInterval = 12
    private static let samples: [Float] = (0..<400).map { (index: Int) -> Float in
        let x = Double(index)
        let wave: Double = sin(x * 0.7) * cos(x * 0.13)
        return Float(0.5 + 0.35 * wave)
    }
    
    init(shown: Shown) {
        self.shown = shown
        recorder.underlyingActions = Empty().eraseToAnyPublisher()
        recorder.underlyingCurrentTime = Self.seconds
        recorder.underlyingIsRecording = true
        recorder.averagePowerClosure = { Float.random(in: 0.2...0.8) }
        player.underlyingActions = playerActions.eraseToAnyPublisher()
        player.underlyingDuration = Self.seconds
        player.underlyingCurrentTime = Self.seconds / 3
        player.underlyingState = .playing
    }
    
    func start() {
        switch shown {
        case .recording:
            record()
        case .reply:
            let answered = WitlyMadeUp.chats[0].messages[4]
            composer.process(timelineAction: .setMode(mode: .reply(eventID: answered.id,
                                                                   replyDetails: .loaded(sender: .init(id: WitlyMadeUp.priya.id, displayName: WitlyMadeUp.priya.name),
                                                                                         eventID: answered.id,
                                                                                         eventContent: .message(.text(.init(body: answered.text)))),
                                                                   isThread: false)))
            record()
        case .review, .playing, .sending:
            let state = AudioPlayerState(id: .recorderPreview, title: L10n.commonVoiceMessage, duration: Self.seconds)
            composer.process(timelineAction: .setMode(mode: .previewVoiceMessage(state: state, waveform: .data(Self.samples), isUploading: shown == .sending)))
            if shown == .playing {
                state.attachAudioPlayer(player)
                playerActions.send(.didStartPlaying)
            }
        }
    }
    
    private func record() {
        let state = AudioRecorderState()
        state.attachAudioRecorder(recorder)
        composer.process(timelineAction: .setMode(mode: .recordVoiceMessage(state: state)))
    }
}
#endif
