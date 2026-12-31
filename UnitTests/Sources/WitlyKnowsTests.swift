//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import os
import SwiftUI
import Testing

@MainActor
struct WitlyKnowsTests {
    private let center = NotificationCenter()
    private let sam = "!sam:example.com"
    
    // MARK: - Service
    
    @Test
    func notesDecodeAndUnknownKindsAreLeftOut() async throws {
        KnowsURLProtocol.responses = ["/context/notes": (200, #"""
        {"notes":[{"kind":"chat","room_id":"!a:b","text":"Old friend"},{"kind":"about_me","room_id":null,"text":"Nurse"},{"kind":"song","room_id":null,"text":"La"}]}
        """#)]
        
        let notes = try await makeService().notes()
        
        #expect(notes == [.init(kind: .chat, roomID: "!a:b", text: "Old friend"), .init(kind: .aboutMe, text: "Nurse")])
    }
    
    @Test
    func aBriefDecodesWithItsSources() async throws {
        KnowsURLProtocol.responses = ["/context/brief": (200, #"""
        {"room_id":"!a:b","written_at":"2026-12-01T10:00:00Z","brief":{"is_group":false,"sections":{"tone":[{"text":"Jokes a lot","basis":"inferred","sources":["$1"],"last_seen":5000,"title":"Warm, quick","date":"2026-12-20"},{"text":"Old","basis":"stated","sources":[],"last_seen":null,"title":null,"date":null},{"text":"Odd","basis":"stated","sources":[],"last_seen":null,"title":"","date":"2026-02-31"}]}}}
        """#)]
        
        let brief = try await makeService().brief(roomID: "!a:b")
        
        let day = try #require(DateComponents(calendar: .init(identifier: .gregorian), year: 2026, month: 12, day: 20).date)
        // Without a title or a date, as in notes from before there were any, or with ones that make no sense.
        #expect(brief.sections == ["tone": [.init(title: "Warm, quick", text: "Jokes a lot", date: day, isGuess: true,
                                                  sources: [.init(roomID: "!a:b", eventID: "$1")], lastSeen: Date(timeIntervalSince1970: 5)),
            .init(text: "Old"), .init(text: "Odd")]])
        #expect(KnowsURLProtocol.requests.last?.url?.query()?.hasPrefix("room_id=") == true)
    }
    
    @Test
    func theSummaryDecodesWithTheChatOfEachSource() async throws {
        KnowsURLProtocol.responses = ["/context/summary": (200, #"""
        {"summary":{"sections":{"about":[{"text":"Nurse","basis":"stated","sources":[["!a:b","$1"]],"last_seen":null}]}}}
        """#)]
        
        let summary = try await makeService().summary()
        
        #expect(summary.sections == ["about": [.init(text: "Nurse", sources: [.init(roomID: "!a:b", eventID: "$1")])]])
    }
    
    @Test
    func nothingKnownIsEmptyAndOtherFailuresThrow() async throws {
        KnowsURLProtocol.responses = ["/context/brief": (404, "{}"), "/context/summary": (500, "{}")]
        let service = makeService()
        
        #expect(try await service.brief(roomID: "!a:b") == .init())
        await #expect(throws: AGChatAPIError.self) { try await service.summary() }
    }
    
    @Test
    func savingReplacesOneNote() async throws {
        KnowsURLProtocol.responses = ["/context/notes": (204, "")]
        
        try await makeService().save(.init(kind: .chat, roomID: "!a:b", text: "Old friend"))
        
        #expect(KnowsURLProtocol.requests.last?.httpMethod == "PUT")
    }
    
    @Test
    func aDraftIsAskedForLikeANote() async throws {
        KnowsURLProtocol.responses = ["/context/describe": (200, #"{"text":"A close friend."}"#)]
        #expect(try await makeService().describe(.chat, roomID: "!a:b") == "A close friend.")
        #expect(KnowsURLProtocol.requests.last?.httpMethod == "POST")
        
        KnowsURLProtocol.responses = ["/context/describe": (409, #"{"detail":"not_enough_known"}"#)]
        let error = await #expect(throws: AGChatAPIError.self) { try await makeService().describe(.aboutMe, roomID: nil) }
        #expect(error?.status == 409)
    }
    
    // MARK: - Lock
    
    @Test
    func thePadlockLooksAroundOnlyWhileItChecks() async {
        let service = makeAppLock(.verified)
        let lock = WitlyKnowsLock(appLockService: service, notificationCenter: center)
        var wasChecking = false
        service.verifyDeviceOwnerReasonClosure = { _ in
            wasChecking = lock.isChecking
            return .verified
        }
        #expect(!lock.isChecking)
        
        _ = await lock.check()
        #expect(wasChecking)
        #expect(!lock.isChecking)
        #expect(lock.isOpen)
    }
    
    @Test
    func theLockOpensForTheDeviceOwner() async {
        let lock = makeLock(.verified)
        #expect(lock.isCovered)
        
        #expect(await lock.check() == .passed)
        #expect(!lock.isCovered)
    }
    
    @Test
    func anOpenLockDoesNotAskAgain() async {
        let service = makeAppLock(.verified)
        let lock = WitlyKnowsLock(appLockService: service, notificationCenter: center)
        
        _ = await lock.check()
        #expect(await lock.check() == .passed)
        #expect(service.verifyDeviceOwnerReasonCallsCount == 1)
        #expect(service.verifyDeviceOwnerReasonReceivedReason == "See what Witly knows")
    }
    
    @Test(arguments: [AppLockDeviceOwnerResult.unverified, .cancelled, .error])
    func aFailedCheckKeepsItClosedAndSaysSo(result: AppLockDeviceOwnerResult) async {
        let lock = makeLock(result)
        var events = [WitlyKnowsLock.Event]()
        let cancellable = lock.events.sink { events.append($0) }
        defer { cancellable.cancel() }
        
        #expect(await lock.check() == .refused)
        #expect(!lock.isOpen)
        #expect(events == [.refused])
        #expect(lock.canAskAgain)
    }
    
    @Test("The cover offers to ask again only once the iPhone's question is gone")
    func unlockWaitsForTheQuestionToGo() async {
        let service = makeAppLock(.cancelled)
        let lock = WitlyKnowsLock(appLockService: service, notificationCenter: center)
        #expect(!lock.canAskAgain, "Nobody was asked yet")
        
        var couldAskAgain = false
        service.verifyDeviceOwnerReasonClosure = { [center] _ in
            center.post(name: UIApplication.willResignActiveNotification, object: nil)
            couldAskAgain = lock.canAskAgain
            return .cancelled
        }
        _ = await lock.check()
        #expect(!couldAskAgain)
        #expect(!lock.canAskAgain, "Face ID is still in front")
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        #expect(lock.canAskAgain)
        
        // While it asks again there is no button either.
        await lock.askAgain()
        #expect(!couldAskAgain)
        #expect(service.verifyDeviceOwnerReasonCallsCount == 2)
        
        lock.startOver()
        #expect(!lock.canAskAgain, "Another page asks by itself")
    }
    
    @Test
    func unlockOpensIt() async {
        let service = makeAppLock(.cancelled)
        let lock = WitlyKnowsLock(appLockService: service, notificationCenter: center)
        _ = await lock.check()
        
        service.verifyDeviceOwnerReasonReturnValue = .verified
        await lock.askAgain()
        #expect(lock.isOpen)
        #expect(!lock.isCovered)
        #expect(!lock.canAskAgain)
    }
    
    /// The passcode was turned off meanwhile. Opening the page again asks for the PIN, or to set one.
    @Test(arguments: [AppLockDeviceOwnerResult.appLockPINRequired, .unavailable])
    func unlockWithoutAPasscodeClosesTheScreens(result: AppLockDeviceOwnerResult) async {
        let service = makeAppLock(.cancelled)
        let lock = WitlyKnowsLock(appLockService: service, notificationCenter: center)
        _ = await lock.check()
        var events = [WitlyKnowsLock.Event]()
        let cancellable = lock.events.sink { events.append($0) }
        defer { cancellable.cancel() }
        
        service.verifyDeviceOwnerReasonReturnValue = result
        await lock.askAgain()
        #expect(events == [.closeScreens])
        #expect(!lock.isOpen)
    }
    
    @Test
    func withoutAPasscodeItNeedsThePINOrASetup() async {
        let withPIN = makeLock(.appLockPINRequired)
        #expect(await withPIN.check() == .needsPIN)
        #expect(!withPIN.isOpen)
        
        let withoutPIN = makeLock(.unavailable)
        #expect(await withoutPIN.check() == .needsSetup)
        #expect(!withoutPIN.isOpen)
    }
    
    @Test
    func unlockingTheAppCounts() async {
        let isUnlocked = CurrentValueSubject<Bool, Never>(false)
        let service = makeAppLock(.cancelled)
        service.witlyIsUnlockedPublisher = isUnlocked.asCurrentValuePublisher()
        let lock = WitlyKnowsLock(appLockService: service, notificationCenter: center)
        #expect(!lock.isOpen)
        
        isUnlocked.send(true)
        #expect(await lock.check() == .passed)
        #expect(service.verifyDeviceOwnerReasonCallsCount == 0)
    }
    
    @Test
    func theAppSwitcherCoversItAndTheBackgroundClosesIt() {
        let lock = makeLock(.verified)
        var closed = 0
        lock.onClose = { closed += 1 }
        lock.open()
        
        // As when Face ID or the app switcher is in front.
        center.post(name: UIApplication.willResignActiveNotification, object: nil)
        #expect(lock.isCovered)
        #expect(lock.isOpen)
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        #expect(!lock.isCovered)
        
        leaveAndReturn()
        #expect(!lock.isOpen)
        #expect(closed == 1)
    }
    
    @Test
    func comingBackAsksAgainWhileAScreenIsShown() async throws {
        let lock = makeLock(.verified)
        lock.open()
        lock.screenAppeared()
        
        leaveAndReturn()
        #expect(lock.isCovered)
        try await waitUntil { lock.isOpen }
    }
    
    @Test
    func comingBackWithoutPassingKeepsTheCover() async throws {
        let lock = makeLock(.cancelled)
        var isClosing = false
        let cancellable = lock.events.sink { event in
            if event == .closeScreens {
                isClosing = true
            }
        }
        defer { cancellable.cancel() }
        lock.open()
        lock.screenAppeared()
        
        leaveAndReturn()
        #expect(!lock.canAskAgain, "It asks by itself first")
        try await waitUntil { lock.canAskAgain }
        #expect(lock.isCovered)
        #expect(!isClosing)
    }
    
    /// Back stays above the cover, and "Save changes?" can open from it.
    @Test
    func nothingIsSavedWhileTheLockIsClosed() {
        let lock = makeLock(.cancelled)
        lock.open()
        let editor = WitlyKnowsEditor(note: .init(kind: .instructions), saved: "Keep it short", loader: makeLoader())
        #expect(!editor.canSave(behind: lock), "Nothing has changed")
        editor.text = "Keep it long"
        #expect(editor.canSave(behind: lock))
        
        leaveAndReturn()
        #expect(!editor.canSave(behind: lock))
        #expect(editor.hasChanges, "What was typed is still there")
        lock.open()
        #expect(editor.canSave(behind: lock))
    }
    
    @Test
    func theAppsOwnLockAsksInstead() async throws {
        let service = makeAppLock(.verified)
        service.isEnabled = true
        service.computeNeedsUnlockDidBecomeActiveAtReturnValue = true
        let lock = WitlyKnowsLock(appLockService: service, notificationCenter: center)
        lock.open()
        lock.screenAppeared()
        
        leaveAndReturn()
        try await Task.sleep(for: .milliseconds(50))
        #expect(service.verifyDeviceOwnerReasonCallsCount == 0)
        #expect(lock.isCovered)
    }
    
    // MARK: - Loading
    
    @Test
    func aPageHasTheUsersTextAndWitlysLinesByTopic() async throws {
        let card = try await makeLoader().card(for: .chat(roomID: sam))
        
        #expect(card.words == "My oldest friend, we met at school\nHates phone calls")
        #expect(card.rules.isEmpty)
        #expect(card.topics.map(\.kind) == [.relationship, .talk, .jokes, .happened, .me])
        #expect(card.lines.count == 12)
        #expect(Set(card.lines.map(\.id)).count == card.lines.count)
    }
    
    @Test
    func theUsersPageHasTheirRules() async throws {
        let card = try await makeLoader().card(for: .you)
        
        #expect(card.words == "I'm a nurse, I work nights every other week")
        #expect(card.rules == "Never agree to plans before asking me\nKeep it short")
        #expect(card.topics.map(\.kind) == [.me, .people, .talk, .happened])
    }
    
    @Test
    func theListHasOnlyChatsWithSomethingToShow() async throws {
        let overview = try await makeLoader().overview()
        
        #expect(overview.knowsYou)
        #expect(overview.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya", "Mum", "Jo"])
    }
    
    @Test
    func chatsThatFailAreLeftOut() async throws {
        var service = WitlyPreviewContextService.samples
        // Neither a failing chat nor a lost connection takes the others along.
        service.brokenBriefs = ["!priya:example.com": AGChatAPIError(status: 500, detail: ""), "!mum:example.com": URLError(.networkConnectionLost)]
        let loader = makeLoader(service)
        #expect(try await loader.overview().entries.map(\.chat.name) == ["Sam", "Friday football", "Jo"])
        // The same when only those are left to load.
        #expect(try await loader.overview().entries.map(\.chat.name) == ["Sam", "Friday football", "Jo"])
    }
    
    @Test
    func theListFailsOnlyWhenNothingCouldBeLoaded() async throws {
        var service = WitlyPreviewContextService.samples
        service.notes = []
        service.brokenBriefs = .init(uniqueKeysWithValues: WitlyPreviewKnowsDirectory.samples.chats.map { ($0.id, AGChatAPIError(status: 500, detail: "")) })
        await #expect(throws: AGChatAPIError.self) { try await makeLoader(service).overview() }
        
        // What the user wrote themselves is still something.
        service.notes = WitlyPreviewContextService.samples.notes
        #expect(try await makeLoader(service).overview().entries.map(\.chat.name) == ["Sam", "Friday football"])
    }
    
    @Test
    func aGroupListsThoseWithACardFirst() async throws {
        let people = try await makeLoader().people(in: "!football:example.com")
        
        #expect(people.talkMost.map(\.chat.name) == ["Sam", "Priya"])
        #expect(people.alsoHere.map(\.chat.name) == ["Jo"])
        #expect(people.others == ["Ife", "Lena", "Marcus", "Tom"])
    }
    
    // MARK: - Screens
    
    @Test
    func theListShowsAFewAndThenAll() async {
        let model = WitlyKnowsListModel(loader: makeLoader())
        guard case .loading = model.state else { Issue.record("Not loading"); return }
        await model.load()
        
        #expect(model.entries.count == 4)
        #expect(model.seeAllCount == 5)
        model.showsAll = true
        #expect(model.entries.count == 5)
        #expect(model.seeAllCount == nil)
    }
    
    @Test
    func searchGoesByNameOnly() async {
        let model = WitlyKnowsListModel(loader: makeLoader())
        await model.load()
        
        model.query = " jo "
        #expect(model.entries.map(\.chat.name) == ["Jo"])
        // Only in a line of Sam's.
        model.query = "Lisbon"
        #expect(model.entries.isEmpty)
        #expect(model.isSearching)
    }
    
    @Test
    func offlineAndFailedAreToldApart() async {
        let offline = WitlyKnowsListModel(loader: makeLoader(.init(error: URLError(.notConnectedToInternet))))
        await offline.load()
        guard case .offline = offline.state else { Issue.record("Not offline"); return }
        
        let failed = WitlyKnowsCardModel(subject: .you, loader: makeLoader(.init(error: AGChatAPIError(status: 500, detail: ""))))
        await failed.load()
        guard case .failed = failed.state else { Issue.record("Not failed"); return }
    }
    
    @Test
    func whatWasShownStaysWhenLoadingAgainFails() async {
        var state = WitlyKnowsState.loaded("Lines")
        state = await state.updated { throw URLError(.notConnectedToInternet) }
        #expect(state.value == "Lines")
        state = await state.updated { "Newer lines" }
        #expect(state.value == "Newer lines")
    }
    
    @Test
    func aPageShowsWhoItIsBeforeItsLines() async {
        let model = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: makeLoader())
        #expect(model.name == "Sam")
        #expect(model.subtitle == "WhatsApp")
        #expect(model.state.value == nil)
        
        await model.load()
        #expect(model.subtitle == "Close friend · WhatsApp")
        #expect(model.everythingCount == 12)
        #expect(model.members.isEmpty)
    }
    
    @Test
    func aGroupsPageHasItsPeople() async {
        let model = WitlyKnowsCardModel(subject: .chat(roomID: "!football:example.com"), loader: makeLoader())
        #expect(model.subtitle == "Group · 8 people")
        await model.load()
        
        #expect(model.members.count == 7)
        #expect(model.people == nil)
        await model.loadPeople()
        #expect(model.people?.others.count == 4)
    }
    
    // MARK: - Ways in
    
    @Test
    func aScreenOpensOnlyBehindTheLock() async throws {
        let refused = makeFlow(.cancelled)
        refused.flow.open(.list)
        // The screen with the padlock.
        #expect(refused.stack.stackCoordinators.count == 1)
        #expect(refused.lock.isCovered)
        // It stays covered, with "Unlock".
        try await waitUntil { refused.lock.canAskAgain }
        #expect(refused.stack.stackCoordinators.count == 1)
        #expect(refused.service.verifyDeviceOwnerReasonCallsCount == 1)
        #expect(refused.lock.isCovered)
        
        refused.service.verifyDeviceOwnerReasonReturnValue = .verified
        await refused.lock.askAgain()
        #expect(!refused.lock.isCovered)
        #expect(refused.stack.stackCoordinators.count == 1)
        
        let passed = makeFlow(.verified)
        passed.flow.open(.card(.chat(roomID: sam)))
        #expect(passed.lock.isCovered)
        try await waitUntil { passed.lock.isOpen }
        #expect(passed.stack.stackCoordinators.count == 1)
        
        // Once it is open it doesn't ask again.
        passed.flow.open(.list)
        #expect(passed.stack.stackCoordinators.count == 2)
        #expect(passed.service.verifyDeviceOwnerReasonCallsCount == 1)
    }
    
    @Test
    func openingTwiceWhileItAsksOpensOneScreen() async throws {
        let flow = makeFlow(.verified)
        flow.flow.open(.list)
        flow.flow.open(.list)
        try await waitUntil { flow.lock.isOpen }
        #expect(flow.stack.stackCoordinators.count == 1)
    }
    
    @Test
    func withoutAPasscodeThePINScreensShow() async throws {
        let withPIN = makeFlow(.appLockPINRequired)
        withPIN.flow.open(.list)
        try await waitUntil { withPIN.stack.fullScreenCoverCoordinator != nil }
        #expect(withPIN.lock.isCovered)
        
        let withoutPIN = makeFlow(.unavailable)
        withoutPIN.flow.open(.list)
        try await waitUntil { withoutPIN.stack.sheetCoordinator != nil }
        #expect(withoutPIN.lock.isCovered)
        
        // Dismissing it leaves the user where they were.
        withoutPIN.stack.setSheetCoordinator(nil)
        try await Task.sleep(for: .milliseconds(50))
        #expect(withoutPIN.stack.stackCoordinators.isEmpty)
        #expect(!withoutPIN.lock.isOpen)
    }
    
    @Test
    func theScreensGoWhenNobodyCanBeAskedOverThem() async throws {
        let flow = makeFlow(.verified)
        flow.flow.open(.list)
        try await waitUntil { flow.lock.isOpen }
        
        flow.lock.events.send(.closeScreens)
        #expect(flow.stack.stackCoordinators.isEmpty)
    }
    
    @Test("A page that was open is covered when the user comes back and refuses, and is the only one there")
    func aLoadedPageIsRefused() async throws {
        let flow = makeFlow(.verified)
        let window = try await show(flow.stack.toPresentable())
        defer { window.isHidden = true }
        flow.flow.open(.card(.chat(roomID: sam)))
        try await waitUntil { flow.lock.isOpen }
        // Its view counts as a screen to ask over.
        try await waitUntil { titles(in: window).count == 2 }
        try await Task.sleep(for: .milliseconds(500))
        
        flow.service.verifyDeviceOwnerReasonReturnValue = .cancelled
        leaveAndReturn()
        #expect(flow.lock.isCovered)
        try await waitUntil { flow.lock.canAskAgain }
        #expect(flow.lock.isCovered)
        #expect(flow.stack.stackCoordinators.count == 1)
        #expect(flow.service.verifyDeviceOwnerReasonCallsCount == 2)
        
        flow.service.verifyDeviceOwnerReasonReturnValue = .verified
        await flow.lock.askAgain()
        #expect(!flow.lock.isCovered)
        #expect(flow.stack.stackCoordinators.count == 1)
    }
    
    /// The rows of a list stay in the accessibility tree when they are only hidden from it, so the whole list has to go. Most pages of
    /// today's look are one.
    @Test(arguments: [("list", false), ("card", false), ("everything", false), ("topic", false), ("trace", false), ("topic", true)])
    func theCoverTakesThePageAway(page: String, isNewLook: Bool) async throws {
        let lock = makeLock(.cancelled)
        lock.open()
        let loader = makeLoader()
        let model = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: loader)
        await model.load()
        let screen = switch page {
        case "list": AnyView(WitlyKnowsListScreen(model: .init(loader: loader), lock: lock, mediaProvider: nil, onOpen: { _ in }))
        case "card": AnyView(WitlyKnowsCardScreen(model: model, lock: lock, mediaProvider: nil, onOpenEverything: { }, onOpenTopic: { _ in }))
        case "everything": AnyView(WitlyKnowsTopicsScreen(model: model, lock: lock) { _ in })
        case "trace": AnyView(WitlyKnowsTraceScreen(model: .init(subject: .replies(roomID: sam), loader: loader), lock: lock, mediaProvider: nil, onOpen: { _ in }))
        default: AnyView(WitlyKnowsTopicScreen(model: model, kind: .jokes, lock: lock, mediaProvider: nil, sources: nil, onOpen: { _ in }, onOpenMessage: { _ in }))
        }
        let window = try await show(AnyView(ElementNavigationStack { screen }.environment(\.witlyShowsNewKnows, isNewLook)))
        defer { window.isHidden = true }
        try await waitUntil { hasList(in: window) }
        
        center.post(name: UIApplication.willResignActiveNotification, object: nil)
        #expect(lock.isCovered)
        try await waitUntil { !hasList(in: window) }
        
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        try await waitUntil { hasList(in: window) }
    }
    
    /// Holding Back lists the titles of the pages below, also while the lock is closed.
    @Test
    func noTitleSaysAName() async throws {
        let flow = makeFlow(.verified)
        let window = try await show(flow.stack.toPresentable())
        defer { window.isHidden = true }
        flow.flow.open(.card(.chat(roomID: sam)))
        try await waitUntil { flow.lock.isOpen }
        flow.flow.open(.list)
        try await waitUntil { titles(in: window).count == 3 }
        try await Task.sleep(for: .milliseconds(500))
        #expect(Set(titles(in: window).dropFirst()) == ["What Witly knows"])
        
        let loader = makeLoader()
        let model = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: loader)
        await model.load()
        let name = try #require(model.chat?.name)
        #expect(WitlyKnowsTopic.Kind.me.title(for: model.chat).contains(name), "The bar says it")
        let topic = WitlyKnowsTopicScreen(model: model, kind: .me, lock: flow.lock, mediaProvider: nil, sources: nil, onOpen: { _ in }, onOpenMessage: { _ in })
        let topicWindow = try await show(AnyView(ElementNavigationStack { topic }))
        defer { topicWindow.isHidden = true }
        try await waitUntil { titles(in: topicWindow) == ["What Witly knows"] }
    }
    
    /// The cover stays for a moment after the lock has opened, for the padlock to open too.
    @Test
    func aPageLeftWhileThePadlockOpensHasItsTitle() async throws {
        let flow = makeFlow(.cancelled)
        let window = try await show(flow.stack.toPresentable())
        defer { window.isHidden = true }
        flow.flow.open(.card(.chat(roomID: sam)))
        try await waitUntil { flow.lock.canAskAgain && titles(in: window).count == 2 }
        // Until the page has come in.
        try await Task.sleep(for: .milliseconds(700))
        #expect(titles(in: window).last == "", "Nothing shows while it is covered")
        
        flow.service.verifyDeviceOwnerReasonReturnValue = .verified
        await flow.lock.askAgain()
        flow.flow.open(.list)
        try await waitUntil { titles(in: window).count == 3 }
        // Until the page below is off the screen and the padlock would have opened.
        try await Task.sleep(for: .milliseconds(1200))
        #expect(Array(titles(in: window).dropFirst()) == ["What Witly knows", "What Witly knows"])
        
        center.post(name: UIApplication.willResignActiveNotification, object: nil)
        #expect(flow.lock.isCovered)
        try await waitUntil { titles(in: window).last == "" }
    }
    
    /// Another tab of the bottom bar is shown, so nobody is asked, and covered screens would have no way out.
    @Test
    func theScreensGoWhenTheUserComesBackToAnotherTab() async throws {
        let flow = makeFlow(.verified)
        flow.flow.open(.list)
        try await waitUntil { flow.lock.isOpen }
        #expect(flow.stack.stackCoordinators.count == 1)
        
        leaveAndReturn()
        #expect(flow.stack.stackCoordinators.isEmpty)
        #expect(flow.service.verifyDeviceOwnerReasonCallsCount == 1)
    }
    
    @Test("A second quick tap in Settings opens nothing more, and the page still goes when the lock closes")
    func tappedTwiceInSettings() async throws {
        let service = makeAppLock(.verified)
        let lock = WitlyKnowsLock(appLockService: service, notificationCenter: center)
        let stack = NavigationStackCoordinator()
        let settings = makeSettings(stack: stack, appLockService: service, knows: .init(lock: lock, loader: makeLoader()))
        settings.handleAppRoute(.settings, animated: false)
        #expect(stack.rootCoordinator != nil)
        #expect(stack.stackCoordinators.isEmpty)
        
        settings.presentWitlyKnows()
        settings.presentWitlyKnows()
        try await waitUntil { lock.isOpen }
        #expect(stack.stackCoordinators.count == 1)
        #expect(service.verifyDeviceOwnerReasonCallsCount == 1)
        
        lock.events.send(.closeScreens)
        #expect(stack.stackCoordinators.isEmpty)
        
        settings.presentWitlyKnows()
        #expect(stack.stackCoordinators.count == 1, "It opens again once the page is gone")
    }
    
    @Test("Nothing on the cover moves when Unlock comes", arguments: [DynamicTypeSize.large, .accessibility5], [false, true])
    func unlockHasItsRoom(textSize: DynamicTypeSize, isNewLook: Bool) {
        func height(canUnlock: Bool) -> CGFloat {
            let button = WitlyKnowsUnlockButton(canUnlock: canUnlock) { }
                .environment(\.witlyShowsNewKnows, isNewLook)
                .dynamicTypeSize(textSize)
            return UIHostingController(rootView: button).sizeThatFits(in: .init(width: 390, height: 1000)).height
        }
        #expect(height(canUnlock: false) >= 48)
        #expect(abs(height(canUnlock: false) - height(canUnlock: true)) < 0.5)
    }
    
    @Test("The words of the lock make room only for a list of chats that lies over the page")
    func wordsClearOfTheList() {
        #expect(WitlyKnowsLockCover.hiddenWidth(listWidth: 320, edge: 0) == 320, "Over the page")
        #expect(WitlyKnowsLockCover.hiddenWidth(listWidth: 320, edge: 320) == 0, "Beside the page")
        #expect(WitlyKnowsLockCover.hiddenWidth(listWidth: 320, edge: 330) == 0, "Beside the page, with a gap")
        #expect(WitlyKnowsLockCover.hiddenWidth(listWidth: 0, edge: 0) == 0, "Closed")
        #expect(WitlyKnowsLockCover.hiddenWidth(listWidth: 320, edge: nil) == 0, "Not known yet")
    }
    
    @Test("Putting away one window closes the lock and its screens, also when the app is inactive for a moment", arguments: [false, true])
    func windowPutAway(isAppInactive: Bool) async throws {
        let flow = makeFlow(.verified)
        flow.flow.open(.list)
        try await waitUntil { flow.lock.isOpen }
        #expect(flow.stack.stackCoordinators.count == 1)
        
        if isAppInactive {
            center.post(name: UIApplication.willResignActiveNotification, object: nil)
        }
        flow.lock.windowEnteredBackground()
        if isAppInactive {
            #expect(flow.lock.isOpen, "The whole app may be leaving, and then the user is asked on the way back")
            #expect(flow.lock.isCovered)
            center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        }
        #expect(!flow.lock.isOpen)
        #expect(flow.stack.stackCoordinators.isEmpty)
        
        flow.flow.open(.list)
        try await waitUntil { flow.lock.isOpen }
        #expect(flow.service.verifyDeviceOwnerReasonCallsCount == 2)
    }
    
    @Test("Leaving the app with its only window keeps the screen and asks on the way back", arguments: [false, true])
    func onlyWindowLeavesWithTheApp(isWindowFirst: Bool) async throws {
        let flow = makeFlow(.verified)
        flow.flow.open(.list)
        flow.lock.screenAppeared()
        try await waitUntil { flow.lock.isOpen }
        #expect(flow.stack.stackCoordinators.count == 1)
        
        center.post(name: UIApplication.willResignActiveNotification, object: nil)
        if isWindowFirst {
            flow.lock.windowEnteredBackground()
        }
        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        if !isWindowFirst {
            flow.lock.windowEnteredBackground()
        }
        #expect(!flow.lock.isOpen)
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        try await waitUntil { flow.lock.isOpen }
        #expect(flow.service.verifyDeviceOwnerReasonCallsCount == 2)
        #expect(flow.stack.stackCoordinators.count == 1)
    }
    
    @Test
    func theAssistantOpensItOnlyWhenTheCheckIsNotRefused() async throws {
        var shown = [WitlyKnowsDestination]()
        for result in [AppLockDeviceOwnerResult.cancelled, .verified] {
            let knows = WitlyKnows(lock: makeLock(result), loader: makeLoader())
            let assistant = WitlyAssistant.inert(knows: knows)
            let cancellable = assistant.actions.sink { action in
                if case .showKnows(let destination) = action {
                    shown.append(destination)
                }
            }
            assistant.openKnows(.card(.chat(roomID: result == .verified ? "verified" : "cancelled")))
            try await Task.sleep(for: .milliseconds(100))
            cancellable.cancel()
        }
        #expect(shown == [.card(.chat(roomID: "verified"))])
    }
    
    // MARK: - Helpers
    
    private func makeAppLock(_ result: AppLockDeviceOwnerResult) -> AppLockServiceMock {
        let service = AppLockServiceMock.mock(pinCode: nil)
        service.verifyDeviceOwnerReasonReturnValue = result
        return service
    }
    
    private func makeLock(_ result: AppLockDeviceOwnerResult) -> WitlyKnowsLock {
        WitlyKnowsLock(appLockService: makeAppLock(result), notificationCenter: center)
    }
    
    private func makeLoader(_ service: WitlyPreviewContextService = .samples) -> WitlyKnowsLoader {
        WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
    }
    
    private struct Flow {
        let flow: WitlyKnowsFlowCoordinator
        let stack: NavigationStackCoordinator
        let lock: WitlyKnowsLock
        let service: AppLockServiceMock
    }
    
    private func makeFlow(_ result: AppLockDeviceOwnerResult) -> Flow {
        let service = makeAppLock(result)
        let lock = WitlyKnowsLock(appLockService: service, notificationCenter: center)
        let stack = NavigationStackCoordinator()
        stack.setRootCoordinator(BlankCoordinator())
        let flow = WitlyKnowsFlowCoordinator(navigationStackCoordinator: stack, knows: .init(lock: lock, loader: makeLoader()), mediaProvider: nil)
        return .init(flow: flow, stack: stack, lock: lock, service: service)
    }
    
    private func makeSettings(stack: NavigationStackCoordinator, appLockService: AppLockServiceProtocol, knows: WitlyKnows) -> SettingsFlowCoordinator {
        let userSession = UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: "@me:example.com"))))
        let flowParameters = CommonFlowParameters(userSession: userSession,
                                                  availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                                  bugReportService: BugReportServiceMock(.init()),
                                                  timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                                  emojiProvider: EmojiProvider(userSettings: userSession.userSettings),
                                                  linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                                  appMediator: AppMediatorMock(.init()),
                                                  analytics: AnalyticsServiceMock(.init()),
                                                  userIndicatorController: UserIndicatorControllerMock(),
                                                  stateMachineFactory: StateMachineFactory(),
                                                  witlyAssistant: .inert(knows: knows))
        return SettingsFlowCoordinator(appLockService: appLockService, isInSecondaryWindow: false,
                                       navigationStackCoordinator: stack, flowParameters: flowParameters)
    }
    
    /// Returns once it has appeared, as SwiftUI empties a navigation stack that is filled before.
    private func show(_ view: AnyView) async throws -> UIWindow {
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        let controller = AppearanceController(rootView: view)
        window.rootViewController = controller
        window.isHidden = false
        try await waitUntil { controller.hasAppeared }
        return window
    }
    
    private func hasList(in view: UIView) -> Bool {
        view is UICollectionView || view.subviews.contains { hasList(in: $0) }
    }
    
    /// Those of all pages in the window's navigation stack, from the first one.
    private func titles(in window: UIWindow) -> [String] {
        var controllers = window.rootViewController.map { [$0] } ?? []
        while let controller = controllers.popLast() {
            if let stack = controller as? UINavigationController {
                return stack.viewControllers.map { $0.navigationItem.title ?? "" }
            }
            controllers += controller.children
        }
        return []
    }
    
    private func leaveAndReturn() {
        center.post(name: UIApplication.willResignActiveNotification, object: nil)
        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
    }
    
    private func makeService() -> WitlyContextService {
        KnowsURLProtocol.requests = []
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [KnowsURLProtocol.self]
        return WitlyContextService(apiClient: AGChatAPIClient(session: WitlySession(authService: SupabaseAuthService(), persistence: SignedIn()),
                                                              urlSession: URLSession(configuration: configuration)))
    }
}

private final class BlankCoordinator: CoordinatorProtocol { }

private nonisolated struct SignedIn: WitlySessionPersisting {
    let identifier = UUID().uuidString
    
    func load() -> WitlySessionData? {
        .init(supabaseToken: "token", supabaseRefreshToken: "refresh", supabaseTokenExpiresAt: Date.distantFuture.timeIntervalSince1970, userId: "user")
    }
    
    func save(_ data: WitlySessionData) throws { }
    func remove() throws { }
}

/// Answers by path, without a network.
private final nonisolated class KnowsURLProtocol: URLProtocol {
    private static let state = OSAllocatedUnfairLock<(responses: [String: (Int, String)], requests: [URLRequest])>(initialState: ([:], []))
    
    static var responses: [String: (Int, String)] {
        get { state.withLock { $0.responses } }
        set { state.withLock { $0.responses = newValue } }
    }
    
    static var requests: [URLRequest] {
        get { state.withLock { $0.requests } }
        set { state.withLock { $0.requests = newValue } }
    }
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        Self.requests.append(request)
        guard let url = request.url, let (status, body) = Self.responses[url.path()],
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}
