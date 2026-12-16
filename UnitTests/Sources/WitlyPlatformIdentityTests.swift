//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Testing

struct WitlyPlatformIdentityTests {
    private let own = "@me:witly.test"
    
    @Test
    func portalCreatedByBotAndMarkedFunctionalIsKnown() {
        #expect(classify(["@whatsappbot:witly.test"], ["@whatsappbot:witly.test"]) == .whatsapp)
        #expect(classify(["@instagrambot:witly.test"], ["@instagrambot:witly.test"]) == .instagram)
    }
    
    @Test
    func managementRoomWithoutFunctionalMarkerIsUnknown() {
        #expect(classify(["@whatsappbot:witly.test"], []) == .unknown)
    }
    
    @Test
    func missingOrLegacyEvidenceIsUnknown() {
        #expect(classify([], ["@whatsappbot:witly.test"]) == .unknown)
        #expect(classify([], []) == .unknown)
        #expect(classify(["@me:witly.test"], ["@me:witly.test"]) == .unknown)
    }
    
    @Test
    func botOnAnotherHomeserverOrLookalikeIsUnknown() {
        #expect(classify(["@whatsappbot:evil.test"], ["@whatsappbot:evil.test"]) == .unknown)
        #expect(classify(["@whatsappbot2:witly.test"], ["@whatsappbot2:witly.test"]) == .unknown)
        #expect(classify(["@whatsappbot:witly.test"], ["@whatsapp_123:witly.test"]) == .unknown)
    }
    
    @Test
    func perBridgeBotsWithAnEightHexSuffixAreRecognised() {
        let slack = "@slackbot-1a2b3c4d:witly.test"
        #expect(classify([slack], [slack]) == .slack)
        #expect(classify(["@whatsappbot-0f9e8d7c:witly.test"], ["@whatsappbot-0f9e8d7c:witly.test"]) == .whatsapp)
        #expect(aiAvailability(creators: [slack], serviceMembers: []) == .blockedSlack)
        // Only the generated shape counts: wrong length, uppercase, non-hex or another server never match.
        for lookalike in ["@slackbot-1a2b3c:witly.test", "@slackbot-1A2B3C4D:witly.test", "@slackbot-1a2b3c4g:witly.test",
                          "@slackbot-1a2b3c4d5:witly.test", "@slackbot-:witly.test", "@slackbot-1a2b3c4d:evil.test"] {
            #expect(classify([lookalike], [lookalike]) == .unknown)
        }
    }
    
    @Test
    func bridgeIdentityCoversSlackGhostsAndEveryBotShape() {
        #expect(WitlyBridgeIdentity.isBridgeGhost(userID: "@slack_t0atvm1mz-uslackbot:witly.test"))
        #expect(WitlyBridgeIdentity.isBridgeBot(userID: "@slackbot:witly.test"))
        #expect(WitlyBridgeIdentity.isBridgeBot(userID: "@instagrambot-1a2b3c4d:witly.test"))
        #expect(!WitlyBridgeIdentity.isBridgeBot(userID: "@slackbot2:witly.test"))
        #expect(!WitlyBridgeIdentity.isBridgeIdentity(userID: "@me:witly.test"))
    }
    
    @Test
    func slackNeedsTheExactSameServerBotAsCreatorAndFunctionalMember() {
        let bot = "@slackbot:witly.test"
        #expect(classify([bot], [bot]) == .slack)
        #expect(classify([bot], []) == .unknown)
        #expect(classify([], [bot]) == .unknown)
        #expect(classify(["@slackbot:evil.test"], ["@slackbot:evil.test"]) == .unknown)
        #expect(classify([bot], [bot], isSpace: true) == .unknown)
    }
    
    @Test
    func slackIsNeverInferredFromGhostsLookalikesOrOtherBots() {
        let bot = "@slackbot:witly.test"
        #expect(classify([bot], ["@slack_T1-U1:witly.test"]) == .unknown)
        #expect(classify(["@slackbot2:witly.test"], ["@slackbot2:witly.test"]) == .unknown)
        #expect(classify([bot, "@whatsappbot:witly.test"], [bot]) == .unknown)
        #expect(classify([bot], [bot, "@whatsappbot:witly.test"]) == .unknown)
        #expect(classify(["@whatsappbot:witly.test"], ["@whatsappbot:witly.test", bot]) == .unknown)
    }
    
    @Test
    func slackIsOfferedInTheFilterWithItsOwnMark() {
        #expect(WitlyPlatformIdentity.selectable == [.whatsapp, .instagram, .slack])
        #expect(WitlyPlatformIdentity.slack.displayName == "Slack")
        #expect(WitlyPlatformIdentity.slack.assetName == "WitlySlackMark")
    }
    
    @Test
    func spacesAreUnknown() {
        #expect(classify(["@whatsappbot:witly.test"], ["@whatsappbot:witly.test"], isSpace: true) == .unknown)
    }
    
    @Test
    func conflictingPlatformEvidenceIsUnknown() {
        #expect(classify(["@whatsappbot:witly.test", "@instagrambot:witly.test"],
                         ["@whatsappbot:witly.test"]) == .unknown)
        #expect(classify(["@whatsappbot:witly.test"],
                         ["@whatsappbot:witly.test", "@instagrambot:witly.test"]) == .unknown)
    }
    
    @Test
    func invalidOwnUserIDIsUnknown() {
        #expect(WitlyPlatformIdentity.classify(creators: ["@whatsappbot:witly.test"],
                                               serviceMembers: ["@whatsappbot:witly.test"],
                                               isSpace: false,
                                               ownUserID: "me") == .unknown)
    }
    
    // MARK: - AI policy
    
    @Test
    func slackBotEvidenceInEitherListBlocksAI() {
        let bot = "@slackbot:witly.test"
        #expect(aiAvailability(creators: [bot], serviceMembers: [bot]) == .blockedSlack)
        #expect(aiAvailability(creators: [bot], serviceMembers: []) == .blockedSlack)
        #expect(aiAvailability(creators: [], serviceMembers: [bot]) == .blockedSlack)
        #expect(aiAvailability(creators: ["@slackbot:witly.test", "@whatsappbot:witly.test"], serviceMembers: []) == .blockedSlack)
    }
    
    @Test
    func resolvedNonSlackRoomsKeepAI() {
        #expect(aiAvailability(creators: ["@whatsappbot:witly.test"], serviceMembers: ["@whatsappbot:witly.test"]) == .allowed)
        #expect(aiAvailability(creators: ["@instagrambot:witly.test"], serviceMembers: ["@instagrambot:witly.test"]) == .allowed)
        #expect(aiAvailability(creators: [own], serviceMembers: []) == .allowed)
        // Another server's "slackbot" is not this account's bridge.
        #expect(aiAvailability(creators: ["@slackbot:other.test"], serviceMembers: ["@slackbot:other.test"]) == .allowed)
    }
    
    @Test
    func missingEvidenceOrOwnUserIDLeavesAIOff() {
        #expect(WitlyAIPolicy.availability(evidence: nil, ownUserID: own) == .unresolved)
        #expect(aiAvailability(creators: [], serviceMembers: [], ownUserID: "") == .unresolved)
        #expect(!WitlyAIAvailability.unresolved.isAllowed)
        #expect(!WitlyAIAvailability.blockedSlack.isAllowed)
    }
    
    @Test
    func everyGenerationEntryPointIsGuardedWhileAIIsOff() {
        let availability = CurrentValueSubject<WitlyAIAvailability, Never>(.blockedSlack)
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: "!r:witly.test",
                                                      timelineController: TimelineControllerMock(.init(timelineItems: [])),
                                                      apiClient: AGChatAPIClient(session: WitlySession()),
                                                      styleControlsStore: WitlyStyleControlsStore(clientProxy: ClientProxyMock(.init())),
                                                      availability: availability.eraseToAnyPublisher())
        
        #expect(viewModel.state.phase == .unavailable)
        
        viewModel.generate()
        viewModel.regenerate()
        viewModel.generate(customIntent: "hello")
        viewModel.openWitly()
        #expect(viewModel.state.phase == .unavailable)
        #expect(!viewModel.isPanelPresented)
        
        availability.send(.allowed)
        #expect(viewModel.state.phase == .idle)
        viewModel.openWitly()
        #expect(viewModel.isPanelPresented)
        availability.send(.blockedSlack)
        #expect(!viewModel.isPanelPresented)
        availability.send(.unresolved)
        #expect(viewModel.state.phase == .unavailable)
        viewModel.stop()
    }
    
    // MARK: - Helpers
    
    private func aiAvailability(creators: [String], serviceMembers: [String], ownUserID: String? = nil) -> WitlyAIAvailability {
        WitlyAIPolicy.availability(evidence: WitlyPlatformEvidence(id: "!r:witly.test", creators: creators, serviceMembers: serviceMembers, isSpace: false),
                                   ownUserID: ownUserID ?? own)
    }
    
    private func classify(_ creators: [String], _ serviceMembers: [String], isSpace: Bool = false) -> WitlyPlatformIdentity {
        .classify(creators: creators, serviceMembers: serviceMembers, isSpace: isSpace, ownUserID: own)
    }
}
