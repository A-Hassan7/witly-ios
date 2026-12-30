//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
@testable import ElementX
import Foundation
import Testing

/// What the pages of the redesign say that remove, block and sign out. What they do is tested with today's view models.
@MainActor
struct WitlyYouSafetyPagesTests {
    // MARK: - Connected apps
    
    private func summary(_ status: WitlyPlatformStatus, removal: WitlyPlatformRemoval = .idle, canRetry: Bool = false,
                         platform: WitlyPlatform = .whatsapp, isConnectable: Bool = true) -> WitlyAppSummary {
        .init(row: .init(platform: platform, status: status, removal: removal, canRetrySetup: canRetry), isConnectable: isConnectable)
    }
    
    @Test
    func anAppSaysHowItIsDoing() {
        #expect(summary(.connected).value == "Up to date")
        #expect(summary(.disconnected).value == "Stopped")
        #expect(summary(.disconnected).title == "WhatsApp stopped")
        #expect(summary(.disconnected).action == .reconnect)
        #expect(summary(.notConfigured).value == "Connect")
        #expect(summary(.readyToLink).message == "Connect WhatsApp to see chats in your inbox.")
        #expect(summary(.needsAttention, canRetry: true).value == "Try again")
        #expect(summary(.needsAttention, canRetry: true).note == "Setup didn’t finish")
    }
    
    @Test
    func nothingIsOfferedThatCanNotBeDone() {
        // Slack never gets "Try again" after a failed setup.
        let failed = summary(.needsAttention, platform: .slack)
        #expect(failed.value == nil)
        #expect(failed.action == nil)
        #expect(failed.message == "Slack couldn't be set up. You can report this in Settings.")
        
        let unavailable = summary(.notConfigured, platform: .slack, isConnectable: false)
        #expect(unavailable.value == nil)
        #expect(unavailable.action == nil)
        #expect(unavailable.message == unavailable.note)
        #expect(unavailable.message != nil)
    }
    
    @Test
    func anAppThatIsBeingRemovedIsNotCalledUpToDate() {
        for removal in [WitlyPlatformRemoval.removing, .queued, .failed] {
            #expect(summary(.connected, removal: removal).value == nil)
            #expect(summary(.connected, removal: removal).title != "Up to date")
        }
        #expect(!summary(.connected, removal: .queued).opens)
        // It is still there, so it can be tried again.
        #expect(summary(.connected, removal: .failed).opens)
    }
    
    @Test
    func anAppWithNothingToSayOrDoHasNoPage() {
        for status in [WitlyPlatformStatus.connected, .connectedImportingHistory, .disconnected, .notConfigured, .readyToLink, .needsAttention] {
            #expect(summary(status).opens)
        }
        for status in [WitlyPlatformStatus.checking, .settingUp, .interrupted, .removing, .unknown] {
            #expect(!summary(status).opens)
            #expect(summary(status).value == nil)
            #expect(summary(status).note != nil)
        }
    }
    
    // MARK: - Blocked people
    
    @Test(arguments: [("@instagram_1001:made.up", "Robin Vale", "Robin Vale"),
                      ("@whatsapp_447700900142:made.up", "  ", "+447700900142"),
                      ("@whatsapp_447700900142:made.up", nil, "+447700900142"),
                      ("@whatsapp_447700900142:made.up", "whatsapp_447700900142", "+447700900142"),
                      // WhatsApp hides the number: this is no number, and never shown.
                      ("@whatsapp_lid-1002:made.up", nil, nil),
                      ("@instagram_17841400000:made.up", nil, nil),
                      ("@slack_t1-u2:made.up", "@slack_t1-u2:made.up", nil)] as [(String, String?, String?)])
    func aBlockedPersonHasANameOrANumberButNeverAnID(id: String, name: String?, shown: String?) {
        #expect(WitlyBlockedPeopleScreen.name(of: .init(userID: id, displayName: name)) == shown)
    }
    
    // MARK: - Account and devices
    
    @Test
    func accountCountsTheDevicesAgainAfterASignOut() async {
        let service = DevicesService()
        var parameters = WitlyMadeUp.boardParameters()
        parameters.devicesService = service
        let model = WitlyBoardModel(userSession: parameters.userSession, appSettings: parameters.appSettings, appLockService: parameters.appLockService,
                                    notificationCenter: parameters.notificationCenter, platformsService: parameters.platformsService,
                                    accountService: parameters.accountService, devicesService: parameters.devicesService,
                                    recoveryStorage: parameters.recoveryStorage)
        #expect(model.devicesText == nil)
        await model.refreshDevices()
        #expect(model.devicesText == "2 devices")
        try? await service.signOutOtherDevices()
        await model.refreshDevices()
        #expect(model.devicesText == "1 device")
        // No answer says nothing about how many there are.
        await service.fail()
        await model.refreshDevices()
        #expect(model.devicesText == "1 device")
    }
}

private actor DevicesService: WitlyDevicesService {
    private var list = [WitlyDevice(id: "one", name: "iPhone 17", lastActiveAt: nil, isThisDevice: true),
                        WitlyDevice(id: "two", name: "iPad Air", lastActiveAt: nil, isThisDevice: false)]
    private var fails = false
    
    func fail() {
        fails = true
    }
    
    func devices() async throws -> [WitlyDevice] {
        guard !fails else { throw URLError(.timedOut) }
        return list
    }
    
    func signOut(deviceID: String) async throws {
        list.removeAll { $0.id == deviceID }
    }
    
    func signOutOtherDevices() async throws {
        list.removeAll { !$0.isThisDevice }
    }
}
#endif
