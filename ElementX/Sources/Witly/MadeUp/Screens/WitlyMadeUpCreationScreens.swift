//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

extension WitlyMadeUp {
    /// As if these had been asked for on this phone, so that their chat shows them.
    static var creationMemory: WitlyCreationMemory {
        let memory = WitlyCreationMemory()
        for creation in [readyMeme, runningPicture, failedPicture] {
            memory.asked(for: creation.id)
        }
        return memory
    }
    
    static let readyMeme = finished("creation-ready", .meme, prompt: "Jonah taking the stage", roomID: chats[0].id)
    static let tallPicture = finished("creation-tall", .image, prompt: "Jonah as a lighthouse", height: 1536, roomID: chats[0].id)
    static let runningPicture = WitlyCreation(id: "creation-making", kind: .image, status: .running, prompt: "Jonah on stage at karaoke",
                                              roomID: chats[0].id, createdAt: .now)
    static let failedPicture = WitlyCreation(id: "creation-not-made", kind: .image, status: .failed, reason: "model_error",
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

/// The chat with a meme that is ready. Needs `WITLY_CREATIONS=1`, as do its subclasses.
class WitlyMadeUpCreationReadyScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "creation-ready"
    }
    
    var creation: WitlyCreation {
        WitlyMadeUp.readyMeme
    }
    
    override var route: AppRoute? {
        .room(roomID: WitlyMadeUp.chats[0].id, via: [])
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.answers(with: [creation])) { $1 }
    }
}

final class WitlyMadeUpCreationMakingScreen: WitlyMadeUpCreationReadyScreen {
    override class var name: String {
        "creation-making"
    }
    
    override var creation: WitlyCreation {
        WitlyMadeUp.runningPicture
    }
}

final class WitlyMadeUpCreationNotMadeScreen: WitlyMadeUpCreationReadyScreen {
    override class var name: String {
        "creation-not-made"
    }
    
    override var creation: WitlyCreation {
        WitlyMadeUp.failedPicture
    }
}

// MARK: - The sheet

/// The finished meme, as it opens from its card.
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
            .sheet(isPresented: $isPresented) {
                WitlyFinishedSheet(id: id, assistant: assistant, place: .init(roomID: WitlyMadeUp.chats[0].id, name: WitlyMadeUp.chats[0].name)) { _ in }
                    .defaultScrollAnchor(WitlyRedesign.isOn("WITLY_END") ? .bottom : nil)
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

final class WitlyMadeUpCreationMakingPageScreen: WitlyMadeUpCreationsScreen {
    override class var name: String {
        "creation-page-making"
    }
    
    override var openedID: WitlyCreation.ID? {
        WitlyMadeUp.runningPicture.id
    }
}
#endif
