//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
@testable import ElementX
import SwiftUI
import Testing

/// Every person and chat is invented, and no other app is really opened.
struct WitlyOtherAppTests {
    private let priya = WitlyMadeUp.chats[0]
    
    // MARK: - What is known about the apps
    
    @Test("Every app that Witly connects is in the table once, and none else")
    func everyAppIsKnown() {
        #expect(WitlyOtherApp.all.map(\.platform) == WitlyPlatformIdentity.selectable)
        for app in WitlyOtherApp.all {
            #expect(URL(string: app.address)?.scheme == app.scheme)
        }
    }
    
    @Test("iOS is told in advance about exactly the apps that are looked for")
    func queriedSchemes() throws {
        let schemes = try #require(Bundle.main.object(forInfoDictionaryKey: "LSApplicationQueriesSchemes") as? [String])
        #expect(schemes.sorted() == WitlyOtherApp.all.filter(\.canBeChecked).map(\.scheme).sorted())
    }
    
    // MARK: - Installed or not
    
    @Test(arguments: [(WitlyPlatformIdentity.whatsapp, "WhatsApp"), (.instagram, "Instagram"), (.slack, "Slack")])
    func words(platform: WitlyPlatformIdentity, name: String) throws {
        let link = try #require(WitlyOtherAppLink(platform: platform, opener: FakePhone(installed: [platform]).opener))
        #expect(link.isInstalled)
        #expect(link.title == "Open \(name)")
        #expect(link.note == "Opens \(name), not this chat.")
    }
    
    @Test
    func onlyTheAppOfTheChatCounts() throws {
        let phone = FakePhone(installed: [.instagram])
        let link = try #require(WitlyOtherAppLink(platform: .whatsapp, opener: phone.opener))
        #expect(!link.isInstalled)
        #expect(WitlyOtherAppLink(platform: .unknown, opener: phone.opener) == nil)
    }
    
    @Test("An app that is installed or deleted meanwhile is noticed when Witly is in front again")
    func installedMeanwhile() throws {
        let phone = FakePhone(installed: [])
        let notifications = NotificationCenter()
        let link = try #require(WitlyOtherAppLink(platform: .whatsapp, opener: phone.opener, notificationCenter: notifications))
        #expect(!link.isInstalled)
        
        phone.installed = [.whatsapp]
        notifications.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        #expect(link.isInstalled)
        
        phone.installed = []
        notifications.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        #expect(!link.isInstalled)
    }
    
    // MARK: - Opening
    
    @Test
    func twoQuickTapsOpenItOnce() async throws {
        let phone = FakePhone(installed: [.whatsapp])
        let link = try #require(WitlyOtherAppLink(platform: .whatsapp, opener: phone.opener))
        // The second tap comes while the app is still opening.
        phone.whileOpening = { await link.open() }
        await link.open()
        #expect(phone.opened == [.whatsapp])
        
        // Back in Witly.
        phone.whileOpening = nil
        await link.open()
        #expect(phone.opened == [.whatsapp, .whatsapp])
    }
    
    @Test("The button goes if the app turns out not to be there")
    func openingFails() async throws {
        let phone = FakePhone(installed: [.slack])
        let link = try #require(WitlyOtherAppLink(platform: .slack, opener: phone.opener))
        phone.installed = []
        await link.open()
        #expect(phone.opened.isEmpty)
        #expect(!link.isInstalled)
    }
    
    // MARK: - Where it stands
    
    @Test
    func chatInfoHasTheAppOfItsChat() {
        for chat in WitlyMadeUp.chats {
            let info = WitlyMadeUpChatInfo(chat: chat, opener: FakePhone(installed: [chat.platform]).opener)
            #expect(info.model.otherApp?.isInstalled == true)
        }
        #expect(WitlyMadeUpChatInfo(chat: priya, opener: FakePhone(installed: []).opener).model.otherApp?.isInstalled == false)
        #expect(WitlyMadeUpChatInfo(chat: priya, platform: .unknown).model.otherApp == nil)
    }
    
    @Test("It takes the place of calls only with the new chat info, and in a chat from another app")
    func inPlaceOfCalls() {
        let clientProxy = WitlyMadeUp.sessionWithPriya.clientProxy
        let opener = FakePhone(installed: []).opener
        // Also without the app, as nobody there can be called.
        #expect(WitlyOtherAppLink.inPlaceOfCalls(inRoom: priya.id, clientProxy: clientProxy, isOn: true, opener: opener)?.isInstalled == false)
        #expect(WitlyOtherAppLink.inPlaceOfCalls(inRoom: priya.id, clientProxy: clientProxy, isOn: false, opener: opener) == nil)
        #expect(WitlyOtherAppLink.inPlaceOfCalls(inRoom: nil, clientProxy: clientProxy, isOn: true, opener: opener) == nil)
        #expect(WitlyOtherAppLink.inPlaceOfCalls(inRoom: "!nobody:example.com", clientProxy: clientProxy, isOn: true, opener: opener) == nil)
    }
    
    @Test("While the switch is off, the pages of a person keep today's buttons to call")
    func personPagesAreUnchanged() async throws {
        let member = RoomMemberDetailsScreenViewModel(userID: WitlyMadeUp.priya.id, roomProxy: WitlyMadeUp.chats[1].roomProxy,
                                                      userSession: WitlyMadeUp.sessionWithPriya, analytics: AnalyticsServiceMock(.init()),
                                                      userIndicatorController: UserIndicatorControllerMock())
        try await deferFulfillment(member.context.$viewState) { $0.dmRoomID != nil }.fulfill()
        #expect(member.context.viewState.witlyOtherApp == nil)
    }
    
    @Test("The made-up page of a person from WhatsApp doesn't offer to verify them")
    func madeUpPersonInGroup() async throws {
        let member = WitlyMadeUp.personInGroup
        try await deferFulfillment(member.context.$viewState) { $0.memberDetails != nil && $0.verificationState == .notVerified }.fulfill()
        #expect(member.context.viewState.memberDetails?.name == "Priya")
        #expect(!member.context.viewState.showVerifyIdentitySection)
    }
    
    // MARK: - Calls in the top bar of a chat
    
    @Test("A running call can be joined in every look, and the redesign has no button to start one")
    func runningCall() {
        let running = WitlyMadeUpOpenChat(priya, hasCall: true).room.context.viewState
        #expect(running.hasOngoingCall && running.canJoinCall)
        #expect(running.witlyShowsCallControls(isNewLook: true))
        #expect(running.witlyShowsCallControls(isNewLook: false))
        
        let quiet = WitlyMadeUpOpenChat(priya).room.context.viewState
        #expect(!quiet.witlyShowsCallControls(isNewLook: true))
        #expect(quiet.witlyShowsCallControls(isNewLook: false))
        
        // The user is in it already.
        var joined = running
        joined.isParticipatingInOngoingCall = true
        #expect(!joined.witlyShowsCallControls(isNewLook: true))
        #expect(!joined.witlyShowsCallControls(isNewLook: false))
    }
}

private final class FakePhone {
    var installed: Set<WitlyPlatformIdentity>
    var whileOpening: (() async -> Void)?
    private(set) var opened = [WitlyPlatformIdentity]()
    
    var opener: WitlyAppOpener {
        .init { self.installed.contains($0.platform) } open: { app in
            await self.whileOpening?()
            guard self.installed.contains(app.platform) else { return false }
            self.opened.append(app.platform)
            return true
        }
    }
    
    init(installed: Set<WitlyPlatformIdentity>) {
        self.installed = installed
    }
}
#endif
