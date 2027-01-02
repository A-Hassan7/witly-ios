//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import SwiftUI
import Testing

/// Saving the photo of a message from its menu. Every person and message is invented.
struct WitlyMediaSaverTests {
    private let mediaProvider = MediaProviderMock(.init())
    private let indicators = UserIndicatorControllerMock()
    
    private var titles: [String] {
        indicators.submitIndicatorDelayReceivedInvocations.map(\.indicator.title)
    }
    
    // MARK: - Saving
    
    @Test("The whole photo goes to the photo library, and the app says so")
    func saves() async {
        let library = PhotoLibraryManagerMock(.init())
        let outcome = await saver(library).savePhoto(of: photo(), from: mediaProvider, scanner: nil)
        #expect(outcome == .saved)
        #expect(library.addResourceAtReceivedArguments?.type == .photo)
        #expect(mediaProvider.loadFileFromSourceFilenameReceivedArguments?.filename == "IMG_0042.jpg")
        #expect(titles == [L10n.commonLoading, L10n.commonFileSaved])
        #expect(indicators.submitIndicatorDelayReceivedInvocations.first?.delay == .seconds(1), "Loading shows only if it takes a while")
    }
    
    @Test("Without access nothing says that it was saved, and Loading goes")
    func noAccess() async {
        let outcome = await saver(PhotoLibraryManagerMock(.init(authorizationDenied: true))).savePhoto(of: photo(), from: mediaProvider, scanner: nil)
        #expect(outcome == .noAccess)
        #expect(titles == [L10n.commonLoading])
        #expect(indicators.retractIndicatorWithIdCalled)
    }
    
    @Test("A photo that doesn't load isn't saved, and the app says so")
    func doesNotLoad() async {
        mediaProvider.loadFileFromSourceFilenameClosure = { _, _ in .failure(.failedRetrievingFile) }
        let library = PhotoLibraryManagerMock(.init())
        #expect(await saver(library).savePhoto(of: photo(), from: mediaProvider, scanner: nil) == .failed)
        #expect(!library.addResourceAtCalled)
        #expect(titles.last == L10n.errorUnknown)
    }
    
    @Test("What the content scanner doesn't call safe isn't even loaded", arguments: [true, false])
    func scanner(isSafe: Bool) async {
        let library = PhotoLibraryManagerMock(.init())
        let outcome = await saver(library).savePhoto(of: photo(), from: mediaProvider, scanner: ContentScannerServiceMock(.init(scanResult: isSafe)))
        #expect(outcome == (isSafe ? .saved : .failed))
        #expect(mediaProvider.loadFileFromSourceFilenameCalled == isSafe)
        #expect(library.addResourceAtCalled == isSafe)
    }
    
    // MARK: - From the menu
    
    @Test("A photo has Save where words have Copy, and its caption is copied behind More", arguments: [nil, "the view"])
    func card(caption: String?) throws {
        let item = photo(caption: caption)
        let plan = try WitlyHeldMessagePlan(actions: #require(actions(for: item)), item: item, canEdit: true, canDelete: true, hasPopular: false)
        #expect(plan.rows == [.reply(isThread: false), .downloadMedia, .forward(itemID: item.id)])
        #expect(plan.more.contains(.copyCaption) == (caption != nil))
        #expect(WitlyMessageMenuEntry(.downloadMedia, item: item).title == L10n.actionSave)
    }
    
    @Test("Only a photo that was sent has Save, and only with the new menu")
    func isOffered() {
        let words = TextRoomTimelineItem(id: .randomEvent, timestamp: .mock, isOutgoing: false, isEditable: false, canBeRepliedTo: true,
                                         sender: .init(id: "@priya:example.com"), content: .init(body: "look at this"))
        let unsent = photo(id: .event(uniqueID: .init("photo"), eventOrTransactionID: .transactionID("photo")))
        #expect(actions(for: photo())?.actions.contains(.downloadMedia) == true)
        #expect(actions(for: photo(), savesPhotos: false)?.actions.contains(.downloadMedia) == false)
        #expect(actions(for: words)?.actions.contains(.downloadMedia) == false)
        #expect(actions(for: unsent)?.actions.contains(.downloadMedia) != true)
    }
    
    @Test("Save in the menu saves, and asks for access only when it is missing", arguments: [false, true])
    func menu(isDenied: Bool) async throws {
        let item = photo()
        let library = PhotoLibraryManagerMock(.init(authorizationDenied: isDenied))
        let handler = handler(for: item)
        handler.witlyPhotoLibrary = library
        var asks = false
        let cancellable = handler.actions.sink { action in
            if case .witlyPhotoAccessNeeded = action {
                asks = true
            }
        }
        defer { cancellable.cancel() }
        
        handler.handleTimelineItemMenuAction(.downloadMedia, itemID: item.id)
        
        try await waitUntil { isDenied ? asks : titles.last == L10n.commonFileSaved }
        #expect(library.addResourceAtCallsCount == 1)
        #expect(asks == isDenied)
    }
    
    @Test("The question for access leads to the settings, and Cancel does nothing")
    func question() {
        var hasOpened = false
        let question = AlertInfo<Int>.witlyPhotoAccess(id: 1) { hasOpened = true }
        #expect(question.title == L10n.dialogPermissionPhotoLibraryTitleIos(InfoPlistReader.main.bundleDisplayName))
        #expect(question.secondaryButton?.role == .cancel)
        #expect(question.secondaryButton?.action == nil)
        question.primaryButton.action?()
        #expect(hasOpened)
    }
    
    // MARK: - Helpers
    
    private func saver(_ library: PhotoLibraryManagerMock) -> WitlyMediaSaver {
        .init(photoLibrary: library, userIndicatorController: indicators)
    }
    
    private func photo(id: TimelineItemIdentifier = .event(uniqueID: .init("photo"), eventOrTransactionID: .eventID("$photo")), caption: String? = nil) -> ImageRoomTimelineItem {
        guard let source = try? MediaSourceProxy(url: .mockMXCImage, mimeType: "image/jpeg") else { fatalError("Not the address of a picture") }
        return .init(id: id, timestamp: .mock, isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: .init(id: "@priya:example.com"),
                     content: .init(filename: "IMG_0042.jpg", caption: caption, source: source, imageInfo: .mockImage(withThumbnail: false)))
    }
    
    private func actions(for item: EventBasedTimelineItemProtocol, savesPhotos: Bool = true) -> TimelineItemMenuActions? {
        TimelineItemMenuActionProvider(timelineItem: item, canCurrentUserSendMessage: true, canCurrentUserRedactSelf: true,
                                       canCurrentUserRedactOthers: false, canCurrentUserPin: true, pinnedEventIDs: [],
                                       isViewSourceEnabled: false, areThreadsEnabled: false, timelineKind: .live,
                                       emojiProvider: EmojiProvider(userSettings: .mock()), witlySavesPhotos: savesPhotos)
            .makeActions()
    }
    
    private func handler(for item: ImageRoomTimelineItem) -> TimelineInteractionHandler {
        let userSession = UserSessionMock(.init())
        let voiceMessageRecorder = VoiceMessageRecorderMock()
        voiceMessageRecorder.isRecording = false
        return .init(roomProxy: JoinedRoomProxyMock(.init()),
                     timelineController: TimelineControllerMock(.init(timelineItems: [item])),
                     userSession: userSession,
                     mediaPlayerProvider: MediaPlayerProviderMock(),
                     voiceMessageRecorder: voiceMessageRecorder,
                     userIndicatorController: indicators,
                     appMediator: AppMediatorMock(.init()),
                     analyticsService: AnalyticsServiceMock(.init()),
                     emojiProvider: EmojiProvider(userSettings: .mock()),
                     linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                     timelineControllerFactory: TimelineControllerFactoryMock(.init()))
    }
}
