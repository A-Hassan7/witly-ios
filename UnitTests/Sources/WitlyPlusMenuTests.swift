//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
@testable import ElementX
import Foundation
import Testing

/// The + menu and the bar for a voice message. Every chat and photo is invented.
@MainActor
struct WitlyPlusMenuTests {
    @Test
    func theSwitchIsOff() {
        #expect(!WitlyRedesign.showsPlusMenu)
    }
    
    // MARK: - What a chat is offered
    
    @Test(arguments: [
        (.whatsapp, [.photos, .file, .location, .poll, .sticker, .formatting]),
        (.instagram, [.photos, .sticker, .formatting]),
        (.slack, [.photos, .file, .sticker, .formatting]),
        (.unknown, [.photos, .file, .location, .poll, .sticker, .formatting])
    ] as [(WitlyPlatformIdentity, [WitlyPlusChoice])])
    func onlyWhatTheAppTakes(platform: WitlyPlatformIdentity, expected: [WitlyPlusChoice]) {
        #expect(WitlyPlusChoice.offered(in: .init(platform: platform), takesLocation: true, hasStickers: true) == expected)
    }
    
    @Test
    func aBridgesBotCountsAsAnotherApp() {
        let choices = WitlyPlusChoice.offered(in: .init(platform: .unknown, hasBridgeBot: true), takesLocation: true, hasStickers: false)
        #expect(choices == [.photos, .formatting])
    }
    
    @Test
    func noMapAndNoStickers() {
        let choices = WitlyPlusChoice.offered(in: .init(platform: .whatsapp), takesLocation: false, hasStickers: false)
        #expect(choices == [.photos, .file, .poll, .formatting])
    }
    
    @Test
    func theChatSaysWhereItIsFrom() {
        let chat = WitlyMadeUp.chats[0]
        let clientProxy = ClientProxyMock(.init())
        clientProxy.roomSummaryForIdentifierClosure = { id in id == chat.id ? chat.summary : nil }
        let shown = WitlyPlusChat(roomProxy: chat.roomProxy, clientProxy: clientProxy)
        
        #expect(shown.name == chat.name)
        #expect(shown.platform == .whatsapp)
        #expect(!shown.hasBridgeBot)
    }
    
    @Test
    func aBridgesBotIsSeenBeforeTheAppIsKnown() {
        let roomProxy = WitlyMadeUp.chats[0].roomProxy
        (roomProxy.infoPublisher.value as? RoomInfoProxyMock)?.creators = ["@slackbot-1a2b3c4d:example.com"]
        let clientProxy = ClientProxyMock(.init())
        clientProxy.roomSummaryForIdentifierClosure = { _ in nil }
        
        #expect(WitlyPlusChat(roomProxy: roomProxy, clientProxy: clientProxy).isFromAnotherApp)
    }
    
    // MARK: - Choosing
    
    @Test
    func onlyTheFirstTapCounts() {
        let menu = WitlyPlusMenu()
        menu.open(in: .init(name: "Priya"))
        menu.choose(.choice(.poll))
        #expect(!menu.isOpen)
        menu.choose(.camera)
        
        guard case .choice(.poll) = menu.closed() else {
            Issue.record("The first one should be done")
            return
        }
        // Neither does it happen again.
        #expect(menu.closed() == nil)
    }
    
    @Test
    func closingChoosesNothing() {
        let menu = WitlyPlusMenu()
        menu.open(in: .init())
        menu.isOpen = false
        // While it slides away.
        menu.choose(.camera)
        #expect(menu.closed() == nil)
    }
    
    @Test
    func aPhotoGoesToThePageThatAsksBeforeSending() {
        let provider = NSItemProvider()
        guard case .handlePasteOrDrop(let providers) = WitlyPlusPick.photo(provider).viewAction else {
            Issue.record("A photo should go the way of a pasted one")
            return
        }
        #expect(providers == [provider])
    }
    
    @Test
    func theLastTileFillsItsRow() {
        #expect(WitlyPlusGrid.widths(count: 5, columns: 3, spacing: 7, width: 314) == [100, 100, 100, 100, 207])
        #expect(WitlyPlusGrid.widths(count: 3, columns: 3, spacing: 7, width: 314) == [100, 100, 100])
        #expect(WitlyPlusGrid.widths(count: 2, columns: 3, spacing: 7, width: 314) == [100, 207])
        #expect(WitlyPlusGrid.widths(count: 2, columns: 1, spacing: 7, width: 314) == [314, 314])
    }
    
    // MARK: - Recent photos
    
    @Test(arguments: [WitlyPhotoAccess.full, .limited])
    func itAsksOnceAndShowsThePhotos(answer: WitlyPhotoAccess) async {
        let library = WitlyMadeUpPhotoLibrary(access: .notAsked, answer: answer, count: 3)
        let photos = WitlyRecentPhotos(library: library)
        #expect(photos.state == .waiting)
        // Making it doesn't ask yet.
        #expect(library.askedCount == 0)
        
        await photos.load()
        await photos.load()
        
        #expect(library.askedCount == 1)
        guard case .photos(let shown) = photos.state else {
            Issue.record("The photos should show")
            return
        }
        #expect(shown.map(\.id) == ["0", "1", "2"])
    }
    
    @Test(arguments: [WitlyPhotoAccess.denied, .restricted])
    func withoutAccessPhotosAreOff(answer: WitlyPhotoAccess) async {
        let asked = WitlyMadeUpPhotoLibrary(access: .notAsked, answer: answer)
        let photos = WitlyRecentPhotos(library: asked)
        await photos.load()
        #expect(photos.state == .off)
        
        // It is iOS that asks only once, so another menu goes straight to the same.
        let known = WitlyMadeUpPhotoLibrary(access: answer)
        let others = WitlyRecentPhotos(library: known)
        await others.load()
        #expect(others.state == .off)
        #expect(known.askedCount == 0)
        
        // Back from Settings.
        asked.access = .full
        await photos.refresh()
        #expect(photos.state != .off)
    }
    
    // MARK: - Voice message
    
    private let recording = ComposerMode.recordVoiceMessage(state: AudioRecorderState())
    
    private func review(isUploading: Bool = false) -> ComposerMode {
        .previewVoiceMessage(state: AudioPlayerState(id: .recorderPreview, title: "", duration: 1), waveform: .data([]), isUploading: isUploading)
    }
    
    @Test
    func sendWhileItRecordsStopsFirst() {
        var sending = WitlyVoiceSending()
        let first = sending.send(in: recording)
        #expect(isStop(first))
        #expect(sending.isWaiting)
        let second = sending.send(in: recording)
        #expect(second == nil)
        
        let stopped = sending.modeChanged(to: review())
        #expect(isSend(stopped))
        #expect(!sending.isWaiting)
        // It isn't sent again by itself after that failed.
        let uploading = sending.modeChanged(to: review(isUploading: true))
        #expect(uploading == nil)
        let failed = sending.modeChanged(to: review())
        #expect(failed == nil)
    }
    
    @Test
    func sendAfterListening() {
        var sending = WitlyVoiceSending()
        let stopped = sending.modeChanged(to: review())
        #expect(stopped == nil)
        let sent = sending.send(in: review())
        #expect(isSend(sent))
        let uploading = sending.send(in: review(isUploading: true))
        #expect(uploading == nil)
    }
    
    @Test
    func nothingIsSentAfterTheBinOrAFailure() {
        var discarded = WitlyVoiceSending()
        _ = discarded.send(in: recording)
        guard case .voiceMessage(.deleteRecording) = discarded.discard() else {
            Issue.record("The recording should go")
            return
        }
        let afterBin = discarded.modeChanged(to: review())
        #expect(afterBin == nil)
        
        var failed = WitlyVoiceSending()
        _ = failed.send(in: recording)
        let afterFailure = failed.modeChanged(to: .default)
        #expect(afterFailure == nil)
        #expect(!failed.isWaiting)
        let nextRecording = failed.modeChanged(to: review())
        #expect(nextRecording == nil)
    }
    
    private func isStop(_ action: ComposerToolbarViewAction?) -> Bool {
        if case .voiceMessage(.stopRecording) = action {
            true
        } else {
            false
        }
    }
    
    private func isSend(_ action: ComposerToolbarViewAction?) -> Bool {
        if case .sendMessage = action {
            true
        } else {
            false
        }
    }
}
#endif
