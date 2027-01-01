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
    func allBriefsDecodeAndAnOlderServerIsToldApart() async throws {
        KnowsURLProtocol.responses = ["/context/briefs": (200, #"""
        {"briefs":[{"room_id":"!a:b","written_at":null,"brief":{"is_group":false,"sections":{"tone":[{"id":"m1","text":"Jokes a lot","basis":"stated","sources":["$1"],"last_seen":5000,"title":null,"date":null}]}}}],"not_included":["!c:d"]}
        """#)]
        let line = WitlyContextLine(memoryID: "m1", text: "Jokes a lot", sources: [.init(roomID: "!a:b", eventID: "$1")], lastSeen: Date(timeIntervalSince1970: 5))
        #expect(try await makeService().allBriefs() == .init(briefs: ["!a:b": .init(sections: ["tone": [line]])], notIncluded: ["!c:d"]))
        
        KnowsURLProtocol.responses = ["/context/briefs": (404, #"{"detail":"Not Found"}"#)]
        #expect(try await makeService().allBriefs() == nil)
        
        // Any other failure says nothing about the server's age.
        KnowsURLProtocol.responses = ["/context/briefs": (503, "{}")]
        await #expect(throws: AGChatAPIError.self) { try await makeService().allBriefs() }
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
        
        #expect(!overview.isEmpty)
        #expect(overview.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya", "Mum", "Jo"])
    }
    
    @Test
    func aChatThatFailsIsMarkedAndTheOthersShow() async throws {
        var service = WitlyPreviewContextService.samples
        // Neither a failing chat nor a lost connection takes the others along.
        service.brokenBriefs = ["!priya:example.com": AGChatAPIError(status: 500, detail: ""), "!mum:example.com": URLError(.networkConnectionLost)]
        let loader = makeLoader(service)
        // The second time only those are left to load.
        for _ in 0..<2 {
            let overview = try await loader.overview()
            #expect(overview.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya", "Mum", "Jo"])
            #expect(overview.entries.filter(\.isFailed).map(\.chat.name) == ["Priya", "Mum"])
            #expect(Set(overview.entries.filter(\.isFailed).map(\.firstLine)) == [UntranslatedL10n.screenWitlyKnowsFailedTitle])
            #expect(overview.isIncomplete)
            #expect(!overview.isMissingChats)
        }
        
        // Nobody asks about a chat that Witly is off in.
        loader.chatsOff.changed("!priya:example.com", isOff: true)
        loader.chatsOff.changed("!mum:example.com", isOff: true)
        let overview = try await loader.overview()
        #expect(overview.entries.map(\.chat.name) == ["Sam", "Friday football", "Jo"])
        #expect(!overview.isIncomplete)
    }
    
    @Test
    func theListFailsOnlyWhenNothingCouldBeLoaded() async throws {
        var service = WitlyPreviewContextService.samples
        service.notes = []
        service.brokenBriefs = .init(uniqueKeysWithValues: WitlyPreviewKnowsDirectory.samples.chats.map { ($0.id, AGChatAPIError(status: 500, detail: "")) })
        await #expect(throws: AGChatAPIError.self) { try await makeLoader(service).overview() }
        
        // What the user wrote themselves is still something.
        service.notes = WitlyPreviewContextService.samples.notes
        let overview = try await makeLoader(service).overview()
        #expect(overview.entries.filter { !$0.isFailed }.map(\.firstLine) == ["My oldest friend, we met at school", "Keep it friendly. Nobody is any good."])
        #expect(overview.entries.count == 6)
    }
    
    @Test
    func knownChatsThatCouldNotBeCheckedAreNeverNothing() async throws {
        // The others answered that Witly knows nothing about them.
        let overview = try await makeLoader(.noneChecked).overview()
        #expect(overview.entries.map(\.chat.name) == ["Sam", "Priya"])
        #expect(overview.entries.filter { !$0.isFailed }.isEmpty)
        #expect(!overview.knowsYou)
        #expect(!overview.isEmpty)
        
        // Without any failure it is a new user.
        #expect(try await makeLoader(.init()).overview().isEmpty)
    }
    
    @Test
    func withoutAnswersTheRestIsNotAskedForAndTheListSaysThatChatsAreMissing() async throws {
        for error in [URLError(.networkConnectionLost), AGChatAPIError(status: -1, detail: "")] as [any Error] {
            let chats = Self.manyChats
            let service = SteppedContextService(Self.manyKnown)
            service.current.brokenBriefs = .init(uniqueKeysWithValues: chats.dropFirst(20).map { ($0.id, error) })
            let overview = try await WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory(chats: chats)).overview()
            
            #expect(overview.entries.filter { !$0.isFailed }.count == 20)
            #expect(overview.isMissingChats)
            // Those under way when it gave up are still answered.
            #expect(service.asked < 45)
        }
    }
    
    // MARK: - All chats in one request
    
    @Test
    func oneRequestAnswersForAllChats() async throws {
        let chats = Self.manyChats
        // The others have nothing, and one that isn't in the inbox stays out.
        var known = Self.manyKnown
        known.briefs = known.briefs.filter { $0.key == chats[3].id || $0.key == chats[150].id }
        known.briefs["!elsewhere:example.com"] = WitlyPreviewContextService.samples.briefs[sam]
        let service = SteppedContextService(known, answersAll: true)
        let loader = WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory(chats: chats))
        let overview = try await loader.overview()
        
        #expect(overview.entries.map(\.id) == [chats[3].id, chats[150].id])
        #expect(!overview.isIncomplete)
        #expect(service.askedForAll == 1)
        #expect(service.asked == 0)
        // Nobody waits for what Witly knows about the user when there is someone to show.
        #expect(service.askedForSummary == 0)
        
        // All are in memory now, also those with nothing.
        _ = try await loader.overview()
        #expect(service.askedForAll == 1)
        #expect(service.asked == 0)
        
        // One that changed is asked for by itself.
        loader.changed(roomID: chats[3].id)
        #expect(try await loader.overview().entries.count == 2)
        #expect(service.askedForAll == 1)
        #expect(service.asked == 1)
    }
    
    @Test
    func theListIsTheSameFromBothKindsOfServer() async throws {
        for known in [WitlyPreviewContextService.samples, .incomplete, .noneChecked, .init()] {
            var overviews: [WitlyKnowsOverview] = []
            for answersAll in [true, false] {
                let service = SteppedContextService(known, answersAll: answersAll)
                try await overviews.append(WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples).overview())
                #expect(service.askedForAll == 1)
                #expect(service.asked == (answersAll ? known.brokenBriefs.count : WitlyPreviewKnowsDirectory.samples.chats.count))
                #expect(service.askedForSummary == (overviews.last?.entries.isEmpty == true ? 1 : 0))
            }
            #expect(overviews[0] == overviews[1])
        }
    }
    
    @Test
    func whatIsNotInTheAnswerIsAskedForByItself() async throws {
        let mum = "!mum:example.com"
        let service = SteppedContextService(.samples, held: [mum], answersAll: true)
        service.current.brokenBriefs = [mum: AGChatAPIError(status: 503, detail: "")]
        let model = WitlyKnowsListModel(loader: .init(service: service, directory: WitlyPreviewKnowsDirectory.samples))
        model.showsAll = true
        let load = Task { await model.load() }
        defer { load.cancel() }
        
        // The others show meanwhile, and nothing says that Witly knows nothing about this one.
        try await waitUntil { model.entries.count == 4 && service.asked == 1 }
        #expect(model.remainder == .loading)
        service.release([mum])
        await load.value
        #expect(model.entries.filter(\.isFailed).map(\.id) == [mum])
        #expect(model.remainder == .tryAgain(isMissingChats: false))
        
        // Only that one is tried again.
        service.current = .samples
        model.checkAgain()
        await model.load()
        #expect(model.entries.filter(\.isFailed).isEmpty)
        #expect(model.remainder == nil)
        #expect(service.askedForAll == 1)
        #expect(service.asked == 2)
    }
    
    @Test
    func whenTheRequestForAllFailsTheListSaysThatChatsAreMissing() async throws {
        let service = SteppedContextService(.samples, held: [SteppedContextService.all], answersAll: true)
        let model = WitlyKnowsListModel(loader: .init(service: service, directory: WitlyPreviewKnowsDirectory.samples))
        model.showsAll = true
        let load = Task { await model.load() }
        defer { load.cancel() }
        try await waitUntil { service.askedForAll == 1 }
        service.current.error = AGChatAPIError(status: 500, detail: "")
        service.release([SteppedContextService.all])
        await load.value
        // What the user wrote themselves is still something.
        #expect(model.entries.map(\.chat.name) == ["Sam", "Friday football"])
        #expect(model.remainder == .tryAgain(isMissingChats: true))
        #expect(service.asked == 0)
        
        service.current.error = nil
        model.checkAgain()
        await model.load()
        #expect(model.entries.count == 5)
        #expect(model.remainder == nil)
    }
    
    @Test
    func nothingOfTheAnswerIsKeptOnceTheLockHasClosed() async throws {
        let service = SteppedContextService(.samples, held: [SteppedContextService.all], answersAll: true)
        let loader = WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
        let model = WitlyKnowsListModel(loader: loader)
        model.showsAll = true
        // Not cancelled, so that only the lock can stop it.
        let load = Task { await model.load() }
        try await waitUntil { service.askedForAll == 1 }
        
        loader.forget()
        service.release([SteppedContextService.all])
        await load.value
        // Only the user's own texts, from before.
        #expect(model.entries.map(\.chat.name) == ["Sam", "Friday football"])
        #expect(service.asked == 0)
        
        // Nothing was kept, so all are asked for again.
        await model.load()
        #expect(model.entries.count == 5)
        #expect(service.askedForAll == 2)
        #expect(service.asked == 0)
    }
    
    @Test
    func anAnswerFromBeforeAForgetOrOffDoesNotCount() async throws {
        let mum = "!mum:example.com", jo = "!jo:example.com"
        let service = SteppedContextService(.samples, held: [SteppedContextService.all], answersAll: true)
        let loader = WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
        let load = Task { try await loader.overview() }
        try await waitUntil { service.askedForAll == 1 }
        service.answersHeldWith(service.current)
        service.current.briefs[mum] = nil
        await loader.forgot(roomID: mum)
        loader.chatsOff.changed(jo, isOff: true)
        service.release([SteppedContextService.all])
        
        #expect(try await load.value.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya"])
        // The one with the Forget was asked for once more, the one that is off never.
        #expect(service.asked == 1)
    }
    
    @Test
    func aGroupListsThoseWithACardFirst() async throws {
        let people = try await makeLoader().people(in: "!football:example.com")
        
        #expect(people.talkMost.map(\.chat.name) == ["Sam", "Priya"])
        #expect(people.alsoHere.map(\.chat.name) == ["Jo"])
        #expect(people.others == ["Ife", "Lena", "Marcus", "Tom"])
    }
    
    @Test
    func aGroupKeepsItsCardsWhenTheRequestForAllFails() async throws {
        let service = SteppedContextService(.samples, held: [SteppedContextService.all], answersAll: true)
        service.current.brokenBriefs = ["!priya:example.com": AGChatAPIError(status: 500, detail: "")]
        // Only the request for all fails with this.
        service.answersHeldWith(.init(error: AGChatAPIError(status: 500, detail: "")))
        service.release([SteppedContextService.all])
        let people = try await WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples).people(in: "!football:example.com")
        
        // One that fails by itself costs only its own card.
        #expect(service.askedForAll == 1)
        #expect(people.talkMost.map(\.chat.name) == ["Sam", "Jo"])
        #expect(people.alsoHere.isEmpty)
        #expect(people.others == ["Ife", "Lena", "Marcus", "Priya", "Tom"])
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
    func checkingAgainFillsInTheChatsThatFailed() async {
        let service = SteppedContextService(.incomplete)
        let model = WitlyKnowsListModel(loader: .init(service: service, directory: WitlyPreviewKnowsDirectory.samples))
        model.showsAll = true
        await model.load()
        #expect(model.remainder == .tryAgain(isMissingChats: false))
        #expect(model.entries.filter(\.isFailed).map(\.chat.name) == ["Priya", "Mum"])
        
        // Still broken: what was there stays.
        model.checkAgain()
        #expect(model.isCheckingAgain)
        await model.load()
        #expect(model.remainder == .tryAgain(isMissingChats: false))
        #expect(!model.isCheckingAgain)
        #expect(model.entries.count == 5)
        
        service.current = .samples
        model.checkAgain()
        #expect(model.isCheckingAgain)
        await model.load()
        #expect(model.remainder == nil)
        #expect(model.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya", "Mum", "Jo"])
        #expect(model.entries.filter(\.isFailed).isEmpty)
    }
    
    @Test
    func eachOf200ChatsShowsAsItsAnswerArrives() async throws {
        let chats = Self.manyChats
        let service = SteppedContextService(Self.manyKnown, held: Set(chats.map(\.id)))
        service.current.brokenBriefs = [chats[1].id: AGChatAPIError(status: 503, detail: "")]
        let model = WitlyKnowsListModel(loader: .init(service: service, directory: WitlyPreviewKnowsDirectory(chats: chats)))
        model.showsAll = true
        let load = Task { await model.load() }
        defer { load.cancel() }
        
        try await waitUntil { service.asked == 10 }
        guard case .loading = model.state else { Issue.record("Shows something before the first answer"); return }
        
        // One that failed says nothing yet about the others.
        service.release([chats[1].id])
        try await waitUntil { service.asked == 11 }
        guard case .loading = model.state else { Issue.record("Shows only a failure"); return }
        
        // The third answers before the first.
        service.release([chats[2].id])
        try await waitUntil { model.entries.count == 2 }
        #expect(model.entries.map(\.id) == [chats[1].id, chats[2].id])
        #expect(model.entries.map(\.isFailed) == [true, false])
        #expect(model.remainder == .loading)
        model.query = "nobody"
        #expect(!model.saysNobody)
        model.query = ""
        
        service.release([chats[0].id])
        try await waitUntil { model.entries.count == 3 }
        #expect(model.entries.map(\.id) == chats.prefix(3).map(\.id))
        
        service.release(Set(chats.map(\.id)))
        await load.value
        #expect(model.entries.map(\.id) == chats.map(\.id))
        #expect(model.entries.filter(\.isFailed).map(\.id) == [chats[1].id])
        #expect(model.remainder == .tryAgain(isMissingChats: false))
        #expect(service.asked == 200)
    }
    
    @Test
    func leavingWhileItLoadsKeepsWhatCameAndGoesOnLater() async throws {
        let chats = Self.manyChats
        let service = SteppedContextService(Self.manyKnown, held: Set(chats.dropFirst(5).map(\.id)))
        let model = WitlyKnowsListModel(loader: .init(service: service, directory: WitlyPreviewKnowsDirectory(chats: chats)))
        model.showsAll = true
        let load = Task { await model.load() }
        try await waitUntil { model.entries.count == 5 }
        load.cancel()
        await load.value
        // Those that were stopped haven't failed.
        #expect(model.entries.count == 5)
        #expect(model.entries.filter(\.isFailed).isEmpty)
        
        service.release(Set(chats.map(\.id)))
        await model.load()
        #expect(model.entries.count == 200)
        #expect(model.remainder == nil)
    }
    
    @Test
    func loadingAgainAfterTheLockClosedNeverShortensTheList() async throws {
        let service = SteppedContextService(.samples)
        let loader = WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
        let model = WitlyKnowsListModel(loader: loader)
        model.showsAll = true
        await model.load()
        #expect(model.entries.count == 5)
        
        loader.forget()
        service.hold(["!jo:example.com"])
        let load = Task { await model.load() }
        defer { load.cancel() }
        try await waitUntil { service.asked == 12 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.entries.count == 5)
        service.release(["!jo:example.com"])
        await load.value
        #expect(model.entries.count == 5)
    }
    
    @Test
    func nothingThatWasLoadingIsKeptOnceTheLockHasClosed() async throws {
        let chats = Self.manyChats
        let service = SteppedContextService(Self.manyKnown, held: Set(chats.dropFirst(5).map(\.id)))
        let loader = WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory(chats: chats))
        let model = WitlyKnowsListModel(loader: loader)
        model.showsAll = true
        // Not cancelled, so that only the lock can stop it.
        let load = Task { await model.load() }
        let card = Task { try await loader.card(for: .chat(roomID: chats[7].id)) }
        try await waitUntil { model.entries.count == 5 && service.asked == 16 }
        
        loader.forget()
        service.release(Set(chats.map(\.id)))
        await load.value
        await #expect(throws: CancellationError.self) { try await card.value }
        // It asked for no more, showed no more, and says nothing about the chats.
        #expect(service.asked == 16)
        #expect(model.entries.count == 5)
        #expect(model.entries.filter(\.isFailed).isEmpty)
        
        // Nothing was kept: all are asked for, once each.
        await model.load()
        #expect(service.asked == 216)
        #expect(model.entries.count == 200)
        #expect(model.remainder == nil)
    }
    
    @Test
    func whatWasForgottenGoesAtOnceAndNoOlderAnswerBringsItBack() async throws {
        let mum = "!mum:example.com", jo = "!jo:example.com"
        let service = SteppedContextService(.samples)
        let loader = WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
        let model = WitlyKnowsListModel(loader: loader)
        model.showsAll = true
        await model.load()
        #expect(model.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya", "Mum", "Jo"])
        
        // It loads again, and both answers are from before the Forget.
        loader.forget()
        service.hold([mum, jo])
        let load = Task { await model.load() }
        defer { load.cancel() }
        try await waitUntil { service.asked == 12 }
        let old = service.current
        service.answersHeldWith(old)
        service.current.briefs[mum] = nil
        await loader.forgot(roomID: mum)
        #expect(model.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya", "Jo"])
        #expect(model.remainder == .loading)
        
        service.release([mum, jo])
        await load.value
        #expect(model.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya", "Jo"])
        #expect(model.remainder == nil)
        // The old answer didn't count, so it was asked for once more.
        #expect(service.asked == 13)
    }
    
    @Test
    func aForgottenLineIsGoneAlsoWhenLoadingAgainFails() async {
        let service = SteppedContextService(.samples)
        let loader = WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
        let model = WitlyKnowsListModel(loader: loader)
        await model.load()
        
        // The user's own words stay.
        await loader.forgot(roomID: sam)
        await loader.forgot(roomID: "!priya:example.com")
        service.current.error = AGChatAPIError(status: 500, detail: "")
        await model.load()
        #expect(model.entries.map(\.chat.name) == ["Sam", "Friday football", "Mum", "Jo"])
        #expect(model.remainder == .tryAgain(isMissingChats: true))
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
    
    private static let manyChats = (0..<200).map { index in
        let id = "!chat\(index):example.com"
        return WitlyKnowsChat(id: id, name: "Chat \(index)", avatar: .room(id: id, name: nil, avatarURL: nil))
    }
    
    /// Knows something about each of them.
    private static let manyKnown = WitlyPreviewContextService(briefs: .init(uniqueKeysWithValues: manyChats.map {
        ($0.id, .init(sections: ["tone": [.init(text: "Likes tea", isGuess: false, sources: [], lastSeen: nil)]]))
    }))
    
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

// MARK: - Opening the page again

extension WitlyKnowsTests {
    @Test
    func openingThePageAgainFindsANewChat() async throws {
        let service = SteppedContextService(.samples, answersAll: true)
        service.current.briefs["!jo:example.com"] = nil
        let loader = WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
        let first = WitlyKnowsListModel(loader: loader)
        first.showsAll = true
        await first.load()
        #expect(first.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya", "Mum"])
        #expect(service.askedForAll == 1)
        
        // Coming back from a chat's page is not opening it again.
        service.current = .samples
        await first.load()
        #expect(first.entries.count == 4)
        #expect(service.askedForAll == 1)
        
        service.hold([SteppedContextService.all])
        let second = WitlyKnowsListModel(loader: loader)
        second.showsAll = true
        let load = Task { await second.load() }
        defer { load.cancel() }
        try await waitUntil { service.askedForAll == 2 }
        // What is known already shows meanwhile.
        #expect(second.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya", "Mum"])
        #expect(second.remainder == .loading)
        service.release([SteppedContextService.all])
        await load.value
        #expect(second.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya", "Mum", "Jo"])
        #expect(second.remainder == nil)
        #expect(service.askedForAll == 2)
        #expect(service.asked == 0)
    }
    
    @Test
    func whenAskingAgainFailsTheListStaysAndSaysThatChatsMayBeMissing() async {
        let service = SteppedContextService(.samples, answersAll: true)
        service.current.briefs["!jo:example.com"] = nil
        let loader = WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
        await WitlyKnowsListModel(loader: loader).load()
        
        // Only the next request for all fails with this.
        service.current = .samples
        service.hold([SteppedContextService.all])
        service.answersHeldWith(.init(error: AGChatAPIError(status: 500, detail: "")))
        service.release([SteppedContextService.all])
        let model = WitlyKnowsListModel(loader: loader)
        model.showsAll = true
        await model.load()
        #expect(model.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya", "Mum"])
        #expect(model.remainder == .tryAgain(isMissingChats: true))
        
        model.checkAgain()
        await model.load()
        #expect(model.entries.count == 5)
        #expect(model.remainder == nil)
        #expect(service.askedForAll == 3)
        #expect(service.asked == 0)
    }
    
    @Test
    func aChatThatCannotBeCheckedWhenAskingAgainKeepsItsLineAndANewOneIsNeverNothing() async {
        let priya = "!priya:example.com", jo = "!jo:example.com"
        let service = SteppedContextService(.samples, answersAll: true)
        service.current.briefs[jo] = nil
        let loader = WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
        await WitlyKnowsListModel(loader: loader).load()
        
        service.current.brokenBriefs = [priya: AGChatAPIError(status: 503, detail: ""), jo: AGChatAPIError(status: 503, detail: "")]
        let model = WitlyKnowsListModel(loader: loader)
        model.showsAll = true
        await model.load()
        #expect(model.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya", "Mum", "Jo"])
        #expect(model.entries.filter(\.isFailed).map(\.id) == [jo])
        #expect(service.asked == 1)
    }
    
    @Test
    func aForgetOrOffWhileThePageAsksAgainIsNotUndoneByTheOlderAnswer() async throws {
        let mum = "!mum:example.com", jo = "!jo:example.com"
        let service = SteppedContextService(.samples, answersAll: true)
        let loader = WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
        await WitlyKnowsListModel(loader: loader).load()
        
        service.hold([SteppedContextService.all])
        let model = WitlyKnowsListModel(loader: loader)
        model.showsAll = true
        let load = Task { await model.load() }
        defer { load.cancel() }
        try await waitUntil { service.askedForAll == 2 }
        #expect(model.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya", "Mum", "Jo"])
        
        // The answer on its way still has both.
        service.answersHeldWith(service.current)
        service.current.briefs[mum] = nil
        await loader.forgot(roomID: mum)
        loader.chatsOff.changed(jo, isOff: true)
        #expect(model.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya"])
        
        service.release([SteppedContextService.all])
        await load.value
        #expect(model.entries.map(\.chat.name) == ["Sam", "Friday football", "Priya"])
        #expect(model.remainder == nil)
        // The one with the Forget was asked for once more, the one that is off never.
        #expect(service.asked == 1)
    }
    
    @Test
    func openingThePageAgainDoesNotAskAnOlderServerForEveryChat() async {
        let service = SteppedContextService(.samples)
        let loader = WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
        await WitlyKnowsListModel(loader: loader).load()
        let asked = service.asked
        
        let model = WitlyKnowsListModel(loader: loader)
        await model.load()
        #expect(model.seeAllCount == 5)
        #expect(model.remainder == nil)
        #expect(service.asked == asked)
    }
}

/// As a server that has to be asked chat by chat, unless it `answersAll`. What it answers can change, and the chats in `held` get no answer until they are released.
private final nonisolated class SteppedContextService: WitlyContextServiceProtocol {
    private struct State {
        var current: WitlyPreviewContextService
        var held: Set<String>
        /// What the chats answer that are held now.
        var older: [String: WitlyPreviewContextService] = [:]
        var asked = 0
        var askedForAll = 0
        var askedForSummary = 0
    }
    
    /// In `held`, for the answer about all chats.
    static let all = "all"
    
    private let answersAll: Bool
    
    private let state: OSAllocatedUnfairLock<State>
    
    init(_ service: WitlyPreviewContextService, held: Set<String> = [], answersAll: Bool = false) {
        self.answersAll = answersAll
        state = .init(uncheckedState: .init(current: service, held: held))
    }
    
    var current: WitlyPreviewContextService {
        get { state.withLockUnchecked { $0.current } }
        set { state.withLockUnchecked { $0.current = newValue } }
    }
    
    /// How many briefs were asked for.
    var asked: Int {
        state.withLockUnchecked { $0.asked }
    }
    
    var askedForAll: Int {
        state.withLockUnchecked { $0.askedForAll }
    }
    
    var askedForSummary: Int {
        state.withLockUnchecked { $0.askedForSummary }
    }
    
    func hold(_ roomIDs: Set<String>) {
        state.withLockUnchecked { $0.held.formUnion(roomIDs) }
    }
    
    /// Those that are held were asked before what comes now, so they still answer with this.
    func answersHeldWith(_ service: WitlyPreviewContextService) {
        state.withLockUnchecked { state in
            for roomID in state.held {
                state.older[roomID] = service
            }
        }
    }
    
    func release(_ roomIDs: Set<String>) {
        state.withLockUnchecked { $0.held.subtract(roomIDs) }
    }
    
    func notes() async throws -> [WitlyContextNote] {
        try await current.notes()
    }
    
    func save(_ note: WitlyContextNote) async throws {
        try await current.save(note)
    }
    
    func brief(roomID: String) async throws -> WitlyContextSections {
        state.withLockUnchecked { $0.asked += 1 }
        return try await released(roomID).brief(roomID: roomID)
    }
    
    func allBriefs() async throws -> WitlyContextBriefs? {
        state.withLockUnchecked { $0.askedForAll += 1 }
        guard answersAll else { return nil }
        return try await released(Self.all).allBriefs()
    }
    
    /// What answers once this isn't held any more.
    private func released(_ id: String) async throws -> WitlyPreviewContextService {
        while state.withLockUnchecked({ $0.held.contains(id) }) {
            try await Task.sleep(for: .milliseconds(2))
        }
        let older = state.withLockUnchecked { $0.older.removeValue(forKey: id) }
        return older ?? current
    }
    
    func summary() async throws -> WitlyContextSections {
        state.withLockUnchecked { $0.askedForSummary += 1 }
        return try await current.summary()
    }
    
    func describe(_ kind: WitlyContextNote.Kind, roomID: String?) async throws -> String {
        try await current.describe(kind, roomID: roomID)
    }
    
    func forgetCheck(roomID: String, id: String?) async throws -> WitlyForgetCheck {
        try await current.forgetCheck(roomID: roomID, id: id)
    }
    
    func forget(roomID: String, id: String?, code: String) async throws {
        try await current.forget(roomID: roomID, id: id, code: code)
    }
    
    func offChats() async throws -> [String] {
        try await current.offChats()
    }
    
    func offCheck(roomID: String) async throws -> WitlyForgetCheck {
        try await current.offCheck(roomID: roomID)
    }
    
    func turnOff(roomID: String, code: String) async throws {
        try await current.turnOff(roomID: roomID, code: code)
    }
    
    func turnOn(roomID: String) async throws {
        try await current.turnOn(roomID: roomID)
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
