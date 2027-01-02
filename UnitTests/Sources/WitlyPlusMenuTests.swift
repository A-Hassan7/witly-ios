//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
@testable import ElementX
import ImageIO
import Photos
import SwiftUI
import Testing
import UIKit
import UniformTypeIdentifiers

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
        (.slack, [.photos, .file, .formatting]),
        (.unknown, [.photos, .file, .location, .poll, .sticker, .formatting])
    ] as [(WitlyPlatformIdentity, [WitlyPlusChoice])])
    func onlyWhatTheAppTakes(platform: WitlyPlatformIdentity, expected: [WitlyPlusChoice]) {
        #expect(WitlyPlusChoice.offered(in: .init(platform: platform), takesLocation: true, hasStickers: true) == expected)
    }
    
    @Test
    func aBridgesBotCountsAsAnotherApp() {
        let choices = WitlyPlusChoice.offered(in: .init(platform: .unknown, hasBridgeBot: true), takesLocation: true, hasStickers: true)
        #expect(choices == [.photos, .formatting])
    }
    
    @Test
    func noMapAndNoStickers() {
        let choices = WitlyPlusChoice.offered(in: .init(platform: .whatsapp), takesLocation: false, hasStickers: false)
        #expect(choices == [.photos, .file, .poll, .formatting])
    }
    
    @Test(arguments: [true, false])
    func theChatSaysWhereItIsFrom(isMadeByBot: Bool) throws {
        let chat = WitlyMadeUp.chats[0]
        let roomProxy = chat.roomProxy
        if !isMadeByBot {
            try withoutBot(roomProxy)
        }
        let clientProxy = ClientProxyMock(.init())
        clientProxy.roomSummaryForIdentifierClosure = { id in id == chat.id ? chat.summary : nil }
        let shown = WitlyPlusChat(roomProxy: roomProxy, clientProxy: clientProxy)
        
        #expect(shown.name == chat.name)
        #expect(shown.platform == .whatsapp)
        #expect(shown.hasBridgeBot == isMadeByBot)
        #expect(shown.isFromAnotherApp, "The app is known, with a bot or without")
    }
    
    @Test
    func aBridgesBotIsSeenBeforeTheAppIsKnown() {
        let roomProxy = WitlyMadeUp.chats[0].roomProxy
        (roomProxy.infoPublisher.value as? RoomInfoProxyMock)?.creators = ["@slackbot-1a2b3c4d:example.com"]
        let clientProxy = ClientProxyMock(.init())
        clientProxy.roomSummaryForIdentifierClosure = { _ in nil }
        
        #expect(WitlyPlusChat(roomProxy: roomProxy, clientProxy: clientProxy).isFromAnotherApp)
    }
    
    @Test(arguments: [("telegrambot-1a2b3c4d", true), ("messengerbot", true), ("priya", false), ("telegrambot-late", false)])
    func anAppThatWitlyDoesNotKnowIsAnotherApp(creator: String, isAnotherApp: Bool) throws {
        let roomProxy = WitlyMadeUp.chats[0].roomProxy
        let server = try #require(WitlyPlatformIdentity.server(of: roomProxy.ownUserID))
        let info = try #require(roomProxy.infoPublisher.value as? RoomInfoProxyMock)
        let clientProxy = ClientProxyMock(.init())
        clientProxy.roomSummaryForIdentifierClosure = { _ in nil }
        
        info.creators = ["@\(creator):\(server)"]
        #expect(WitlyPlusChat(roomProxy: roomProxy, clientProxy: clientProxy).isFromAnotherApp == isAnotherApp)
        // On another server that is a name like any other.
        info.creators = ["@\(creator):elsewhere.example.com"]
        #expect(!WitlyPlusChat(roomProxy: roomProxy, clientProxy: clientProxy).isFromAnotherApp)
    }
    
    @Test
    func aBridgesServiceMemberGivesItAwayToo() throws {
        let roomProxy = WitlyMadeUp.chats[0].roomProxy
        let clientProxy = ClientProxyMock(.init())
        clientProxy.roomSummaryForIdentifierClosure = { _ in nil }
        #expect(WitlyPlusChat(roomProxy: roomProxy, clientProxy: clientProxy).isFromAnotherApp, "Its bot made the chat")
        
        try withoutBot(roomProxy)
        #expect(!WitlyPlusChat(roomProxy: roomProxy, clientProxy: clientProxy).isFromAnotherApp)
        
        let member = try #require(roomProxy.membersPublisher.value.last as? RoomMemberProxyMock)
        member.isServiceMember = true
        #expect(WitlyPlusChat(roomProxy: roomProxy, clientProxy: clientProxy).isFromAnotherApp)
    }
    
    /// The made-up chats from another app are made by its bridge's bot, as in the app.
    private func withoutBot(_ roomProxy: JoinedRoomProxyMock) throws {
        try #require(roomProxy.infoPublisher.value as? RoomInfoProxyMock).creators = []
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
    func eachDoesWhatItDoesInElementsMenu() {
        let expected: [(pick: WitlyPlusPick, attachment: ComposerAttachmentType)] = [
            (.camera, .camera),
            (.choice(.photos), .photoLibrary),
            (.choice(.file), .file),
            (.choice(.location), .location),
            (.choice(.poll), .poll),
            (.choice(.sticker), .sticker)
        ]
        for (pick, attachment) in expected {
            guard case .attach(let shown) = pick.viewAction else {
                Issue.record("It should attach something")
                continue
            }
            #expect(shown == attachment)
        }
    }
    
    @Test
    func textFormattingOpensItsBar() {
        guard case .enableTextFormatting = WitlyPlusPick.choice(.formatting).viewAction else {
            Issue.record("The bar for text formatting should open")
            return
        }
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
    
    @Test
    func twoTilesBesideEachOtherOnlyIfEveryLabelFits() {
        // Two columns of 150, and the last tile fills its row.
        let fits = WitlyPlusGrid(columns: 2, spacing: 7, neededWidths: [150, 90, 307])
        #expect(fits.columns(for: 307) == 2)
        #expect(fits.columns(for: 306) == 1)
        let tooLong = WitlyPlusGrid(columns: 2, spacing: 7, neededWidths: [90, 151, 90])
        #expect(tooLong.columns(for: 307) == 1)
        // Below the accessibility sizes nothing is asked for.
        #expect(WitlyPlusGrid(columns: 3, spacing: 7).columns(for: 307) == 3)
    }
    
    @Test(arguments: [DynamicTypeSize.accessibility1, .accessibility2, .accessibility3, .accessibility4, .accessibility5])
    func aLabelNeedsWholeWordsOnTwoLinesWithSpaceAtTheSides(textSize: DynamicTypeSize) {
        let label = WitlyPlusLabel(textSize: textSize)
        #expect(label.neededTileWidth("Location") == label.width(of: "Location") + 24)
        #expect(label.neededTileWidth("Text formatting") == label.width(of: "formatting") + 24)
        let photos = max(label.width(of: "Photos and"), label.width(of: "videos"))
        let otherPhotos = max(label.width(of: "Photos"), label.width(of: "and videos"))
        #expect(label.neededTileWidth("Photos and videos") == min(photos, otherPhotos) + 24)
        #expect(WitlyPlusLabel(textSize: textSize, isBold: true).width(of: "Location") > label.width(of: "Location"))
        
        // It measures with the font that the tile really has.
        for choice in WitlyPlusChoice.allCases {
            let text = Text(choice.title).font(WitlyTokens.Fonts.note.weight(.semibold)).fixedSize()
            let real = UIHostingController(rootView: text.environment(\.dynamicTypeSize, textSize)).sizeThatFits(in: .init(width: 2000, height: 2000))
            #expect(abs(real.width - label.width(of: choice.title)) <= 2)
        }
    }
    
    /// 370 is what the tiles have on an iPhone of 402 points.
    @Test
    func theLargestTextHasOneTilePerRowAndALandscapeIPhoneTwo() {
        func columns(_ textSize: DynamicTypeSize, _ width: CGFloat) -> Int {
            let label = WitlyPlusLabel(textSize: textSize)
            return WitlyPlusGrid(columns: 2, spacing: 7, neededWidths: WitlyPlusChoice.allCases.map { label.neededTileWidth($0.title) }).columns(for: width)
        }
        #expect(columns(.accessibility1, 370) == 2)
        #expect(columns(.accessibility5, 370) == 1)
        #expect(columns(.accessibility5, 800) == 2)
    }
    
    // MARK: - Recent photos
    
    @Test(arguments: [
        (.notDetermined, .notAsked), (.authorized, .full), (.limited, .limited), (.denied, .denied), (.restricted, .restricted)
    ] as [(PHAuthorizationStatus, WitlyPhotoAccess)])
    func everyAnswerOfIOS(status: PHAuthorizationStatus, expected: WitlyPhotoAccess) {
        #expect(WitlyPhotoAccess(status) == expected)
    }
    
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
    
    @Test
    func theSheetAboutPhotosBeingOffIsAsHighAsItNeeds() {
        var height = WitlyPhotosOffHeight()
        height.page = 400
        height.header = 60
        height.content = 340
        #expect(height.needed == nil)
        #expect(height.others == [.medium, .large])
        
        // Larger text.
        height.content = 500.4
        #expect(height.needed == 561 + WitlyPhotosOffHeight.spare)
        #expect(height.others == [.large])
        // The sheet has grown, and stays.
        height.page = 569
        #expect(height.needed == 561 + WitlyPhotosOffHeight.spare)
        #expect(height.others == [.large])
    }
    
    /// Upright, and on its side, with what iOS keeps for itself already taken off.
    @Test(arguments: [CGSize(width: 375, height: 620), CGSize(width: 667, height: 340)])
    func theWayToSettingsLeavesRoomForTheWords(page: CGSize) {
        func height(of view: some View) -> CGFloat {
            let host = UIHostingController(rootView: view.environment(\.dynamicTypeSize, .accessibility5))
            host.safeAreaRegions = []
            return host.sizeThatFits(in: .init(width: page.width, height: 2000)).height
        }
        let header = height(of: WitlySheetHeader(title: UntranslatedL10n.screenWitlyChatPhotosTitle) { })
        let button = height(of: WitlyPhotosOffButton { })
        #expect(button >= 48)
        #expect(page.height - header - button >= 80)
    }
    
    /// An iPhone of 402 points, which keeps 20 free at the bottom, and a small one with a button.
    @Test(arguments: [(CGSize(width: 750, height: 382), 20), (CGSize(width: 667, height: 375), 0)] as [(CGSize, CGFloat)])
    func onItsSideTheLargestWordsAreWhole(page: CGSize, bottomInset: CGFloat) {
        // All that the height can depend on is set here, and not taken from the simulator or from what another test left behind.
        func height(of view: some View, in width: CGFloat = page.width) -> CGFloat {
            let host = UIHostingController(rootView: view
                .typesettingLanguage(.init(languageCode: .english))
                .environment(\.locale, Locale(identifier: "en_US"))
                .environment(\.layoutDirection, .leftToRight)
                .environment(\.legibilityWeight, .regular)
                .environment(\.horizontalSizeClass, .compact)
                .environment(\.verticalSizeClass, .compact)
                .environment(\.dynamicTypeSize, .accessibility5))
            host.safeAreaRegions = []
            return host.sizeThatFits(in: .init(width: width, height: 2000)).height
        }
        let header = height(of: WitlySheetHeader(title: UntranslatedL10n.screenWitlyChatPhotosTitle) { })
        let words = height(of: WitlyPhotosOffWords(isOnItsSide: true))
        let button = height(of: WitlyPhotosOffButton(isOnItsSide: true, bottomInset: bottomInset) { })
        
        // Once in Xcode Cloud, on iOS 27.3, they were 54 points higher together, and nobody knows which one or why. So a failure says it.
        var parts: String {
            let empty = height(of: Color.clear.frame(height: 10))
            let message = Text(UntranslatedL10n.screenWitlyChatPhotosOffMessage).font(WitlyTokens.Fonts.preview)
            let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene
            return """
            header \(header) (usually 87.3), words \(words) (185.7), button \(button) (81.3 and what is free below it); \
            10 points \(empty), message \(height(of: message, in: page.width - 28)) (116.7), on one line \(height(of: message, in: 2000)) (58.7); \
            iOS \(UIDevice.current.systemVersion), \(Locale.preferredLanguages), bold text \(UIAccessibility.isBoldTextEnabled), \
            text size \(UIApplication.shared.preferredContentSizeCategory.rawValue), \
            scene \(String(describing: scene?.coordinateSpace.bounds.size)), windows \(scene?.windows.map(\.frame.size) ?? [])
            """
        }
        #expect(header + words + button <= page.height, "\(parts)")
    }
    
    // MARK: - Reading a photo
    
    private let photo = WitlyRecentPhoto(id: "1", date: nil)
    
    @Test
    func aTappedPhotoIsReadAndHandedOnOnce() async {
        let photos = WitlyRecentPhotos(library: WitlyMadeUpPhotoLibrary(access: .full))
        var read = [String]()
        photos.tap(photo) { read.append($0.name) }
        photos.tap(photo) { read.append($0.name) }
        await photos.reading?.value
        
        #expect(read == ["1"])
        #expect(photos.slowID == nil)
        #expect(!photos.hasFailed)
    }
    
    @Test
    func aSlowPhotoCanBeStopped() async {
        let photos = WitlyRecentPhotos(library: WitlyMadeUpPhotoLibrary(access: .full, reading: .endless), slowAfter: .zero)
        var read = [String]()
        photos.tap(photo) { read.append($0.name) }
        await photos.patience?.value
        #expect(photos.slowID == photo.id)
        
        photos.tap(photo) { read.append($0.name) }
        #expect(photos.slowID == nil)
        await photos.reading?.value
        #expect(read.isEmpty)
        // The user stopped it, so nothing went wrong.
        #expect(!photos.hasFailed)
    }
    
    @Test
    func anotherPhotoOrTheEndOfTheMenuStopsItToo() async {
        let library = WitlyMadeUpPhotoLibrary(access: .full, reading: .endless)
        let photos = WitlyRecentPhotos(library: library)
        var read = [String]()
        photos.tap(photo) { read.append($0.name) }
        let first = photos.reading
        library.reading = .quick
        photos.tap(.init(id: "2", date: nil)) { read.append($0.name) }
        #expect(first?.isCancelled == true)
        await photos.reading?.value
        #expect(read == ["2"])
        
        library.reading = .endless
        photos.tap(photo) { read.append($0.name) }
        photos.stopReading()
        await photos.reading?.value
        #expect(read == ["2"])
        #expect(!photos.hasFailed)
    }
    
    @Test
    func aPhotoThatCannotBeReadSaysSo() async {
        let photos = WitlyRecentPhotos(library: WitlyMadeUpPhotoLibrary(access: .full, reading: .failing))
        photos.tap(photo) { _ in Issue.record("There is nothing to hand on") }
        await photos.reading?.value
        #expect(photos.hasFailed)
        #expect(photos.slowID == nil)
    }
    
    /// TIFF stands for all that not every app takes, as not every Mac can make a HEIC.
    @Test
    func whatNotEveryAppTakesBecomesAJPEG() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let picture = UIGraphicsImageRenderer(size: .init(width: 30, height: 20), format: format).image { $0.fill(.init(x: 0, y: 0, width: 30, height: 20)) }
        let tiff = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(tiff as CFMutableData, UTType.tiff.identifier as CFString, 1, nil))
        try CGImageDestinationAddImage(destination, #require(picture.cgImage), [kCGImagePropertyOrientation: 6] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        
        let file = try await WitlyPhotoFile.thatArrives(name: "IMG_1", type: .tiff, data: tiff as Data)
        
        #expect(file.type == .jpeg)
        #expect(file.name == "IMG_1")
        let source = try #require(CGImageSourceCreateWithData(file.data as CFData, nil))
        #expect(CGImageSourceGetType(source) as String? == UTType.jpeg.identifier)
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == 30)
        #expect(properties[kCGImagePropertyPixelHeight] as? Int == 20)
        #expect(properties[kCGImagePropertyOrientation] as? Int == 6)
        #expect(file.provider.preferredContentType?.type == .jpeg)
    }
    
    @Test(arguments: [UTType.jpeg, .png, .gif, .webP])
    func whatEveryAppTakesStaysAsItIs(type: UTType) async throws {
        let data = Data("not looked at".utf8)
        let file = try await WitlyPhotoFile.thatArrives(name: "IMG_1", type: type, data: data)
        #expect(file.type == type)
        #expect(file.data == data)
        #expect(file.provider.preferredContentType?.type == type)
    }
    
    // MARK: - Voice message
    
    private let recording = ComposerMode.recordVoiceMessage(state: AudioRecorderState())
    
    private func review(isUploading: Bool = false) -> ComposerMode {
        .previewVoiceMessage(state: AudioPlayerState(id: .recorderPreview, title: "", duration: 1), waveform: .data([]), isUploading: isUploading)
    }
    
    @Test
    func sendWhileItRecordsStopsFirst() {
        let sending = WitlyVoiceSending()
        let first = sending.send(in: recording)
        #expect(isStop(first))
        #expect(sending.isBusy)
        let second = sending.send(in: recording)
        #expect(second == nil)
        
        let stopped = sending.modeChanged(to: review())
        #expect(isSend(stopped))
    }
    
    @Test
    func aRecordingIsSentOnlyOnce() {
        let sending = WitlyVoiceSending()
        let stopped = sending.modeChanged(to: review())
        #expect(stopped == nil)
        #expect(!sending.isBusy)
        let first = sending.send(in: review())
        #expect(isSend(first))
        
        // Before Element shows that it is being sent.
        #expect(sending.isBusy)
        let second = sending.send(in: review())
        #expect(second == nil)
        let uploading = sending.modeChanged(to: review(isUploading: true))
        #expect(uploading == nil)
        let third = sending.send(in: review(isUploading: true))
        #expect(third == nil)
        
        // The next one can be sent.
        let sent = sending.modeChanged(to: .default)
        #expect(sent == nil)
        #expect(!sending.isBusy)
    }
    
    @Test
    func afterAFailureItIsSentAgainOnlyByHand() {
        let sending = WitlyVoiceSending()
        _ = sending.send(in: review())
        _ = sending.modeChanged(to: review(isUploading: true))
        let failed = sending.modeChanged(to: review())
        #expect(failed == nil)
        #expect(!sending.isBusy)
        let again = sending.send(in: review())
        #expect(isSend(again))
    }
    
    /// The recording is gone, or it failed so fast that "uploading" never showed.
    @Test
    func aFailureThatNothingShowsOpensTheLock() async {
        let sending = WitlyVoiceSending()
        _ = sending.send(in: review())
        #expect(sending.isBusy)
        await sending.openIfNothingHappens(after: .milliseconds(1)) { review() }
        #expect(!sending.isBusy)
        let again = sending.send(in: review())
        #expect(isSend(again))
        
        // The same if it was sent by itself after the recording stopped.
        let stopping = WitlyVoiceSending()
        _ = stopping.send(in: recording)
        let sent = stopping.modeChanged(to: review())
        #expect(isSend(sent))
        #expect(stopping.isSent)
        await stopping.openIfNothingHappens(after: .milliseconds(1)) { review() }
        #expect(!stopping.isBusy)
    }
    
    @Test
    func theLockStaysWhileItIsBeingSent() async {
        let sending = WitlyVoiceSending()
        _ = sending.send(in: review())
        var looks = 0
        await sending.openIfNothingHappens(after: .milliseconds(1)) {
            looks += 1
            #expect(sending.isBusy)
            return review(isUploading: looks < 3)
        }
        #expect(looks == 3)
        #expect(!sending.isBusy)
        
        // While it still records there is nothing to open: stopping always ends in another mode.
        let waiting = WitlyVoiceSending()
        _ = waiting.send(in: recording)
        await waiting.openIfNothingHappens(after: .milliseconds(1)) { recording }
        #expect(waiting.isBusy)
    }
    
    @Test
    func nothingIsSentAfterTheBinOrAFailure() {
        let discarded = WitlyVoiceSending()
        _ = discarded.send(in: recording)
        guard case .voiceMessage(.deleteRecording) = discarded.discard() else {
            Issue.record("The recording should go")
            return
        }
        let afterBin = discarded.modeChanged(to: review())
        #expect(afterBin == nil)
        
        let failed = WitlyVoiceSending()
        _ = failed.send(in: recording)
        let afterFailure = failed.modeChanged(to: .default)
        #expect(afterFailure == nil)
        #expect(!failed.isBusy)
        let nextRecording = failed.modeChanged(to: review())
        #expect(nextRecording == nil)
    }
    
    @Test
    func theLeftEndOfTheWaveIsNotTheStateBeforePlaying() {
        #expect(WitlyVoiceReviewTrack.progress(at: -20, width: 200) > 0)
        #expect(WitlyVoiceReviewTrack.progress(at: 0, width: 200) > 0)
        #expect(WitlyVoiceReviewTrack.progress(at: 0, width: 200) < 0.01)
        #expect(WitlyVoiceReviewTrack.progress(at: 100, width: 200) == 0.5)
        #expect(WitlyVoiceReviewTrack.progress(at: 230, width: 200) == 1)
    }
    
    @Test(arguments: [true, false])
    func theCursorComesBackAfterTheBarIfItWasThere(hadCursor: Bool) {
        let composer = ComposerToolbarViewModel.mock(focused: hadCursor, message: "Typed before")
        composer.process(timelineAction: .setMode(mode: recording))
        // The bar takes the field out.
        composer.context.composerFocused = false
        composer.process(timelineAction: .setMode(mode: review()))
        composer.process(timelineAction: .setMode(mode: review(isUploading: true)))
        composer.process(timelineAction: .setMode(mode: .default))
        
        #expect(composer.state.witlyHasCursorAfterVoiceBar == hadCursor)
        #expect(composer.context.plainComposerText.string == "Typed before")
    }
    
    @Test
    func anEditNeedsTheCursorAfterTheBarAndACoveredPageDoesNot() {
        let composer = ComposerToolbarViewModel.mock()
        composer.process(timelineAction: .setMode(mode: recording))
        composer.process(timelineAction: .setMode(mode: .edit(originalEventOrTransactionID: .eventID("$edited"), type: .default)))
        #expect(composer.state.witlyHasCursorAfterVoiceBar)
        
        composer.process(timelineAction: .setMode(mode: recording))
        composer.process(timelineAction: .removeFocus)
        composer.process(timelineAction: .setMode(mode: .default))
        #expect(!composer.state.witlyHasCursorAfterVoiceBar)
    }
    
    @Test
    func theCursorGoesBackOnlyIntoTheSameText() {
        let before = WitlyCursorBeforeVoiceBar(text: "See you 👋 soon", range: .init(location: 7, length: 0))
        #expect(before.range(in: "See you 👋 soon") == .init(location: 7, length: 0))
        #expect(before.range(in: "A message that is edited") == nil)
        #expect(WitlyCursorBeforeVoiceBar(text: "ok", range: .init(location: 2, length: 1)).range(in: "ok") == nil)
    }
    
    /// As large as the real buttons and the real time are with this text size.
    private func realParts(_ textSize: DynamicTypeSize) -> [WitlyVoiceBarPart: CGSize] {
        func size(of view: some View) -> CGSize {
            UIHostingController(rootView: view.environment(\.dynamicTypeSize, textSize)).sizeThatFits(in: .init(width: 1000, height: 1000))
        }
        let button = size(of: WitlyVoiceButton(icon: \.delete, title: "", color: .black) { })
        return [.button: button, .bin: button, .send: button, .time: size(of: WitlyVoiceTime(seconds: 12))]
    }
    
    /// The widths are those that the bar has on iPhones of 320 to 440 points, and on one on its side.
    @Test(arguments: [DynamicTypeSize.large, .accessibility1, .accessibility2, .accessibility3, .accessibility4, .accessibility5],
          [296, 351, 366, 378, 416, 700] as [CGFloat])
    func everythingFitsWithTheRealMeasures(textSize: DynamicTypeSize, width: CGFloat) throws {
        let parts = realParts(textSize)
        let frames = WitlyVoiceBarLayout.frames(width: width, sizes: parts) { _ in 0 }
        let field = try #require(frames[.field])
        let wave = try #require(frames[.wave])
        let time = try #require(frames[.time])
        let bin = try #require(frames[.bin])
        let send = try #require(frames[.send])
        
        for frame in frames.values {
            #expect(frame.minX >= 0)
            #expect(frame.maxX <= width)
        }
        #expect(wave.width >= WitlyVoiceBarLayout.narrowestWave)
        #expect(wave.maxX <= field.maxX)
        #expect(min(bin.width, bin.height) >= 44)
        #expect(min(send.width, send.height) >= 44)
        #expect(time.minX >= bin.maxX)
        #expect(time.maxX <= send.minX)
        
        // The usual size and the two middle ones stay on one line, except on the smallest iPhone.
        if textSize <= .accessibility2, width > 320 {
            #expect(bin.minY < field.maxY)
        }
        if width == 700 {
            #expect(bin.minY < field.maxY)
        }
    }
    
    /// The largest text on an iPhone, about. Round numbers, for the place where one line becomes two.
    private let largeParts: [WitlyVoiceBarPart: CGSize] = [
        .button: .init(width: 52, height: 52), .time: .init(width: 122, height: 53),
        .bin: .init(width: 52, height: 52), .send: .init(width: 52, height: 52)
    ]
    
    @Test
    func theBarStacksOnceTheWaveWouldBeTooNarrow() throws {
        let one = WitlyVoiceBarLayout.frames(width: 377, sizes: largeParts) { _ in 0 }
        let wave = try #require(one[.wave])
        let time = try #require(one[.time])
        #expect(wave.width == 64)
        #expect(wave.maxX < time.minX)
        #expect(one[.bin]?.minX == 0)
        #expect(one[.send]?.maxX == 377)
        
        let two = WitlyVoiceBarLayout.frames(width: 376, sizes: largeParts) { _ in 0 }
        let field = try #require(two[.field])
        let wideWave = try #require(two[.wave])
        let bin = try #require(two[.bin])
        let send = try #require(two[.send])
        #expect(field.minX == 4)
        #expect(field.maxX == 372)
        #expect(bin.minX == 4)
        #expect(send.maxX == 372)
        #expect(two[.time]?.midX == 188)
        #expect(bin.minY >= field.maxY)
        #expect(send.minY >= field.maxY)
        #expect(wideWave.width > 64)
    }
    
    @Test(arguments: [300, 600] as [CGFloat])
    func theQuotedMessageStandsAboveTheWaveInTheField(width: CGFloat) throws {
        var askedWidth: CGFloat = 0
        let frames = WitlyVoiceBarLayout.frames(width: width, sizes: largeParts) { fieldWidth in
            askedWidth = fieldWidth
            return 80
        }
        let field = try #require(frames[.field])
        let reply = try #require(frames[.reply])
        let wave = try #require(frames[.wave])
        #expect(askedWidth == field.width)
        #expect(reply.width == field.width)
        #expect(reply.minY == field.minY)
        #expect(wave.minY >= reply.maxY)
        #expect(wave.maxY <= field.maxY)
    }
    
    @Test
    func theAnsweredMessageGetsTheRoomThereIs() {
        #expect(WitlyVoiceQuoteStyle(textSize: .large, isOnItsSide: false) == .box)
        #expect(WitlyVoiceQuoteStyle(textSize: .accessibility3, isOnItsSide: false) == .box)
        #expect(WitlyVoiceQuoteStyle(textSize: .accessibility4, isOnItsSide: false) == .wideBox)
        #expect(WitlyVoiceQuoteStyle(textSize: .accessibility5, isOnItsSide: false) == .wideBox)
        #expect(WitlyVoiceQuoteStyle(textSize: .xxxLarge, isOnItsSide: true) == .box)
        #expect(WitlyVoiceQuoteStyle(textSize: .accessibility1, isOnItsSide: true) == .line)
        #expect(WitlyVoiceQuoteStyle(textSize: .accessibility5, isOnItsSide: true) == .line)
    }
    
    /// 378 is what the bar has on an iPhone of 402 points, where this text size alone would leave it on one line.
    @Test
    func aQuoteInVeryLargeTextTakesTheWholeWidth() throws {
        let parts = realParts(.accessibility4)
        let alone = WitlyVoiceBarLayout.frames(width: 378, sizes: parts) { _ in 0 }
        let aloneBin = try #require(alone[.bin])
        let aloneField = try #require(alone[.field])
        #expect(aloneBin.minY < aloneField.maxY)
        
        let answering = WitlyVoiceBarLayout.frames(width: 378, sizes: parts, stacks: true) { _ in 80 }
        let field = try #require(answering[.field])
        let bin = try #require(answering[.bin])
        let send = try #require(answering[.send])
        #expect(field.width == 370)
        #expect(answering[.reply]?.width == 370)
        #expect(bin.minY >= field.maxY)
        #expect(send.minY >= field.maxY)
    }
    
    /// 165 is less than an iPhone on its side has above the keyboard. The bar keeps 12 below and 8 above.
    @Test(arguments: [DynamicTypeSize.accessibility1, .accessibility3, .accessibility5])
    func onItsSideTheQuoteIsOneLineAndTheBarFits(textSize: DynamicTypeSize) throws {
        func height(of text: String) -> CGFloat {
            let line = WitlyVoiceQuoteLine(name: "Priya", text: text) { }
            return UIHostingController(rootView: line.environment(\.dynamicTypeSize, textSize)).sizeThatFits(in: .init(width: 500, height: 1000)).height
        }
        let short = height(of: "ok")
        let long = height(of: String(repeating: "who is telling him\n", count: 20))
        #expect(short >= 44)
        #expect(abs(short - long) <= 1)
        
        let frames = WitlyVoiceBarLayout.frames(width: 640, sizes: realParts(textSize)) { _ in long }
        let bottom = try #require(frames.values.map(\.maxY).max())
        #expect(bottom + 12 + 8 <= 165)
    }
    
    @Test
    func theQuoteSaysWhatElementsSays() {
        #expect(WitlyVoiceQuoteLine.words(of: .message(.text(.init(body: "ok")))).plain == "ok")
        #expect(WitlyVoiceQuoteLine.words(of: .poll(question: "Pizza?")).plain == "Pizza?")
        #expect(WitlyVoiceQuoteLine.words(of: .redacted).plain == L10n.commonMessageRemoved)
        #expect(WitlyVoiceQuoteLine.words(of: .liveLocation).plain == L10n.commonSharedLiveLocation)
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
