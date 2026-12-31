//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// The Make sheet over a chat, filled in for a meme. The subclasses show its other states.
class WitlyMadeUpMakeScreen: WitlyMadeUpScreen {
    override class var name: String {
        "make"
    }
    
    /// Nil for the usual ones.
    var creditsLeft: Int? {
        nil
    }
    
    var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), kind: .meme, prompt: "Jonah taking the stage. “Just one song.” Six minutes later…",
              lettering: "JUST ONE SONG…")
    }
    
    var quote: String? {
        nil
    }
    
    /// Not from Ask Witly.
    var isInChat: Bool {
        true
    }
    
    var showsOptions: Bool {
        false
    }
    
    /// Through `WitlyCreateScreen`, as Ask Witly opens it.
    var opensAsInApp: Bool {
        false
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        // With the link to popular memes and GIFs.
        var answers = super.answers.merging(WitlyMadeUp.popularAnswers) { $1 }
        if let creditsLeft {
            answers["GET /ai/credits"] = .init("""
            {"tokens_allocated": 50000, "tokens_remaining": \(creditsLeft), "reset_period": "month", "last_reset_at": "2026-12-01T00:00:00Z"}
            """)
        }
        return answers
    }
    
    override var view: AnyView {
        let assistant = WitlyMadeUp.assistant(clientProxy: WitlyMadeUp.clientProxy)
        let form = WitlyMakeForm(draft: draft, store: assistant.creations, credits: assistant.credits)
        return AnyView(WitlyMadeUpMakeView(screen: self, assistant: assistant, form: form))
    }
    
    /// Brings the form into the state to show.
    func prepare(_ form: WitlyMakeForm) async { }
}

final class WitlyMadeUpMakeFromMessageScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-message"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), kind: .meme)
    }
    
    override var quote: String? {
        WitlyMadeUp.chats[0].messages.last?.text
    }
}

final class WitlyMadeUpMakePictureScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-picture"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .inbox, prompt: "Jonah on stage at karaoke, tiny crowd, huge red cape.")
    }
    
    override var isInChat: Bool {
        false
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        form.showsSum = true
    }
}

/// Today's tool, and the Make sheet with `WITLY_MAKE=1`.
final class WitlyMadeUpMakeFromAskScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-ask"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .inbox)
    }
    
    override var isInChat: Bool {
        false
    }
    
    override var opensAsInApp: Bool {
        true
    }
}

final class WitlyMadeUpMakeFromPhotoScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-photo"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), prompt: "Put him on a bigger stage", photos: [.preview(.systemTeal)], needsPhoto: true)
    }
}

final class WitlyMadeUpMakeOptionsScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-options"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .inbox, prompt: "Jonah on stage at karaoke, tiny crowd, huge red cape.", photos: [.preview(.systemTeal), .preview(.systemOrange)])
    }
    
    override var showsOptions: Bool {
        true
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        form.content.isAgreed = true
    }
}

class WitlyMadeUpMakeVideoScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-video"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .inbox, kind: .video, prompt: "The spotlight swings onto Jonah as his red cape flies up.")
    }
    
    override var isInChat: Bool {
        false
    }
    
    override var showsOptions: Bool {
        true
    }
}

final class WitlyMadeUpMakeLargeShareScreen: WitlyMadeUpMakeVideoScreen {
    override class var name: String {
        "make-large"
    }
    
    override var creditsLeft: Int? {
        50000
    }
    
    override var showsOptions: Bool {
        false
    }
}

final class WitlyMadeUpMakeShortScreen: WitlyMadeUpMakeVideoScreen {
    override class var name: String {
        "make-short"
    }
    
    override var creditsLeft: Int? {
        10000
    }
    
    override var showsOptions: Bool {
        false
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        form.showsSum = true
    }
}

/// The price changed while it was open, and Make was tapped.
final class WitlyMadeUpMakeNewPriceScreen: WitlyMadeUpMakeVideoScreen {
    override class var name: String {
        "make-price"
    }
    
    override var showsOptions: Bool {
        false
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["POST /create": .init(#"{"detail": {"code": "price_first", "message": "m", "credits": 17500, "seconds": 5}}"#, status: 409)]) { $1 }
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        _ = await form.make()
    }
}

/// Too many letters in the words.
final class WitlyMadeUpMakeTooLongScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-long"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), kind: .meme, prompt: "Jonah taking the stage. “Just one song.” Six minutes later…",
              lettering: "JUST ONE SONG, HE SAID, AND SIX MINUTES LATER WE WERE ALL STILL STANDING THERE")
    }
}

/// A scene of several lines, and a price that takes several too. On an iPhone SE there is no room for both above the keyboard.
final class WitlyMadeUpMakeSceneScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-scene"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), kind: .meme, prompt: "Jonah on stage at karaoke, tiny crowd, huge red cape. Priya covers her eyes, laughing.",
              lettering: "JUST ONE SONG")
    }
    
    override var creditsLeft: Int? {
        3000
    }
}

/// A description that is longer than the room above the keyboard, and more is typed: at its end, or in its middle with `WITLY_MIDDLE=1`.
final class WitlyMadeUpMakeTypingScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-typing"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .inbox, prompt: """
        Jonah on stage at karaoke, tiny crowd, huge red cape. Behind him a curtain with gold stars, and one spotlight that is a little too bright. \
        Priya is in the front row and covers her eyes, laughing. Everyone else holds up a phone.
        """)
    }
    
    override var showsOptions: Bool {
        true
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        Task {
            // Once the sheet is up.
            try? await Task.sleep(for: .seconds(2))
            let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            guard let field = windows.flatMap(textViews).first else { return }
            field.becomeFirstResponder()
            try? await Task.sleep(for: .seconds(2))
            let middle = WitlyRedesign.isOn("WITLY_MIDDLE") ? (field.text as NSString).range(of: " Priya").location : NSNotFound
            field.selectedRange = .init(location: middle == NSNotFound ? (field.text as NSString).length : middle, length: 0)
            for word in "He sings the last line twice and points at the door.".split(separator: " ") {
                field.insertText(" " + word)
                try? await Task.sleep(for: .seconds(0.3))
            }
        }
    }
    
    private func textViews(in view: UIView) -> [UITextView] {
        [view as? UITextView].compactMap(\.self) + view.subviews.flatMap(textViews)
    }
}

/// A card with a text of today's app.
final class WitlyMadeUpMakeLimitScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-limit"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["POST /create": .init(#"{"detail": {"code": "daily_limit", "message": "m"}}"#, status: 429)]) { $1 }
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        _ = await form.make()
    }
}

/// Two are already being made, and Make was tapped.
final class WitlyMadeUpMakeBusyScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-busy"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["POST /create": .init(#"{"detail": {"code": "still_busy", "message": "m"}}"#, status: 429)]) { $1 }
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        _ = await form.make()
    }
}

/// The server says that there aren't enough credits, though the balance looks fine.
final class WitlyMadeUpMakeFewCreditsScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-few"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["POST /create": .init(#"{"detail": {"code": "credit_exceeded", "message": "m"}}"#, status: 402)]) { $1 }
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        _ = await form.make()
    }
}

/// The connection was lost while it was ordered, so it isn't known whether it was.
class WitlyMadeUpMakeLostScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-lost"
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        WitlyMadeUpServer.answers.withLock {
            $0["POST /create"] = .init("{}", status: 504)
            $0["GET /create"] = .init("{}", status: 504)
        }
        _ = await form.make()
    }
}

/// Then Cancel was tapped, which couldn't be sent either.
final class WitlyMadeUpMakeNotCancelledScreen: WitlyMadeUpMakeLostScreen {
    override class var name: String {
        "make-cancel"
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        await super.prepare(form)
        _ = await form.cancel()
    }
}

/// It was done by the time Cancel was tapped.
final class WitlyMadeUpMakeAlreadyMadeScreen: WitlyMadeUpMakeLostScreen {
    override class var name: String {
        "make-made"
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        await super.prepare(form)
        let made = #"{"id": "made", "kind": "meme", "status": "done", "prompt": "\#(draft.prompt)", "lettering": "\#(draft.lettering)", "credits": 1000, "created_at": "2026-12-30T09:00:00Z"}"#
        WitlyMadeUpServer.answers.withLock {
            $0["GET /create"] = .init(WitlyMadeUp.createAnswer.replacing(#""creations": []"#, with: #""creations": [\#(made)]"#))
        }
        _ = await form.cancel()
    }
}

/// It was opened without a connection.
final class WitlyMadeUpMakeOfflineScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-offline"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /create": .init("{}", status: 504)]) { $1 }
    }
}

final class WitlyMadeUpMakeNoCreditsScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-credits"
    }
    
    override var creditsLeft: Int? {
        0
    }
}

/// Nothing can be made now.
final class WitlyMadeUpMakeOffScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-off"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /create": #"{"creations": [], "kinds": [], "kind_details": []}"#]) { $1 }
    }
}

private struct WitlyMadeUpMakeView: View {
    let screen: WitlyMadeUpMakeScreen
    let assistant: WitlyAssistant
    let form: WitlyMakeForm
    
    @State private var isPresented = false
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        VStack(alignment: .leading, spacing: WitlyTokens.Space.betweenBubbles) {
            if screen.isInChat {
                ForEach(WitlyMadeUp.chats[0].messages) { message in
                    Text(message.text)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 13)
                        .background(message.sender == nil ? accent.bubble : WitlyTokens.input, in: .rect(cornerRadius: WitlyTokens.Radius.bubble))
                        .frame(maxWidth: .infinity, alignment: message.sender == nil ? .trailing : .leading)
                }
            } else {
                Text(UntranslatedL10n.screenWitlyAskTitle)
                    .font(WitlyTokens.Fonts.askTitle)
            }
            Spacer()
        }
        .font(WitlyTokens.Fonts.body)
        .foregroundStyle(WitlyTokens.ink)
        .padding(WitlyTokens.Space.chatEdge)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(screen.isInChat ? WitlyTokens.Chat.wall : WitlyTokens.paper)
        .task {
            await assistant.refresh()
            await screen.prepare(form)
            isPresented = true
        }
        .sheet(isPresented: $isPresented) {
            Group {
                if screen.opensAsInApp {
                    WitlyCreateScreen(assistant: assistant, onMade: { _ in }, draft: screen.draft)
                } else {
                    WitlyMakeSheet(assistant: assistant, form: form, isInChat: screen.isInChat, quote: screen.quote, showsOptions: screen.showsOptions,
                                   onMade: { _ in })
                }
            }
            // Its end, for a picture of large text.
            .defaultScrollAnchor(WitlyRedesign.isOn("WITLY_END") ? .bottom : nil)
        }
    }
}
#endif
