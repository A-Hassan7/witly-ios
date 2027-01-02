//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import Testing

/// When the pages of "Start fresh" open and close. An invented account, and nothing is changed.
final class WitlyStartFreshFlowTests {
    private let start = WitlyStartFreshStandIn()
    private let tabs = NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>()
    private let firstPages = NavigationStackCoordinator()
    private let userID = "@sam:\(UUID().uuidString)"
    private let suite = "tests.\(UUID().uuidString)"
    private var model: WitlyStartFreshModel?
    private var hasRoom = true
    private var ends = [WitlyStartFreshModel.End]()
    private let phoneConfirmed = CurrentValueSubject<Bool, Never>(false)
    private let notice = WitlyWayBackNotice()
    
    private var defaults: UserDefaults {
        UserDefaults(suiteName: suite) ?? .standard
    }
    
    deinit {
        UserDefaults().removePersistentDomain(forName: suite)
    }
    
    // MARK: Opening
    
    @Test("From \"Your messages are locked\" the pages open over it, and Cancel leads back there")
    func openOverFirstPages() {
        tabs.setFullScreenCoverCoordinator(firstPages)
        let flow = makeFlow()
        flow.open()
        #expect(flow.isOpen)
        #expect(model?.page == .whatChanges)
        #expect(firstPages.fullScreenCoverCoordinator != nil)
        
        model?.close()
        #expect(!flow.isOpen)
        #expect(firstPages.fullScreenCoverCoordinator == nil)
        #expect(tabs.fullScreenCoverCoordinator === firstPages)
        #expect(ends == [.closed])
    }
    
    @Test("If the phone is confirmed meanwhile, the pages close at once, whether the first pages have noticed it yet or not", arguments: [false, true])
    func firstPagesEndMeanwhile(firstPagesNoticeFirst: Bool) async {
        tabs.setFullScreenCoverCoordinator(firstPages)
        let flow = makeFlow()
        #expect(!flow.holdsFirstPages())
        flow.open()
        if firstPagesNoticeFirst {
            #expect(flow.holdsFirstPages())
            #expect(firstPages.fullScreenCoverCoordinator != nil)
        }
        
        phoneConfirmed.send(true)
        #expect(!flow.isOpen)
        #expect(firstPages.fullScreenCoverCoordinator == nil)
        #expect((tabs.fullScreenCoverCoordinator == nil) == firstPagesNoticeFirst, "Otherwise they close by themselves")
        #expect(!flow.holdsFirstPages())
        #expect(ends == [.wayBack])
        #expect(start.runs == 0)
        await waitForNotice()
        #expect(notice.isShown)
    }
    
    @Test("While a start runs or isn't finished the pages stay, and the first pages wait for them")
    func firstPagesEndDuringAStart() async {
        start.state = .begun
        start.canStop = false
        tabs.setFullScreenCoverCoordinator(firstPages)
        let flow = makeFlow()
        flow.open()
        phoneConfirmed.send(true)
        #expect(flow.isOpen)
        #expect(flow.holdsFirstPages())
        #expect(firstPages.fullScreenCoverCoordinator != nil)
        #expect(ends.isEmpty)
        await waitForNotice()
        #expect(!notice.isShown)
    }
    
    @Test("A phone that was confirmed right before the tap isn't led to the pages")
    func confirmedBeforeOpening() {
        phoneConfirmed.send(true)
        let flow = makeFlow()
        flow.open()
        #expect(!flow.isOpen)
        #expect(tabs.fullScreenCoverCoordinator == nil)
        #expect(ends == [.wayBack])
    }
    
    @Test("Nothing says that the old messages open if another device started fresh and then confirmed this phone")
    func confirmedAfterAStartElsewhere() async {
        start.isStartedElsewhere = true
        let flow = makeFlow()
        flow.open()
        phoneConfirmed.send(true)
        #expect(!flow.isOpen)
        await waitForNotice()
        #expect(!notice.isShown)
    }
    
    @Test("The notice stays until it is closed, is said once, and never shows for the next account")
    func noticeInChats() {
        #expect(!notice.say())
        notice.show()
        #expect(notice.say())
        #expect(!notice.say())
        #expect(notice.isShown)
        notice.close()
        #expect(!notice.isShown)
        
        notice.show()
        _ = makeFlow()
        #expect(!notice.isShown)
    }
    
    @Test("A second tap opens nothing more")
    func openTwice() {
        let flow = makeFlow()
        flow.open()
        let cover = tabs.fullScreenCoverCoordinator
        flow.open()
        #expect(tabs.fullScreenCoverCoordinator === cover)
    }
    
    // MARK: An interrupted start
    
    @Test("When Witly is opened again, the page that finishes it comes once the homeserver has answered")
    func resume() async {
        start.state = .begun
        start.looks = [.connection, .busy, nil]
        let flow = makeFlow()
        flow.resume()
        await flow.looking?.value
        #expect(start.looks.isEmpty)
        #expect(flow.isOpen)
        #expect(model?.page == .unfinished)
        #expect(model?.signIn.isWorking == false, "Nothing is asked before \"Finish\"")
    }
    
    @Test("Without an answer the app stays usable, and it is looked at again the next time")
    func resumeWithoutAnswer() async {
        start.state = .begun
        start.looks = Array(repeating: .connection, count: 10)
        let flow = makeFlow()
        flow.resume()
        await flow.looking?.value
        #expect(!flow.isOpen)
        
        flow.resume()
        await flow.looking?.value
        #expect(flow.isOpen)
    }
    
    @Test("If nothing is left to finish, no page opens", arguments: [false, true])
    func nothingLeft(wasFinishedElsewhere: Bool) async {
        if wasFinishedElsewhere {
            start.state = .begun
            start.looks = [.recoveredElsewhere]
            start.stateAfterLook = .some(nil)
        }
        let flow = makeFlow()
        flow.resume()
        await flow.looking?.value
        #expect(!flow.isOpen)
        #expect(start.hasLookedAgain == wasFinishedElsewhere)
    }
    
    @Test("It waits while something is open that has to stay")
    func noRoom() async {
        start.state = .begun
        hasRoom = false
        let flow = makeFlow()
        flow.resume()
        await flow.looking?.value
        #expect(!flow.isOpen)
        hasRoom = true
        flow.resume()
        await flow.looking?.value
        #expect(flow.isOpen)
    }
    
    // MARK: The page Recovery code
    
    @Test("\"Finish\" on the page Recovery code opens the page that finishes it, or says why not",
          arguments: [(WitlyStartFresh.Reason?.none, WitlyStartFreshModel.Problem?.none), (.some(.connection), .some(.noConnection)), (.some(.busy), .some(.notConfirmed))])
    func finish(reason: WitlyStartFresh.Reason?, problem: WitlyStartFreshModel.Problem?) async {
        start.state = .begun
        start.looks = [reason]
        let flow = makeFlow()
        let answer = await withCheckedContinuation { answer in
            WitlyStartFreshFlow.requests.send(.init(userID: userID) { answer.resume(returning: $0) })
        }
        #expect(answer == problem)
        #expect(flow.isOpen == (problem == nil))
    }
    
    @Test("Another account's page opens nothing here")
    func otherAccount() {
        start.state = .begun
        let flow = makeFlow()
        WitlyStartFreshFlow.requests.send(.init(userID: "@other:example.com") { _ in })
        #expect(!flow.isOpen)
        #expect(!start.hasLookedAgain)
    }
    
    // MARK: The end
    
    @Test("What was tapped below the new code is remembered", arguments: [true, false])
    func end(isCodeKept: Bool) async throws {
        let flow = makeFlow()
        flow.open()
        let model = try #require(model)
        model.goOn()
        model.begin()
        await model.task?.value
        model.submitSignIn()
        await model.task?.value
        model.confirm()
        await model.run?.value
        #expect(model.page == .done)
        
        let key = "witly.code_reminder.\(userID)"
        model.finish(isCodeKept: isCodeKept)
        // "I've saved it" is written a moment later.
        for _ in 0..<1000 where defaults.data(forKey: key) == nil {
            await Task.yield()
        }
        let memory = try JSONDecoder().decode(WitlyCodeReminder.Memory.self, from: #require(defaults.data(forKey: key)))
        #expect(memory.isKept == isCodeKept)
        #expect(memory.isDue == !isCodeKept)
        #expect(!flow.isOpen)
        #expect(tabs.fullScreenCoverCoordinator == nil)
        #expect(ends == [.done(isCodeKept: isCodeKept)])
    }
    
    @Test("\"Continue\" after a start on another device closes the pages, and Cancel says nothing in Chats either")
    func startedElsewhere() async throws {
        let flow = makeFlow()
        flow.open()
        let model = try #require(model)
        model.stand(on: .startedElsewhere)
        model.goOn()
        #expect(!flow.isOpen)
        #expect(ends == [.startedElsewhere])
        
        flow.open()
        self.model?.close()
        #expect(ends == [.startedElsewhere, .closed])
        await waitForNotice()
        #expect(!notice.isShown)
    }
    
    @Test("\"Try again\" after a change on another device closes the pages too")
    func changed() throws {
        tabs.setFullScreenCoverCoordinator(firstPages)
        let flow = makeFlow()
        flow.open()
        try #require(model).standAfterChange()
        model?.tryAgain()
        #expect(!flow.isOpen)
        #expect(tabs.fullScreenCoverCoordinator === firstPages)
        #expect(ends == [.changed])
        #expect(start.runs == 0)
    }
    
    // MARK: - Private
    
    /// Long enough for one that would come.
    private func waitForNotice() async {
        for _ in 0..<200 where !notice.isShown {
            await Task.yield()
        }
    }
    
    private func makeFlow() -> WitlyStartFreshFlow {
        WitlyStartFreshFlow(startFresh: start, userID: userID, tabs: tabs, firstPages: firstPages,
                            phoneConfirmed: phoneConfirmed.eraseToAnyPublisher(), retryDelay: .milliseconds(1), defaults: defaults, notice: notice,
                            makeModel: { [unowned self] startFresh, onEnd in
                                let model = WitlyStartFreshModel(startFresh: startFresh, accountService: WitlyFreshAccountStandIn(),
                                                                 signInService: WitlyFreshSignInStandIn(),
                                                                 actions: .init(loadApps: { nil }, isOwner: { true }, askLogOut: { _, _ in }), onEnd: onEnd)
                                self.model = model
                                return model
                            }, makeRoom: { [unowned self] in hasRoom }, onEnd: { [unowned self] in ends.append($0) })
    }
}
