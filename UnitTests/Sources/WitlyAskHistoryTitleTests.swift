//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

@MainActor
struct WitlyAskHistoryTitleTests {
    @Test("Without words, a past conversation is called by the kind of what was made",
          arguments: [("image", "Picture"), ("meme", "Meme"), ("video", "Video"), (nil, "Picture or video"), ("song", "Picture or video")] as [(String?, String)])
    func titleWithoutWords(kind: String?, expected: String) {
        #expect(conversation(title: "", kind: kind).shownTitle == expected)
    }
    
    @Test
    func wordsAreTheTitle() {
        #expect(conversation(title: "A boat at sea", kind: "video").shownTitle == "A boat at sea")
    }
    
    // MARK: - Helpers
    
    private func conversation(title: String, kind: String?) -> WitlyAskPastConversation {
        .init(id: "1", title: title, updatedAt: .now, kind: kind)
    }
}
