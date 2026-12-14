//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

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
    
    // MARK: - Helpers
    
    private func classify(_ creators: [String], _ serviceMembers: [String], isSpace: Bool = false) -> WitlyPlatformIdentity {
        .classify(creators: creators, serviceMembers: serviceMembers, isSpace: isSpace, ownUserID: own)
    }
}
