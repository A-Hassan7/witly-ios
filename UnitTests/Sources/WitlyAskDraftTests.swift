//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

/// What was typed to Ask Witly and not sent.
final class WitlyAskDraftTests {
    private let userID = "@me:example.com"
    private let sam = WitlyAskScope.room(id: "!sam:example.com")
    private let directory = URL.temporaryDirectory.appending(component: UUID().uuidString)
    
    deinit {
        try? FileManager.default.removeItem(at: directory)
    }
    
    @Test("What is typed is there again after the app was closed, in the place it was typed")
    func afterClosing() {
        let before = makeAssistant()
        before.conversation(for: .inbox).text = "Who is"
        before.conversation(for: sam).text = "When does Sam land?"
        
        let after = makeAssistant()
        #expect(after.conversation(for: .inbox).text == "Who is")
        #expect(after.conversation(for: sam).text == "When does Sam land?")
        #expect(after.conversation(for: .room(id: "!mum:example.com")).text.isEmpty)
    }
    
    @Test("What is sent or emptied isn't kept")
    func afterSending() {
        let before = makeAssistant()
        before.conversation(for: .inbox).text = "Who is in?"
        before.conversation(for: .inbox).send()
        before.conversation(for: sam).text = "When"
        before.conversation(for: sam).text = ""
        
        #expect(makeAssistant().conversation(for: .inbox).text.isEmpty)
        #expect(makeAssistant().conversation(for: sam).text.isEmpty)
        #expect(files.isEmpty)
    }
    
    @Test("Deleting all past questions also takes what was typed in a place that wasn't opened since")
    func afterDeletingAll() async throws {
        makeAssistant().conversation(for: sam).text = "When does Sam land?"
        let assistant = makeAssistant()
        try await assistant.deleteAllConversations()
        
        #expect(assistant.conversation(for: sam).text.isEmpty)
        #expect(files.isEmpty)
    }
    
    @Test("Making Witly forget takes what was typed")
    func afterForgetting() async {
        makeAssistant().conversation(for: sam).text = "When does Sam land?"
        let knows = WitlyKnows.inert()
        let assistant = makeAssistant(knows: knows)
        await knows.loader.onForgotten()
        
        #expect(assistant.conversation(for: sam).text.isEmpty)
        #expect(files.isEmpty)
    }
    
    @Test("Switching Witly off in a chat takes what was typed there, whether its page is open or not", arguments: [true, false])
    func afterSwitchingOff(isOpen: Bool) {
        let mum = WitlyAskScope.room(id: "!mum:example.com")
        let before = makeAssistant()
        before.conversation(for: .inbox).text = "Who is in?"
        before.conversation(for: sam).text = "When does Sam land?"
        before.conversation(for: mum).text = "When is dinner?"
        
        let assistant = isOpen ? before : makeAssistant()
        assistant.knows.loader.chatsOff.changed("!sam:example.com", isOff: true)
        assistant.knows.loader.chatsOff.changed("!sam:example.com", isOff: false)
        
        for assistant in [assistant, makeAssistant()] {
            #expect(assistant.conversation(for: sam).text.isEmpty)
            #expect(assistant.conversation(for: .inbox).text == "Who is in?")
            #expect(assistant.conversation(for: mum).text == "When is dinner?")
        }
    }
    
    @Test("What was typed in a chat that is off goes when the app starts, also without a connection")
    func afterStartingWithAChatOff() {
        makeAssistant().conversation(for: sam).text = "When does Sam land?"
        let knows = WitlyKnows.inert()
        knows.loader.chatsOff.changed("!sam:example.com", isOff: true)
        _ = makeAssistant(knows: knows)
        
        #expect(files.isEmpty)
    }
    
    @Test("A file that can't be read goes too")
    func anUnreadableFile() async throws {
        makeAssistant().conversation(for: sam).text = "When does Sam land?"
        let file = try directory.appending(component: #require(files.first))
        try Data("not readable".utf8).write(to: file)
        try await makeAssistant().deleteAllConversations()
        
        #expect(files.isEmpty)
    }
    
    @Test("A sign-out takes what was typed, and a page that is still open brings nothing back")
    func afterSigningOut() {
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.text = "Who is in?"
        WitlyAskDrafts(userID: "@other:example.com", directory: directory).keep("Hello", for: .inbox)
        
        WitlyAskDrafts.remove(userID: userID, from: directory)
        conversation.text = "Who is in? And"
        
        #expect(makeAssistant().conversation(for: .inbox).text.isEmpty)
        #expect(WitlyAskDrafts(userID: "@other:example.com", directory: directory).text(for: .inbox) == "Hello")
        #expect(files.count == 1)
    }
    
    private var files: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))) ?? []
    }
    
    private func makeAssistant(knows: WitlyKnows = .inert()) -> WitlyAssistant {
        WitlyAssistant(askService: WitlyPreviewAskService(), creationService: WitlyPreviewCreationService(),
                       historyService: WitlyPreviewAskHistoryService(), loadCredits: { throw CancellationError() },
                       sources: WitlyPreviewSourceLoader(), knows: knows,
                       askDrafts: .init(userID: userID, directory: directory))
    }
}
