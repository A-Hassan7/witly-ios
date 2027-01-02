//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

extension WitlyMadeUp {
    /// As if these had been asked for on this phone, so that the pill shows them. With `WITLY_SMALL=1` it was swiped away before.
    static var creationMemory: WitlyCreationMemory {
        let memory = WitlyCreationMemory()
        for creation in [readyMeme, readyPicture, tallPicture, runningPicture, runningVideo, failedPicture] {
            memory.asked(for: creation.id)
            memory.setSmall(WitlyRedesign.isOn("WITLY_SMALL"), creation.id)
        }
        return memory
    }
    
    static let readyMeme = finished("creation-ready", .meme, prompt: "Jonah taking the stage", roomID: chats[0].id)
    static let readyPicture = finished("creation-ready-picture", .image, prompt: "Jonah on stage at karaoke", roomID: chats[0].id)
    static let tallPicture = finished("creation-tall", .image, prompt: "Jonah as a lighthouse", height: 1536, roomID: chats[0].id)
    static let runningPicture = WitlyCreation(id: "creation-making", kind: .image, status: .running, prompt: "Jonah on stage at karaoke",
                                              roomID: chats[0].id, createdAt: .now)
    static let runningVideo = WitlyCreation(id: "creation-making-video", kind: .video, status: .running, prompt: "Jonah takes a bow",
                                            roomID: chats[0].id, createdAt: .now.addingTimeInterval(-20))
    static let failedPicture = WitlyCreation(id: "creation-not-made", kind: .image, status: .failed, reason: "model_error",
                                             prompt: "Jonah on stage at karaoke", roomID: chats[0].id, createdAt: .now)
    
    static let refusedPicture = WitlyCreation(id: "creation-refused", kind: .image, status: .refused,
                                              refusal: .init(maker: "Kling", said: "The input or output was flagged as sensitive.",
                                                             why: "Its filter may have taken the cape for a superhero someone owns.",
                                                             tryInstead: "Jonah on stage at karaoke in a red raincoat"),
                                              prompt: "Jonah on stage at karaoke", roomID: chats[0].id, createdAt: .now)
    
    /// Something for every heading of "Your creations".
    static let creationsOfAWeek: [WitlyCreation] = {
        let calendar = Calendar.current
        let tomorrow = calendar.startOfDay(for: .now.addingTimeInterval(86400))
        return [runningPicture, readyMeme, tallPicture,
                finished("creation-week-1", .meme, prompt: "The WHOLE thing", roomID: chats[1].id, daysAgo: 2),
                finished("creation-week-2", .image, prompt: "A red cape in the wind", daysAgo: 3),
                finished("creation-week-3", .image, prompt: "Oat milk, but heroic", height: 768, daysAgo: 4),
                finished("creation-week-4", .image, prompt: "Five-a-side in space", daysAgo: 4),
                finished("creation-tomorrow", .image, prompt: "A tiny crowd", daysAgo: 6, expiresAt: tomorrow.addingTimeInterval(43200)),
                finished("creation-today", .meme, prompt: "Six minutes later", daysAgo: 7, expiresAt: tomorrow.addingTimeInterval(-1))]
    }()
    
    private static func finished(_ id: String, _ kind: WitlyCreationKind, prompt: String, height: Int = 1024, roomID: String? = nil,
                                 daysAgo: Double = 0, expiresAt: Date? = nil) -> WitlyCreation {
        let date = Date.now.addingTimeInterval(-daysAgo * 86400 - 60)
        return .init(id: id, kind: kind, status: .done, prompt: prompt, lettering: kind == .meme ? "JUST ONE SONG…" : nil, roomID: roomID,
                     credits: 1000, createdAt: date, finishedAt: date.addingTimeInterval(30),
                     result: .init(fileID: "file-\(id)", mediaType: "image/jpeg", width: 1024, height: height,
                                   expiresAt: expiresAt ?? date.addingTimeInterval(7 * 86400)))
    }
    
    /// What the server says when these are all there are.
    static func answers(with creations: [WitlyCreation]) -> [String: WitlyMadeUpAnswer] {
        var answers: [String: WitlyMadeUpAnswer] = [
            "GET /create": .init(createAnswer.replacing(#"{"creations": []"#, with: #"{"creations": \#(json(creations.map(object)))"#)),
            "POST /idea-counts": #"{"counted": true}"#
        ]
        for (index, creation) in creations.enumerated() {
            answers["GET /create/\(creation.id)"] = .init(json(object(creation)))
            if let result = creation.result {
                answers["GET /create/files/\(result.fileID)"] = .init(file: picture(number: index, height: result.height ?? 1024))
            }
        }
        return answers
    }
    
    /// The picture that is being made, once it is done.
    static var madePicture: WitlyCreation {
        var made = runningPicture
        made.status = .done
        made.credits = 1000
        made.finishedAt = .now
        made.result = readyPicture.result
        return made
    }
    
    /// The picture that is being made is done the next time the app asks.
    static var finishedAnswers: [String: WitlyMadeUpAnswer] {
        answers(with: [madePicture]).filter { $0.key != "GET /create" }
    }
    
    /// What "Stop" on the picture that is being made gets.
    /// - Parameter made: as it was done by then. Without it nobody knows whether it is still made.
    static func stopAnswers(made: WitlyCreation?) -> [String: WitlyMadeUpAnswer] {
        var answer = made.map { WitlyMadeUpAnswer(json(object($0))) } ?? .init("{}", status: 504)
        answer.changes = made.map { answers(with: [$0]) } ?? [:]
        return ["POST /create/\(runningPicture.id)/cancel": answer]
    }
    
    /// The picture that is being made is done once the app has asked this often, every three seconds.
    static func slowlyFinishedAnswers(after looks: Int) -> [String: WitlyMadeUpAnswer] {
        let made = madePicture
        let path = "GET /create/\(made.id)"
        var all = answers(with: [made])
        var next = all[path]
        for _ in 0..<looks {
            var answer = WitlyMadeUpAnswer(json(object(runningPicture)))
            answer.changes = next.map { [path: $0] } ?? [:]
            next = answer
        }
        all[path] = next
        all["GET /create"] = nil
        return all
    }
    
    /// The video that is being made is gone the third time the app asks, some 30 seconds after the chat has opened.
    static var goneAnswers: [String: WitlyMadeUpAnswer] {
        let path = "GET /create/\(runningVideo.id)"
        var next = WitlyMadeUpAnswer("{}", status: 404)
        next.changes = answers(with: [readyMeme])
        for _ in 0..<2 {
            var answer = WitlyMadeUpAnswer(json(object(runningVideo)))
            answer.changes = [path: next]
            next = answer
        }
        return [path: next]
    }
    
    private static func picture(number: Int, height: Int) -> Data {
        let size = CGSize(width: 1024, height: height)
        let colors: [UIColor] = [.systemIndigo, .systemTeal, .systemOrange, .systemPink, .systemGreen]
        let emoji = ["🎤", "🦸", "🥛", "⚽️", "🎶"]
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.8) { context in
            colors[number % colors.count].setFill()
            context.fill(CGRect(origin: .zero, size: size))
            (emoji[number % emoji.count] as NSString).draw(at: CGPoint(x: 230, y: size.height / 2 - 290), withAttributes: [.font: UIFont.systemFont(ofSize: 480)])
        }
    }
}

// MARK: - In the chat

/// The chat with a meme that is ready, and wasn't opened: its picture alone under the title. Needs `WITLY_CREATIONS=1`, as do its subclasses.
class WitlyMadeUpCreationReadyScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "creation-ready"
    }
    
    var creation: WitlyCreation {
        WitlyMadeUp.readyMeme
    }
    
    /// What was made for the chat, if there is more than one.
    var creations: [WitlyCreation] {
        [creation]
    }
    
    override var route: AppRoute? {
        .room(roomID: WitlyMadeUp.chats[0].id, via: [])
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.answers(with: creations)) { $1 }
    }
}

/// Two are being made for the chat.
final class WitlyMadeUpCreationsMakingScreen: WitlyMadeUpCreationReadyScreen {
    override class var name: String {
        "creationsMaking"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.runningPicture, WitlyMadeUp.runningVideo]
    }
}

/// One is ready, and one is still being made.
final class WitlyMadeUpCreationsReadyScreen: WitlyMadeUpCreationReadyScreen {
    override class var name: String {
        "creationsReady"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.runningVideo, WitlyMadeUp.readyMeme]
    }
}

/// The same, until the one that is being made is deleted on another phone, after some 30 seconds.
final class WitlyMadeUpMakingGoneScreen: WitlyMadeUpCreationReadyScreen {
    override class var name: String {
        "making-gone"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.runningVideo, WitlyMadeUp.readyMeme]
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.goneAnswers) { $1 }
    }
}

class WitlyMadeUpCreationMakingScreen: WitlyMadeUpCreationReadyScreen {
    override class var name: String {
        "creation-making"
    }
    
    override var creation: WitlyCreation {
        WitlyMadeUp.runningPicture
    }
}

/// The chat has a pinned message, which stays free.
final class WitlyMadeUpMakingPinnedScreen: WitlyMadeUpCreationMakingScreen {
    override class var name: String {
        "making-pinned"
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        clientProxy.roomForIdentifierClosure = { id in
            WitlyMadeUp.chats.first { $0.id == id }.map { .joined($0.infoRoomProxy(hasPins: true)) }
        }
        return clientProxy
    }
}

/// It gets ready after 40 seconds, which is time enough to open its page and ask to stop it.
final class WitlyMadeUpCreationFinishesScreen: WitlyMadeUpCreationMakingScreen {
    override class var name: String {
        "creation-finishes"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.slowlyFinishedAnswers(after: 12)) { $1 }
    }
}

/// "Stop" on its page comes too late, as it is done by then.
final class WitlyMadeUpMakingStoppedLateScreen: WitlyMadeUpCreationMakingScreen {
    override class var name: String {
        "making-stopped-late"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.stopAnswers(made: WitlyMadeUp.madePicture)) { $1 }
    }
}

/// "Stop" on its page gets no answer.
final class WitlyMadeUpMakingNotStoppedScreen: WitlyMadeUpCreationMakingScreen {
    override class var name: String {
        "making-not-stopped"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.stopAnswers(made: nil)) { $1 }
    }
}

/// Nothing else is being made, so the mascot in the message field rests. In `making-behind-not-made` it thinks.
final class WitlyMadeUpCreationNotMadeScreen: WitlyMadeUpCreationReadyScreen {
    override class var name: String {
        "creation-not-made"
    }
    
    override var creation: WitlyCreation {
        WitlyMadeUp.failedPicture
    }
}

/// It gets ready after three seconds, says so for three more, and then only its picture stays.
final class WitlyMadeUpMakingFinishScreen: WitlyMadeUpCreationMakingScreen {
    override class var name: String {
        "making-finish"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.finishedAnswers) { $1 }
    }
}

/// Two are ready, and neither was opened.
final class WitlyMadeUpMakingTwoReadyScreen: WitlyMadeUpCreationReadyScreen {
    override class var name: String {
        "making-two-ready"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.readyPicture, WitlyMadeUp.readyMeme]
    }
}

/// Three are ready, and none was opened.
final class WitlyMadeUpMakingThreeReadyScreen: WitlyMadeUpCreationReadyScreen {
    override class var name: String {
        "making-three-ready"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.readyPicture, WitlyMadeUp.tallPicture, WitlyMadeUp.readyMeme]
    }
}

/// Two are ready, and one is still being made.
final class WitlyMadeUpMakingThreeScreen: WitlyMadeUpCreationReadyScreen {
    override class var name: String {
        "making-three"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.readyPicture, WitlyMadeUp.readyMeme, WitlyMadeUp.runningVideo]
    }
}

/// One wasn't made, and another waits behind it.
final class WitlyMadeUpMakingBehindNotMadeScreen: WitlyMadeUpCreationReadyScreen {
    override class var name: String {
        "making-behind-not-made"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.failedPicture, WitlyMadeUp.runningPicture]
    }
}

/// The pill in Chats, with `WITLY_INBOX=1`.
class WitlyMadeUpMakingChatsScreen: WitlyMadeUpCreationMakingScreen {
    override class var name: String {
        "making-chats"
    }
    
    override var route: AppRoute? {
        nil
    }
}

/// The same with one that is ready.
final class WitlyMadeUpMakingChatsReadyScreen: WitlyMadeUpMakingChatsScreen {
    override class var name: String {
        "making-chats-ready"
    }
    
    override var creation: WitlyCreation {
        WitlyMadeUp.readyPicture
    }
}

/// The pill in You, with `WITLY_BAR=1` and `WITLY_BOARD=1`.
class WitlyMadeUpMakingYouScreen: WitlyMadeUpCreationMakingScreen {
    override class var name: String {
        "making-you"
    }
    
    override var route: AppRoute? {
        .settings
    }
}

/// The pill in Ask Witly, with `WITLY_BAR=1` and `WITLY_ASK=1`.
class WitlyMadeUpMakingAskScreen: WitlyMadeUpCreationMakingScreen {
    override class var name: String {
        "making-ask"
    }
    
    override var route: AppRoute? {
        nil
    }
    
    override var assistantAction: WitlyAssistantAction? {
        .showConversation(.inbox)
    }
}

// The same places without a connection. Element's "Offline" lies over the top of all but Chats, which has "No signal" in its title.

final class WitlyMadeUpMakingOfflineScreen: WitlyMadeUpCreationMakingScreen {
    override class var name: String {
        "making-offline"
    }
    
    override var isOffline: Bool {
        true
    }
}

final class WitlyMadeUpMakingChatsOfflineScreen: WitlyMadeUpMakingChatsScreen {
    override class var name: String {
        "making-chats-offline"
    }
    
    override var isOffline: Bool {
        true
    }
}

final class WitlyMadeUpMakingYouOfflineScreen: WitlyMadeUpMakingYouScreen {
    override class var name: String {
        "making-you-offline"
    }
    
    override var isOffline: Bool {
        true
    }
}

final class WitlyMadeUpMakingAskOfflineScreen: WitlyMadeUpMakingAskScreen {
    override class var name: String {
        "making-ask-offline"
    }
    
    override var isOffline: Bool {
        true
    }
}

/// "Your creation" over the inbox. Send opens its chat. Needs `WITLY_CREATIONS=1`.
final class WitlyMadeUpAppCreationScreen: WitlyMadeUpCreationReadyScreen {
    override class var name: String {
        "app-creation"
    }
    
    override var route: AppRoute? {
        nil
    }
    
    override var assistantAction: WitlyAssistantAction? {
        .showCreation(creation.id)
    }
}

// MARK: - The page Make

/// The page Make with the finished meme, as it opens from the pill. Send closes it, and sends nothing.
class WitlyMadeUpMakePageScreen: WitlyMadeUpScreen {
    override class var name: String {
        "make-page"
    }
    
    /// One tab each. It opens at the first.
    var creations: [WitlyCreation] {
        [WitlyMadeUp.readyMeme]
    }
    
    var cancelNotice: WitlyMakeForm.Notice? {
        nil
    }
    
    /// What the first is made from.
    var photo: UIImage? {
        nil
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.assistantAnswers) { $1 }.merging(WitlyMadeUp.answers(with: creations)) { $1 }
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpMakePageView(start: .init(id: creations[0].id, cancelNotice: cancelNotice), ids: creations.map(\.id), photo: photo,
                                        assistant: WitlyMadeUp.assistant(clientProxy: WitlyMadeUp.clientProxy)))
    }
}

final class WitlyMadeUpMakePageMakingScreen: WitlyMadeUpMakePageScreen {
    override class var name: String {
        "make-page-making"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.runningPicture]
    }
}

/// It gets ready after some 20 seconds. Send takes no tap for twelve seconds then, as a UI test is slower than a person.
final class WitlyMadeUpMakePageFinishesScreen: WitlyMadeUpMakePageScreen {
    override class var name: String {
        "make-page-finishes"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.runningPicture]
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.slowlyFinishedAnswers(after: 6)) { $1 }
    }
    
    override var view: AnyView {
        AnyView(super.view.environment(\.witlyTapRestTime, .seconds(12)))
    }
}

/// It is made from a photo, which this phone still has.
final class WitlyMadeUpMakePagePhotoScreen: WitlyMadeUpMakePageScreen {
    override class var name: String {
        "make-page-photo"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.runningPicture]
    }
    
    override var photo: UIImage? {
        // Drawn once, so that it is made of pixels as a photo is.
        let drawing = Asset.witlyPrintEncore.image
        return UIGraphicsImageRenderer(size: drawing.size).image { _ in drawing.draw(at: .zero) }
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["POST /create": .init(WitlyMadeUp.json(WitlyMadeUp.object(WitlyMadeUp.runningPicture)))]) { $1 }
    }
}

/// One is being made, and one is ready.
final class WitlyMadeUpMakePageTwoScreen: WitlyMadeUpMakePageScreen {
    override class var name: String {
        "make-page-two"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.runningVideo, WitlyMadeUp.readyMeme]
    }
}

/// The same without its picture, so that Send fails.
final class WitlyMadeUpMakePageNotSentScreen: WitlyMadeUpMakePageScreen {
    override class var name: String {
        "make-page-not-sent"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /create/files/file-\(WitlyMadeUp.readyMeme.id)": .init("{}", status: 500)]) { $1 }
    }
}

/// It was deleted on another phone, which this one finds out with Send.
final class WitlyMadeUpMakePageGoneScreen: WitlyMadeUpMakePageScreen {
    override class var name: String {
        "make-page-gone"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /create/files/file-\(WitlyMadeUp.readyMeme.id)": .init("{}", status: 404)]) { $1 }
    }
}

/// Both are being made, so there can't be another one. One has a description that is far too long for the page.
final class WitlyMadeUpMakePageBusyScreen: WitlyMadeUpMakePageScreen {
    override class var name: String {
        "make-page-busy"
    }
    
    override var creations: [WitlyCreation] {
        var long = WitlyMadeUp.runningVideo
        long.prompt = Array(repeating: "Jonah takes a bow, the cape falls over the front row, and nobody asks for another song.", count: 6).joined(separator: " ")
        return [WitlyMadeUp.runningPicture, long]
    }
}

final class WitlyMadeUpMakePageTallScreen: WitlyMadeUpMakePageScreen {
    override class var name: String {
        "make-page-tall"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.tallPicture]
    }
}

final class WitlyMadeUpMakePageNotMadeScreen: WitlyMadeUpMakePageScreen {
    override class var name: String {
        "make-page-not-made"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.failedPicture]
    }
}

/// The same made from a photo that isn't on the server any more, so "Try again" has to say so.
final class WitlyMadeUpMakePageNotMadeNoPhotoScreen: WitlyMadeUpMakePageScreen {
    override class var name: String {
        "make-page-not-made-no-photo"
    }
    
    override var creations: [WitlyCreation] {
        var failed = WitlyMadeUp.failedPicture
        // The made-up server has no such file.
        failed.photoIDs = ["gone"]
        return [failed]
    }
}

/// One that wasn't made beside one that is ready. The photo of the first takes long to load, so "Try again" has to wait for it.
final class WitlyMadeUpMakePageNotMadeSlowPhotoScreen: WitlyMadeUpMakePageScreen {
    override class var name: String {
        "make-page-not-made-slow-photo"
    }
    
    override var creations: [WitlyCreation] {
        var failed = WitlyMadeUp.failedPicture
        failed.photoIDs = ["slow"]
        return [failed, WitlyMadeUp.readyMeme]
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var photo = WitlyMadeUpAnswer(file: UIImage.witlyPreview(.systemTeal).jpegData(compressionQuality: 0.8) ?? Data())
        photo.delay = 20
        return super.answers.merging(["GET /create/files/slow": photo]) { $1 }
    }
}

/// The company behind the model turned it down.
final class WitlyMadeUpMakePageRefusedScreen: WitlyMadeUpMakePageScreen {
    override class var name: String {
        "make-page-refused"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.refusedPicture]
    }
}

/// The user stopped it, and nobody knows whether it is still made.
final class WitlyMadeUpMakePageNotStoppedScreen: WitlyMadeUpMakePageScreen {
    override class var name: String {
        "make-page-not-stopped"
    }
    
    override var creations: [WitlyCreation] {
        [WitlyMadeUp.runningPicture]
    }
    
    override var cancelNotice: WitlyMakeForm.Notice? {
        .notCancelled
    }
}

/// The user stopped it, and it was done by then.
final class WitlyMadeUpMakePageAlreadyMadeScreen: WitlyMadeUpMakePageScreen {
    override class var name: String {
        "make-page-already-made"
    }
    
    override var cancelNotice: WitlyMakeForm.Notice? {
        .alreadyMade(isCharged: true)
    }
}

private struct WitlyMadeUpMakePageView: View {
    let start: WitlyMakePage.Start
    /// As if these had been asked for on this phone.
    let ids: [WitlyCreation.ID]
    let photo: UIImage?
    let assistant: WitlyAssistant
    
    @State private var isPresented = false
    
    var body: some View {
        WitlyTokens.Chat.wall
            .ignoresSafeArea()
            .task {
                ids.forEach(assistant.creations.memory.asked)
                if let photo {
                    // Only an order from this phone has its photo.
                    _ = try? await assistant.creations.place(.init(kind: .image, prompt: "", photoIDs: ["photo"]),
                                                             origin: .init(photos: [.init(image: photo, data: Data())], scope: .inbox))
                }
                await assistant.refresh()
                isPresented = true
            }
            // As `WitlyMakingPillContainer` does. With `WITLY_SEND=slow` its chat takes six seconds to open.
            .onReceive(assistant.actions) { _ in
                Task {
                    try? await Task.sleep(for: ProcessInfo.witlySetting("WITLY_SEND") == "slow" ? .seconds(6) : .zero)
                    isPresented = false
                }
            }
            .sheet(isPresented: $isPresented) {
                WitlyMakePageSheet(start: start, assistant: assistant, place: .init(roomID: WitlyMadeUp.chats[0].id, name: WitlyMadeUp.chats[0].name)) {
                    isPresented = false
                }
                .defaultScrollAnchor(WitlyRedesign.isOn("WITLY_END") ? .bottom : nil)
            }
    }
}

// MARK: - Cards by themselves

/// In answers of Ask Witly: one that was made for a chat, and one that wasn't. Send takes them away, and sends nothing.
class WitlyMadeUpCreationAskScreen: WitlyMadeUpScreen {
    override class var name: String {
        "creation-ask"
    }
    
    var ids: [WitlyCreation.ID] {
        [WitlyMadeUp.readyMeme.id, "creation-week-2"]
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.assistantAnswers) { $1 }.merging(WitlyMadeUp.answers(with: WitlyMadeUp.creationsOfAWeek)) { $1 }
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpCreationAskView(ids: ids, assistant: WitlyMadeUp.assistant(clientProxy: WitlyMadeUp.clientProxy)))
    }
}

/// One that gets ready after some 20 seconds. Send takes no tap for twelve seconds then, as on `make-page-finishes`.
final class WitlyMadeUpCreationAskFinishesScreen: WitlyMadeUpCreationAskScreen {
    override class var name: String {
        "creation-ask-finishes"
    }
    
    override var ids: [WitlyCreation.ID] {
        [WitlyMadeUp.runningPicture.id]
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.slowlyFinishedAnswers(after: 6)) { $1 }
    }
    
    override var view: AnyView {
        AnyView(super.view.environment(\.witlyTapRestTime, .seconds(12)))
    }
}

private struct WitlyMadeUpCreationAskView: View {
    let ids: [WitlyCreation.ID]
    let assistant: WitlyAssistant
    
    @State private var isSent = false
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                ForEach(ids, id: \.self) { id in
                    if !isSent, let creation = assistant.creations.creation(id: id) {
                        WitlyInlineCreation(creation: creation, assistant: assistant, destination: assistant.destination(of: creation, shownIn: .init()),
                                            onOpenTool: { _ in }, onRemoved: { })
                    }
                }
            }
            .padding(WitlyTokens.Space.screenEdge)
            .witlySteadyButtons()
        }
        .background(WitlyTokens.paper)
        .onReceive(assistant.actions) { _ in isSent = true }
        .task { await assistant.refresh() }
    }
}

// MARK: - Your creations

/// Everything of a week. The subclasses open it from a chat, or on one page.
class WitlyMadeUpCreationsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "creations"
    }
    
    var creations: [WitlyCreation] {
        WitlyMadeUp.creationsOfAWeek
    }
    
    var roomID: String? {
        nil
    }
    
    var openedID: WitlyCreation.ID? {
        nil
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.assistantAnswers) { $1 }.merging(WitlyMadeUp.answers(with: creations)) { $1 }
    }
    
    override var view: AnyView {
        AnyView(WitlyYourCreationsScreen(assistant: WitlyMadeUp.assistant(clientProxy: WitlyMadeUp.clientProxy), roomID: roomID, openedID: openedID) { }
            .defaultScrollAnchor(WitlyRedesign.isOn("WITLY_END") ? .bottom : nil))
    }
}

final class WitlyMadeUpCreationsOfChatScreen: WitlyMadeUpCreationsScreen {
    override class var name: String {
        "creations-chat"
    }
    
    override var roomID: String? {
        WitlyMadeUp.chats[0].id
    }
}

final class WitlyMadeUpNoCreationsScreen: WitlyMadeUpCreationsScreen {
    override class var name: String {
        "creations-empty"
    }
    
    override var creations: [WitlyCreation] {
        []
    }
}

class WitlyMadeUpCreationPageScreen: WitlyMadeUpCreationsScreen {
    override class var name: String {
        "creation-page"
    }
    
    override var openedID: WitlyCreation.ID? {
        WitlyMadeUp.readyMeme.id
    }
}

/// The same without its picture, so that Send and Save fail. So does Delete.
final class WitlyMadeUpCreationPageNotSentScreen: WitlyMadeUpCreationPageScreen {
    override class var name: String {
        "creation-page-not-sent"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /create/files/file-\(WitlyMadeUp.readyMeme.id)": .init("{}", status: 500),
                               "DELETE /create/\(WitlyMadeUp.readyMeme.id)": .init("{}", status: 500)]) { $1 }
    }
}

/// It was deleted on another phone, which this one finds out with Send, Save or Delete.
final class WitlyMadeUpCreationPageGoneScreen: WitlyMadeUpCreationPageScreen {
    override class var name: String {
        "creation-page-gone"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /create/files/file-\(WitlyMadeUp.readyMeme.id)": .init("{}", status: 404),
                               "DELETE /create/\(WitlyMadeUp.readyMeme.id)": .init("{}", status: 404)]) { $1 }
    }
}

/// The connection was lost once the list was there.
final class WitlyMadeUpCreationPageOfflineScreen: WitlyMadeUpCreationPageScreen {
    override class var name: String {
        "creation-page-offline"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var nothing = WitlyMadeUpAnswer("{}")
        nothing.isOffline = true
        return super.answers.merging(["GET /create/files/file-\(WitlyMadeUp.readyMeme.id)": nothing,
                                      "DELETE /create/\(WitlyMadeUp.readyMeme.id)": nothing]) { $1 }
    }
}

/// The same page in a sheet, as Ask Witly opens it. Send closes it, and sends nothing.
final class WitlyMadeUpCreationPageSheetScreen: WitlyMadeUpCreationsScreen {
    override class var name: String {
        "creation-page-sheet"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpCreationPageSheetView(assistant: WitlyMadeUp.assistant(clientProxy: WitlyMadeUp.clientProxy)))
    }
}

private struct WitlyMadeUpCreationPageSheetView: View {
    let assistant: WitlyAssistant
    
    @State private var isPresented = false
    
    var body: some View {
        WitlyTokens.paper
            .ignoresSafeArea()
            .task {
                await assistant.refresh()
                isPresented = true
            }
            // As `WitlyInlineCreation` does. With `WITLY_SEND=slow` its chat takes six seconds to open.
            .onReceive(assistant.actions) { _ in
                Task {
                    try? await Task.sleep(for: ProcessInfo.witlySetting("WITLY_SEND") == "slow" ? .seconds(6) : .zero)
                    isPresented = false
                }
            }
            .sheet(isPresented: $isPresented) {
                ElementNavigationStack {
                    WitlyCreationPage(id: WitlyMadeUp.readyMeme.id, assistant: assistant,
                                      place: .init(roomID: WitlyMadeUp.chats[0].id, name: WitlyMadeUp.chats[0].name),
                                      onClose: { isPresented = false }, onCreations: { }, onOpenTool: { _ in isPresented = false })
                }
            }
    }
}

/// Opened in a chat with a name that doesn't fit the button.
class WitlyMadeUpCreationLongNamePageScreen: WitlyMadeUpCreationsScreen {
    override class var name: String {
        "creation-page-long-name"
    }
    
    override var view: AnyView {
        let assistant = WitlyMadeUp.assistant(clientProxy: WitlyMadeUp.clientProxy)
        return AnyView(ElementNavigationStack {
            // Made for no chat, so it goes to the one it is shown in.
            WitlyCreationPage(id: "creation-week-2", assistant: assistant,
                              place: .init(roomID: "!long:example.com", name: "Priya and the Friday karaoke planning committee"),
                              onClose: { }, onCreations: { }, onOpenTool: { _ in })
                // As Ask Witly opens it. From "Your creations" it has a back arrow.
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        ToolbarButton(role: .close) { }
                    }
                }
        }
        .task { await assistant.refresh() }
        // The button with the name is in the middle, and with very large text right under the picture.
        .defaultScrollAnchor(WitlyRedesign.isOn("WITLY_END") ? .bottom : WitlyRedesign.isOn("WITLY_MIDDLE") ? .center : nil))
    }
}

/// The same without its picture, so that Send and Save fail.
final class WitlyMadeUpCreationLongNameNotSentScreen: WitlyMadeUpCreationLongNamePageScreen {
    override class var name: String {
        "creation-page-long-name-not-sent"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /create/files/file-creation-week-2": .init("{}", status: 500)]) { $1 }
    }
}

final class WitlyMadeUpCreationMakingPageScreen: WitlyMadeUpCreationsScreen {
    override class var name: String {
        "creation-page-making"
    }
    
    override var openedID: WitlyCreation.ID? {
        WitlyMadeUp.runningPicture.id
    }
}
#endif
