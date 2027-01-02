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
    
    /// Of the quoted message.
    var author: WitlyMakeAuthor? {
        quote == nil ? nil : .init(name: WitlyMadeUp.chats[0].name, userID: "@whatsapp_priya:example.com")
    }
    
    /// Those of Witly for this chat. Without them the first two pictures are the same for everybody.
    var ideas: [WitlyIdea] {
        []
    }
    
    /// Only what stands behind the sheet.
    var isInChat: Bool {
        true
    }
    
    var page: WitlyMakeSheet.Page {
        .form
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

/// Nothing is filled in yet.
class WitlyMadeUpMakeEmptyScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-empty"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), kind: .meme)
    }
}

/// Make was tapped before anything was written.
final class WitlyMadeUpMakeEarlyScreen: WitlyMadeUpMakeEmptyScreen {
    override class var name: String {
        "make-early"
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        _ = form.explainGap()
    }
}

/// Witly has ideas of its own, and the first one is filled in.
final class WitlyMadeUpMakeIdeasScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-ideas"
    }
    
    override var ideas: [WitlyIdea] {
        [.init(id: "cape", format: .meme, emoji: "🎤", words: "Just one song, he said", scene: "Jonah on stage at karaoke in a huge red cape"),
         .init(id: "moon", format: .image, emoji: "🌙", words: "The karaoke bar on the moon, with everybody in space suits", place: 1)]
    }
    
    override var draft: WitlyCreationDraft {
        .init(idea: ideas[0], scope: .room(id: WitlyMadeUp.chats[0].id))
    }
}

/// The popular memes and GIFs are switched off.
final class WitlyMadeUpMakeNoPopularScreen: WitlyMadeUpMakeEmptyScreen {
    override class var name: String {
        "make-no-popular"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /klipy": #"{"enabled": false}"#]) { $1 }
    }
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

/// The photo itself becomes the meme, with only the words on it.
final class WitlyMadeUpMakeMemePhotoScreen: WitlyMadeUpMakeScreen {
    override static var name: String {
        "make-meme-photo"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), kind: .meme, lettering: "JUST ONE SONG…", photos: [.preview(.systemTeal)])
    }
}

/// Whoever is in the photo is in the scene.
final class WitlyMadeUpMakeMemePhotoSceneScreen: WitlyMadeUpMakeScreen {
    override static var name: String {
        "make-meme-photo-scene"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), kind: .meme, prompt: "On stage at karaoke, in a huge red cape", lettering: "JUST ONE SONG…",
              photos: [.preview(.systemTeal)])
    }
}

final class WitlyMadeUpMakePhotosScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-photos"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), prompt: "Put all of them on a bigger stage",
              photos: [.preview(.systemTeal), .preview(.systemOrange), .preview(.systemIndigo)])
    }
}

/// What Change opens when the photo isn't on the server any more.
final class WitlyMadeUpMakePhotoMissingScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-photo-missing"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), prompt: "Put him on a bigger stage", missingPhotos: .one)
    }
}

/// The same with one of several photos left.
final class WitlyMadeUpMakePhotosMissingScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-photos-missing"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), prompt: "Put all of them on a bigger stage", photos: [.preview(.systemTeal)],
              missingPhotos: .several)
    }
}

/// None of several is left, so the finished picture stands in for them.
final class WitlyMadeUpMakePhotosReplacedScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-photos-replaced"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), prompt: "Put all of them on a bigger stage", photos: [.preview(.systemTeal)],
              missingPhotos: .replaced(wereSeveral: true))
    }
}

/// A video of a picture from words alone, when that picture can't be loaded.
final class WitlyMadeUpMakePictureMissingScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-picture-missing"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .inbox, kind: .video, prompt: "He waves at the crowd", missingPhotos: .finished(isMeme: false))
    }
    
    override var isInChat: Bool {
        false
    }
}

/// The same of a meme, and with nothing in the note yet.
final class WitlyMadeUpMakeMemeMissingScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-meme-missing"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .inbox, kind: .video, missingPhotos: .finished(isMeme: true))
    }
    
    override var isInChat: Bool {
        false
    }
}

/// A video from a photo, which has the shape of that photo.
final class WitlyMadeUpMakeVideoPhotoScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-video-photo"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), kind: .video, prompt: "He waves at the crowd", photos: [.preview(.systemTeal)])
    }
}

/// A description that is shorter than what stands below it with the largest text.
final class WitlyMadeUpMakeBriefScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-brief"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), kind: .video, prompt: "A cat", photos: [.preview(.systemTeal)])
    }
}

final class WitlyMadeUpMakeOptionsScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-options"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .inbox, prompt: "Jonah on stage at karaoke, tiny crowd, huge red cape.", photos: [.preview(.systemTeal), .preview(.systemOrange)])
    }
    
    override var page: WitlyMakeSheet.Page {
        .options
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
    
    override var page: WitlyMakeSheet.Page {
        .options
    }
}

final class WitlyMadeUpMakeLargeShareScreen: WitlyMadeUpMakeVideoScreen {
    override class var name: String {
        "make-large"
    }
    
    override var creditsLeft: Int? {
        50000
    }
    
    override var page: WitlyMakeSheet.Page {
        .form
    }
}

class WitlyMadeUpMakeShortScreen: WitlyMadeUpMakeVideoScreen {
    override class var name: String {
        "make-short"
    }
    
    override var creditsLeft: Int? {
        10000
    }
    
    override var page: WitlyMakeSheet.Page {
        .form
    }
}

/// The page behind the price.
final class WitlyMadeUpMakeBillShortScreen: WitlyMadeUpMakeShortScreen {
    override class var name: String {
        "make-bill-short"
    }
    
    override var page: WitlyMakeSheet.Page {
        .bill
    }
}

final class WitlyMadeUpMakeBillScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-bill"
    }
    
    override var page: WitlyMakeSheet.Page {
        .bill
    }
}

/// The price changed while it was open, and Make was tapped.
final class WitlyMadeUpMakeNewPriceScreen: WitlyMadeUpMakeVideoScreen {
    override class var name: String {
        "make-price"
    }
    
    override var page: WitlyMakeSheet.Page {
        .form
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

/// A refusal with a text of today's app, above the price.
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

/// Two are already being made.
final class WitlyMadeUpMakeBusyScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-busy"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        // Each by itself too, as the app looks after them one by one, and one that the server doesn't know is gone.
        let making = ["one", "two"].map { WitlyCreation(id: $0, kind: .image, status: .running, prompt: "Jonah on stage", createdAt: .now) }
        return super.answers.merging(WitlyMadeUp.answers(with: making)) { $1 }
    }
}

/// A photo was chosen, and it takes a while to read.
final class WitlyMadeUpMakeReadingScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-reading"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), prompt: "Put him on a bigger stage")
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        form.readPhotos([{
            try? await Task.sleep(for: .seconds(3600))
            return nil
        }])
    }
}

/// There was no connection when Make was tapped. The photo goes first, so nothing was ordered and everything can be changed. Without a
/// photo it isn't known whether the order arrived: that is `make-lost`.
final class WitlyMadeUpMakeNoSignalScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-no-signal"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .room(id: WitlyMadeUp.chats[0].id), prompt: "Put him on a bigger stage", photos: [.preview(.systemTeal)])
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var gone = WitlyMadeUpAnswer("")
        gone.isOffline = true
        return super.answers.merging(["POST /create/photos": gone]) { $1 }
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        form.content.isAgreed = true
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

/// Then the sheet was closed, which couldn't be sent either.
final class WitlyMadeUpMakeNotCancelledScreen: WitlyMadeUpMakeLostScreen {
    override class var name: String {
        "make-cancel"
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        await super.prepare(form)
        _ = await form.cancel()
    }
}

/// It was done by the time the sheet was closed.
final class WitlyMadeUpMakeAlreadyMadeScreen: WitlyMadeUpMakeLostScreen {
    override class var name: String {
        "make-made"
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        await super.prepare(form)
        var made = WitlyMadeUp.readyMeme
        made.prompt = draft.prompt
        made.lettering = draft.lettering
        let answers = WitlyMadeUp.answers(with: [made])
        WitlyMadeUpServer.answers.withLock { $0.merge(answers) { $1 } }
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
                    WitlyMakeSheet(assistant: assistant, form: form, ideas: screen.ideas, quote: screen.quote, author: screen.author, page: screen.page,
                                   library: WitlyMadeUpPhotoLibrary(access: .full)) { _ in }
                }
            }
            // Its end, for a picture of large text.
            .defaultScrollAnchor(WitlyRedesign.isOn("WITLY_END") ? .bottom : nil)
        }
    }
}
#endif
