//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

extension WitlyMadeUp {
    /// As if these had been asked for on this phone, so that the pill shows them.
    static var creationMemory: WitlyCreationMemory {
        let memory = WitlyCreationMemory()
        for creation in [readyMeme, readyPicture, tallPicture, runningPicture, runningVideo, failedPicture] {
            memory.asked(for: creation.id)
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
    
    /// The picture that is being made is done the 13th time the app asks, some 40 seconds after the chat has opened.
    static var slowlyFinishedAnswers: [String: WitlyMadeUpAnswer] {
        let made = madePicture
        let path = "GET /create/\(made.id)"
        var all = answers(with: [made])
        var next = all[path]
        for _ in 0..<12 {
            var answer = WitlyMadeUpAnswer(json(object(runningPicture)))
            answer.changes = next.map { [path: $0] } ?? [:]
            next = answer
        }
        all[path] = next
        all["GET /create"] = nil
        return all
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

class WitlyMadeUpCreationMakingScreen: WitlyMadeUpCreationReadyScreen {
    override class var name: String {
        "creation-making"
    }
    
    override var creation: WitlyCreation {
        WitlyMadeUp.runningPicture
    }
}

/// It gets ready after 40 seconds, which is time enough to open its page and ask to stop it.
final class WitlyMadeUpCreationFinishesScreen: WitlyMadeUpCreationMakingScreen {
    override class var name: String {
        "creation-finishes"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.slowlyFinishedAnswers) { $1 }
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

// MARK: - The sheet

/// The finished meme, as it opens from its card. Send closes it, and sends nothing.
class WitlyMadeUpCreationSheetScreen: WitlyMadeUpScreen {
    override class var name: String {
        "creation-sheet"
    }
    
    var creation: WitlyCreation {
        WitlyMadeUp.readyMeme
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.assistantAnswers) { $1 }.merging(WitlyMadeUp.answers(with: [creation])) { $1 }
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpCreationSheetView(id: creation.id, assistant: WitlyMadeUp.assistant(clientProxy: WitlyMadeUp.clientProxy)))
    }
}

final class WitlyMadeUpCreationTallSheetScreen: WitlyMadeUpCreationSheetScreen {
    override class var name: String {
        "creation-sheet-tall"
    }
    
    override var creation: WitlyCreation {
        WitlyMadeUp.tallPicture
    }
}

final class WitlyMadeUpCreationNotMadeSheetScreen: WitlyMadeUpCreationSheetScreen {
    override class var name: String {
        "creation-sheet-not-made"
    }
    
    override var creation: WitlyCreation {
        WitlyMadeUp.failedPicture
    }
}

/// The company behind the model turned it down.
final class WitlyMadeUpCreationRefusedSheetScreen: WitlyMadeUpCreationSheetScreen {
    override class var name: String {
        "creation-sheet-refused"
    }
    
    override var creation: WitlyCreation {
        WitlyMadeUp.refusedPicture
    }
}

private struct WitlyMadeUpCreationSheetView: View {
    let id: WitlyCreation.ID
    let assistant: WitlyAssistant
    
    @State private var isPresented = false
    
    var body: some View {
        WitlyTokens.Chat.wall
            .ignoresSafeArea()
            .task {
                await assistant.refresh()
                isPresented = true
            }
            // As `WitlyMakingPillContainer` does.
            .onReceive(assistant.actions) { _ in isPresented = false }
            .sheet(isPresented: $isPresented) {
                WitlyFinishedSheet(id: id, assistant: assistant, place: .init(roomID: WitlyMadeUp.chats[0].id, name: WitlyMadeUp.chats[0].name)) { _ in }
                    .defaultScrollAnchor(WitlyRedesign.isOn("WITLY_END") ? .bottom : nil)
            }
    }
}

// MARK: - Cards by themselves

/// In answers of Ask Witly: one that was made for a chat, and one that wasn't.
final class WitlyMadeUpCreationAskScreen: WitlyMadeUpScreen {
    override class var name: String {
        "creation-ask"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.assistantAnswers) { $1 }.merging(WitlyMadeUp.answers(with: WitlyMadeUp.creationsOfAWeek)) { $1 }
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpCreationAskView(assistant: WitlyMadeUp.assistant(clientProxy: WitlyMadeUp.clientProxy)))
    }
}

private struct WitlyMadeUpCreationAskView: View {
    let assistant: WitlyAssistant
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                ForEach([WitlyMadeUp.readyMeme.id, "creation-week-2"], id: \.self) { id in
                    if let creation = assistant.creations.creation(id: id) {
                        WitlyInlineCreation(creation: creation, assistant: assistant, destination: assistant.destination(of: creation, shownIn: .init()),
                                            onOpenTool: { _ in }, onRemoved: { })
                    }
                }
            }
            .padding(WitlyTokens.Space.screenEdge)
        }
        .background(WitlyTokens.paper)
        .task { await assistant.refresh() }
    }
}

/// "Stop" was tapped, and it was done by then: the pill with "Already made" below it. Needs `WITLY_CREATIONS=1`, as does the next.
class WitlyMadeUpCreationCancelLateScreen: WitlyMadeUpScreen {
    override class var name: String {
        "creation-cancel-late"
    }
    
    /// What the server says to "Stop", if anything.
    var made: WitlyCreation? {
        WitlyMadeUp.madePicture
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.assistantAnswers) { $1 }.merging(WitlyMadeUp.answers(with: [WitlyMadeUp.runningPicture])) { $1 }
            .merging(WitlyMadeUp.stopAnswers(made: made)) { $1 }
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNotStoppedView(assistant: WitlyMadeUp.assistant(clientProxy: WitlyMadeUp.clientProxy)))
    }
}

/// "Stop" was tapped, and nobody knows whether it is still made.
final class WitlyMadeUpCreationCancelFailedScreen: WitlyMadeUpCreationCancelLateScreen {
    override class var name: String {
        "creation-cancel-failed"
    }
    
    override var made: WitlyCreation? {
        nil
    }
}

private struct WitlyMadeUpNotStoppedView: View {
    let assistant: WitlyAssistant
    
    @State private var handler: WitlyCreationHandler
    
    init(assistant: WitlyAssistant) {
        self.assistant = assistant
        _handler = State(initialValue: .init(assistant: assistant))
    }
    
    var body: some View {
        WitlyTokens.Chat.wall
            .ignoresSafeArea()
            .overlay(alignment: .top) {
                WitlyMakingPillContainer(assistant: assistant, chat: .init(roomID: WitlyMadeUp.chats[0].id, name: WitlyMadeUp.chats[0].name))
            }
            .task {
                await assistant.refresh()
                // As the page does that opens from the pill.
                handler.cancel(WitlyMadeUp.runningPicture, onNotStopped: assistant.making.couldNotStop)
            }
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

final class WitlyMadeUpCreationPageScreen: WitlyMadeUpCreationsScreen {
    override class var name: String {
        "creation-page"
    }
    
    override var openedID: WitlyCreation.ID? {
        WitlyMadeUp.readyMeme.id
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
            // As `WitlyInlineCreation` does.
            .onReceive(assistant.actions) { _ in isPresented = false }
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
final class WitlyMadeUpCreationLongNamePageScreen: WitlyMadeUpCreationsScreen {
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
        // The button with the name is in the middle.
        .defaultScrollAnchor(WitlyRedesign.isOn("WITLY_END") ? .bottom : WitlyRedesign.isOn("WITLY_MIDDLE") ? .center : nil))
    }
}

/// The page in a sheet, as the pill opens it, with the question before it is stopped.
final class WitlyMadeUpCreationStopQuestionScreen: WitlyMadeUpCreationsScreen {
    override class var name: String {
        "creation-page-stopping"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpStopQuestionView(assistant: WitlyMadeUp.assistant(clientProxy: WitlyMadeUp.clientProxy)))
    }
}

private struct WitlyMadeUpStopQuestionView: View {
    let assistant: WitlyAssistant
    
    @State private var isPresented = false
    
    var body: some View {
        WitlyTokens.paper
            .ignoresSafeArea()
            .task {
                await assistant.refresh()
                isPresented = true
            }
            .sheet(isPresented: $isPresented) {
                ElementNavigationStack {
                    WitlyCreationPage(id: WitlyMadeUp.runningPicture.id, assistant: assistant,
                                      place: .init(roomID: WitlyMadeUp.chats[0].id, name: WitlyMadeUp.chats[0].name),
                                      onClose: { isPresented = false }, onCreations: { }, onOpenTool: { _ in }, asksAtOnce: true)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                ToolbarButton(role: .close) { isPresented = false }
                            }
                        }
                }
            }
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
