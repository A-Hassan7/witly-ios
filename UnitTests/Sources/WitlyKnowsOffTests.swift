//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import os
import Testing

/// Switching Witly off in one chat. The stand-ins are those of `WitlyKnowsForgetTests`.
struct WitlyKnowsOffTests {
    let sam = "!sam:example.com"
    
    // MARK: - The calls
    
    @Test
    func theCallsAreThoseOfTheContract() async throws {
        let service = makeService()
        
        ForgetURLProtocol.answer = (200, #"{"chats":[{"room_id":"!b:x","since":"2026-12-28T18:00:00Z"},{"room_id":"!a:b","since":"2026-12-27T18:00:00Z"}]}"#)
        #expect(try await service.offChats() == ["!b:x", "!a:b"])
        #expect(ForgetURLProtocol.last == .init(method: "GET", path: "/context/off"))
        
        ForgetURLProtocol.answer = (200, #"{"code":"9b1e","things":12,"media":{"photo":3},"about_you":1,"ask_answers":2}"#)
        let check = try await service.offCheck(roomID: "!a:b")
        #expect(check == .init(code: "9b1e", things: 12, media: ["photo": 3], aboutYou: 1, askAnswers: 2))
        #expect(ForgetURLProtocol.last == .init(method: "POST", path: "/context/off/check", body: ["room_id": "!a:b"]))
        
        ForgetURLProtocol.answer = (204, "")
        try await service.turnOff(roomID: "!a:b", code: "9b1e")
        #expect(ForgetURLProtocol.last == .init(method: "POST", path: "/context/off", body: ["room_id": "!a:b", "code": "9b1e"]))
        try await service.turnOn(roomID: "!a:b")
        #expect(ForgetURLProtocol.last == .init(method: "POST", path: "/context/on", body: ["room_id": "!a:b"]))
    }
    
    // MARK: - Switching off
    
    @Test
    func theConfirmedCodeSwitchesOffAndWhatIsHeldIsLoadedAgain() async {
        let service = ForgetService()
        let history = ForgetHistoryService()
        let assistant = makeAssistant(service, history: history)
        let loader = assistant.knows.loader
        let conversation = assistant.conversation(for: .room(id: sam))
        conversation.open(id: "1", roomID: sam, entries: [.init(type: "question", text: "When does Sam land?")])
        let model = loader.turnOffModel(roomID: sam)
        
        await model.check()
        #expect(model.phase == .ready(.sample))
        #expect(model.subtitle == "Sam · WhatsApp")
        await model.forget()
        
        #expect(model.outcome == .turnedOff)
        #expect(loader.chatsOff.isOff(sam))
        #expect(service.calls == [.offCheck, .turnOff(code: "1"), .summary, .offChats])
        #expect(history.listed == 1)
        #expect(conversation.isEmpty)
    }
    
    @Test
    func onlyAChangedAnswerChecksAgain() async {
        let newer = WitlyForgetCheck(code: "2", things: 3)
        let changed = ForgetService(checks: [.success(.sample), .success(newer)], forgets: [409])
        let model = makeModel(changed)
        await model.check()
        await model.forget()
        #expect(model.phase == .ready(newer))
        
        let tooMany = makeModel(ForgetService(forgets: [4090]))
        await tooMany.check()
        await tooMany.forget()
        #expect(tooMany.phase == .failed(.nothingDone, confirmed: .sample))
    }
    
    @Test
    func aBusyBackendIsAskedAgainAndA404IsAFailure() async {
        let busy = makeModel(ForgetService(checks: [.failure(.status(429))], forgets: [429]))
        await busy.check()
        await busy.forget()
        #expect(busy.outcome == .turnedOff)
        
        let missing = makeModel(ForgetService(checks: [.failure(.status(404))]))
        await missing.check()
        #expect(missing.phase == .failed(.nothingDone, confirmed: nil))
        #expect(missing.outcome == nil)
    }
    
    @Test(arguments: [-1, 502, URLError.Code.networkConnectionLost.rawValue])
    func aSwitchOffWithNoAnswerMayHaveHappened(status: Int) async {
        let service = ForgetService(forgets: [status])
        // Held, as the model doesn't keep it.
        let loader = makeLoader(service)
        let model = loader.turnOffModel(roomID: sam, retryDelay: .zero)
        await model.check()
        
        await model.forget()
        #expect(model.phase == .failed(.unconfirmed, confirmed: .sample))
        #expect(service.calls.last == .offChats)
        
        await model.tryAgain()
        #expect(model.outcome == .turnedOff)
    }
    
    @Test
    func offlineNothingIsSent() async {
        let model = makeModel(ForgetService(forgets: [URLError.Code.notConnectedToInternet.rawValue]))
        await model.check()
        await model.forget()
        #expect(model.phase == .failed(.offline, confirmed: .sample))
    }
    
    // MARK: - Switching on
    
    @Test
    func switchingOnNeedsNoCheck() async {
        let service = ForgetService()
        let chatSwitch = makeSwitch(service)
        #expect(!chatSwitch.isOn)
        
        await chatSwitch.turnOn()
        
        #expect(chatSwitch.isOn)
        #expect(chatSwitch.check == nil)
        #expect(chatSwitch.problem == nil)
        #expect(service.calls == [.turnOn])
    }
    
    @Test(arguments: [(503, WitlyKnowsForgetModel.Failure.nothingDone), (URLError.Code.notConnectedToInternet.rawValue, .offline)])
    func itSaysWhyItCouldNotBeSwitchedOn(status: Int, problem: WitlyKnowsForgetModel.Failure) async {
        let service = ForgetService()
        let chatSwitch = makeSwitch(service)
        service.turnOns = [status]
        
        await chatSwitch.turnOn()
        
        #expect(chatSwitch.problem == problem)
        #expect(!chatSwitch.isOn)
    }
    
    @Test
    func withNoAnswerTheBackendsListDecides() async {
        let service = ForgetService()
        let chatSwitch = makeSwitch(service)
        service.turnOns = [-1, -1, -1]
        
        await chatSwitch.turnOn()
        #expect(chatSwitch.problem == nil)
        #expect(!chatSwitch.isOn)
        
        // It did happen.
        service.off = []
        await chatSwitch.turnOn()
        #expect(chatSwitch.problem == nil)
        #expect(chatSwitch.isOn)
        
        service.isBroken = true
        await chatSwitch.turnOn()
        #expect(chatSwitch.problem == .unconfirmed)
    }
    
    // MARK: - The list
    
    @Test
    func theLastAnswerIsKeptForOffline() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = ForgetService()
        service.off = [sam]
        await WitlyChatsOff(service: service, userID: "@me:x", defaults: defaults).load()
        service.isBroken = true
        
        let later = WitlyChatsOff(service: service, userID: "@me:x", defaults: defaults)
        #expect(later.isOff(sam))
        #expect(await !later.load())
        #expect(later.isOff(sam))
        #expect(!WitlyChatsOff(service: service, userID: "@other:x", defaults: defaults).isOff(sam))
    }
    
    @Test
    func aSwitchWhileTheListLoadsIsNotUndone() async {
        let service = ForgetService()
        let chatsOff = WitlyChatsOff(service: service)
        service.whileListing { [sam] in
            await MainActor.run {
                service.off = [sam]
                chatsOff.changed(sam, isOff: true)
            }
        }
        
        await chatsOff.load()
        
        #expect(chatsOff.roomIDs == [sam])
    }
    
    // MARK: - While it is off
    
    @Test
    func aChatThatIsOffIsListedApartAndItsPageHoldsNothingOfWitlys() async {
        let service = ForgetService()
        let loader = makeLoader(service)
        let page = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: loader)
        let list = WitlyKnowsListModel(loader: loader)
        await page.load()
        await list.load()
        #expect(list.entries.contains { $0.id == sam })
        #expect(!page.card.lines.isEmpty)
        
        service.off = [sam]
        await loader.chatsOff.load()
        await page.offChanged()
        
        #expect(page.isOff)
        #expect(page.card.lines.isEmpty)
        #expect(page.card.words == "Old friend")
        #expect(!list.entries.contains { $0.id == sam })
        #expect(list.offChats.map(\.id) == [sam])
    }
    
    @Test
    func ownWordsAreUnusedOnlyWhileWitlyIsOff() async {
        let service = ForgetService()
        let loader = makeLoader(service)
        let page = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: loader)
        await page.load()
        #expect(page.card.words == "Old friend")
        #expect(!page.hasUnusedWords)
        
        loader.chatsOff.changed(sam, isOff: true)
        #expect(page.hasUnusedWords)
        
        loader.chatsOff.changed(sam, isOff: false)
        #expect(!page.hasUnusedWords)
    }
    
    /// "Describe …" stands there then, and there is nothing to say about words.
    @Test
    func withoutOwnWordsNoneAreUnused() async {
        let loader = WitlyKnowsLoader(service: WitlyPreviewContextService(), directory: WitlyPreviewKnowsDirectory.samples)
        loader.chatsOff.changed(sam, isOff: true)
        let page = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: loader)
        await page.load()
        
        #expect(page.isOff)
        #expect(page.state.value != nil)
        #expect(!page.hasUnusedWords)
    }
    
    @Test
    func theBoxForOwnWordsSaysThatWitlyIsOff() {
        let loader = makeLoader(ForgetService())
        let look = WitlyKnowsLook(isNew: true)
        let words = WitlyKnowsEditor(note: .words(about: .chat(roomID: sam)), saved: "Old friend", loader: loader)
        let empty = WitlyKnowsEditor(note: .words(about: .chat(roomID: sam)), saved: "", loader: loader)
        let aboutMe = WitlyKnowsEditor(note: .words(about: .you), saved: "", loader: loader)
        #expect(look.footer(for: words) == "Up to 2,000 characters. Your words take priority.")
        
        loader.chatsOff.changed(sam, isOff: true)
        #expect(look.footer(for: words) == "Up to 2,000 characters. Witly is off in this chat.")
        #expect(look.footer(for: empty) == look.footer(for: words))
        #expect(look.footer(for: aboutMe) == "Up to 2,000 characters. Used by Ask Witly only.")
        
        loader.chatsOff.changed(sam, isOff: false)
        #expect(look.footer(for: words) == "Up to 2,000 characters. Your words take priority.")
    }
    
    /// Not even from a server that still has one: what Witly learned, such as who someone is to the user, must not show.
    @Test
    func theBriefOfAChatThatIsOffIsNeverAskedFor() async throws {
        let service = ForgetService()
        let loader = makeLoader(service)
        let page = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: loader)
        loader.chatsOff.changed(sam, isOff: true)
        
        await page.load()
        _ = try await loader.newestDate(in: sam)
        _ = try await loader.trace(of: .answer(roomID: sam, otherRoomIDs: []))
        
        #expect(page.state.value != nil)
        #expect(!service.calls.contains(.brief))
    }
    
    @Test
    func noSuggestionsAreAskedForWhereItIsOff() {
        let viewModel = makeSuggestions(makeAssistant(ForgetService(), history: ForgetHistoryService()))
        viewModel.assistant.knows.loader.chatsOff.changed(sam, isOff: true)
        
        viewModel.generate()
        
        #expect(viewModel.state.phase == .idle)
    }
    
    @Test(.timeLimit(.minutes(1)))
    func aRefusalBecauseItIsOffIsNotAFailure() async throws {
        let service = ForgetService()
        service.off = [sam]
        let viewModel = makeSuggestions(makeAssistant(service, history: ForgetHistoryService()))
        ForgetURLProtocol.answer = (409, #"{"detail":{"code":"witly_off","message":"Witly is off in this chat"}}"#)
        
        viewModel.generate()
        while !viewModel.isOff {
            try await Task.sleep(for: .milliseconds(10))
        }
        
        #expect(viewModel.state.phase == .idle)
    }
    
    @Test
    func aRefusedDraftIsShownAsOff() async {
        let service = ForgetService()
        service.off = [sam]
        let loader = makeLoader(service)
        let editor = WitlyKnowsEditor(note: .words(about: .chat(roomID: sam)), saved: "", loader: loader)
        #expect(editor.canGenerate)
        
        await editor.generate()
        
        #expect(editor.draftProblem == .off)
        #expect(WitlyKnowsLook(isNew: true).problemToShow(in: editor) == nil, "The line under the box says it.")
        #expect(!editor.canGenerate)
        #expect(loader.chatsOff.isOff(sam))
    }
    
    @Test
    func theMessageMenuOffersNothingOfWitlysWhereItIsOff() throws {
        let item = try #require(TimelineFixtures.singleMessageChunk.first as? EventBasedTimelineItemProtocol)
        func actions(isOff: Bool) -> [TimelineItemMenuAction] {
            TimelineItemMenuActionProvider(timelineItem: item, canCurrentUserSendMessage: true, canCurrentUserRedactSelf: true,
                                           canCurrentUserRedactOthers: false, canCurrentUserPin: true, pinnedEventIDs: [],
                                           isViewSourceEnabled: true, areThreadsEnabled: true, isMultiSelectEnabled: false, timelineKind: .live,
                                           emojiProvider: EmojiProvider(appSettings: .volatile()), witlyIsOff: isOff)
                .makeActions()?.actions ?? []
        }
        
        #expect(actions(isOff: false).contains(.suggestReply))
        #expect(!actions(isOff: true).contains(.suggestReply))
    }
    
    // MARK: - Helpers
    
    private func makeLoader(_ service: ForgetService) -> WitlyKnowsLoader {
        WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
    }
    
    private func makeModel(_ service: ForgetService) -> WitlyKnowsForgetModel {
        makeLoader(service).turnOffModel(roomID: sam, retryDelay: .zero)
    }
    
    /// Of a chat that is off.
    private func makeSwitch(_ service: ForgetService) -> WitlyChatSwitch {
        service.off = [sam]
        let loader = makeLoader(service)
        loader.chatsOff.changed(sam, isOff: true)
        return .init(roomID: sam, loader: loader)
    }
    
    private func makeAssistant(_ service: ForgetService, history: ForgetHistoryService) -> WitlyAssistant {
        let lock = WitlyKnows.preview().lock
        return WitlyAssistant(askService: WitlyPreviewAskService(events: [], error: nil), creationService: WitlyPreviewCreationService(),
                              historyService: history, loadCredits: { throw CancellationError() }, sources: WitlyPreviewSourceLoader(),
                              knows: WitlyKnows(lock: lock, loader: makeLoader(service)))
    }
    
    private func makeSuggestions(_ assistant: WitlyAssistant) -> WitlyRoomSuggestionsViewModel {
        .init(roomID: sam, timelineController: TimelineControllerMock(.init()), apiClient: makeAPIClient(),
              styleControlsStore: WitlyStyleControlsStore(), assistant: assistant)
    }
    
    private func makeAPIClient() -> AGChatAPIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ForgetURLProtocol.self]
        return AGChatAPIClient(session: WitlySession(authService: SupabaseAuthService(), persistence: ForgetSignedIn()),
                               urlSession: URLSession(configuration: configuration))
    }
    
    private func makeService() -> WitlyContextService {
        WitlyContextService(apiClient: makeAPIClient())
    }
}
