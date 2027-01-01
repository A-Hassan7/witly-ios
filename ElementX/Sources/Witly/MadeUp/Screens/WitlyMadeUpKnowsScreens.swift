//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// What Witly knows in the new look: the list, and everything that can be reached from it. A subclass opens it elsewhere.
class WitlyMadeUpKnowsScreen: WitlyMadeUpScreen {
    /// Kept, as the views don't.
    private static var coordinators: (NavigationStackCoordinator, WitlyKnowsFlowCoordinator)?
    
    override class var name: String {
        "knows"
    }
    
    var knows: WitlyKnows {
        WitlyMadeUp.knows()
    }
    
    var destination: WitlyKnowsDestination {
        .list
    }
    
    override var view: AnyView {
        let knows = knows
        let stackCoordinator = NavigationStackCoordinator()
        let flowCoordinator = WitlyKnowsFlowCoordinator(navigationStackCoordinator: stackCoordinator, knows: knows, mediaProvider: nil)
        Self.coordinators = (stackCoordinator, flowCoordinator)
        flowCoordinator.start(with: destination) { }
        return newLook(stackCoordinator.toPresentable())
    }
    
    /// The switch is for the app as it is today. These screens are the new ones, unless they are started with `WITLY_KNOWS=0`.
    fileprivate func newLook(_ view: some View) -> AnyView {
        WitlyMadeUp.scrollIfAsked()
        return AnyView(view.witlyMadeUpSheetIfAsked().environment(\.witlyShowsNewKnows, ProcessInfo.witlySetting("WITLY_KNOWS") != "0"))
    }
}

final class WitlyMadeUpKnowsEmptyScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsEmpty"
    }
    
    override var knows: WitlyKnows {
        WitlyMadeUp.knows(isEmpty: true)
    }
}

/// The server can't check some of the chats.
final class WitlyMadeUpKnowsIncompleteScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsIncomplete"
    }
    
    override var knows: WitlyKnows {
        WitlyMadeUp.knows(unchecked: Array(WitlyMadeUp.chats.dropFirst(2)))
    }
}

/// The server has answered for the first chats only.
final class WitlyMadeUpKnowsAnsweringScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsAnswering"
    }
    
    override var knows: WitlyKnows {
        WitlyMadeUp.knows(waiting: Array(WitlyMadeUp.chats.dropFirst(3)))
    }
}

/// It can't check any it knows something about, and nothing else is known.
final class WitlyMadeUpKnowsUncheckedScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsUnchecked"
    }
    
    override var knows: WitlyKnows {
        WitlyMadeUp.knows(isEmpty: true, unchecked: Array(WitlyMadeUp.chats.prefix(2)))
    }
}

final class WitlyMadeUpKnowsLockedScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsLocked"
    }
    
    override var knows: WitlyKnows {
        WitlyMadeUp.knows(isOpen: false)
    }
}

/// Face ID was cancelled, so the cover has "Unlock". A tap on it opens the list.
final class WitlyMadeUpKnowsUnlockScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsUnlock"
    }
    
    override var knows: WitlyKnows {
        WitlyMadeUp.knows(isOpen: false, isRefused: true)
    }
}

/// Open, until the app is left. Face ID is cancelled on the way back, and a tap on "Unlock" passes.
final class WitlyMadeUpKnowsRefusedScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsRefused"
    }
    
    override var knows: WitlyKnows {
        WitlyMadeUp.knows(isRefused: true)
    }
}

final class WitlyMadeUpKnowsPersonScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsPerson"
    }
    
    override var destination: WitlyKnowsDestination {
        .card(.chat(roomID: WitlyMadeUp.chats[0].id))
    }
}

/// "Why these replies?", which has today's look only.
final class WitlyMadeUpKnowsTraceScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsTrace"
    }
    
    override var destination: WitlyKnowsDestination {
        .trace(.replies(roomID: WitlyMadeUp.chats[0].id))
    }
}

class WitlyMadeUpKnowsGroupScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsGroup"
    }
    
    override var destination: WitlyKnowsDestination {
        .card(.chat(roomID: WitlyMadeUp.chat("Sunday five-a-side").id))
    }
}

/// With a person who only has a number and one without a name. The row "People" leads to both.
final class WitlyMadeUpKnowsStrangersScreen: WitlyMadeUpKnowsGroupScreen {
    override class var name: String {
        "knowsStrangers"
    }
    
    override var knows: WitlyKnows {
        WitlyMadeUp.knows(strangers: WitlyMadeUp.strangers)
    }
}

class WitlyMadeUpKnowsOffScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsOff"
    }
    
    override var destination: WitlyKnowsDestination {
        .card(.chat(roomID: WitlyMadeUp.offChat.id))
    }
}

final class WitlyMadeUpKnowsOffLongScreen: WitlyMadeUpKnowsOffScreen {
    override class var name: String {
        "knowsOffLong"
    }
    
    override var knows: WitlyKnows {
        WitlyMadeUp.knows(offWords: WitlyMadeUp.longOffWords)
    }
}

final class WitlyMadeUpKnowsYouScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsYou"
    }
    
    override var destination: WitlyKnowsDestination {
        .card(.you)
    }
}

// MARK: - Further in

/// One of the screens that a page leads to, by itself.
class WitlyMadeUpKnowsInnerScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsEverything"
    }
    
    var subject: WitlyKnowsSubject {
        .chat(roomID: WitlyMadeUp.chats[0].id)
    }
    
    override var view: AnyView {
        let knows = knows
        let model = WitlyKnowsCardModel(subject: subject, loader: knows.loader, seen: knows.seen)
        return newLook(screen(model: model, knows: knows).task { await model.load() })
    }
    
    func screen(model: WitlyKnowsCardModel, knows: WitlyKnows) -> AnyView {
        AnyView(ElementNavigationStack { WitlyKnowsTopicsScreen(model: model, lock: knows.lock) { _ in } })
    }
}

class WitlyMadeUpKnowsTopicScreen: WitlyMadeUpKnowsInnerScreen {
    override class var name: String {
        "knowsTopic"
    }
    
    var kind: WitlyKnowsTopic.Kind {
        .jokes
    }
    
    override func screen(model: WitlyKnowsCardModel, knows: WitlyKnows) -> AnyView {
        AnyView(ElementNavigationStack {
            WitlyKnowsTopicScreen(model: model, kind: kind, lock: knows.lock, mediaProvider: nil, sources: knows.sources,
                                  onOpen: { _ in }, onOpenMessage: { _ in })
        })
    }
}

final class WitlyMadeUpKnowsPeopleScreen: WitlyMadeUpKnowsTopicScreen {
    override class var name: String {
        "knowsPeople"
    }
    
    override var subject: WitlyKnowsSubject {
        .chat(roomID: WitlyMadeUp.chat("Sunday five-a-side").id)
    }
    
    override var kind: WitlyKnowsTopic.Kind {
        .people
    }
}

final class WitlyMadeUpKnowsWordsScreen: WitlyMadeUpKnowsInnerScreen {
    override class var name: String {
        "knowsWords"
    }
    
    override func screen(model: WitlyKnowsCardModel, knows: WitlyKnows) -> AnyView {
        let editor = WitlyKnowsEditor(note: .words(about: subject), saved: "My oldest friend. We met at school.\nHates phone calls.", loader: knows.loader)
        return AnyView(WitlyKnowsEditorScreen(model: model, editor: editor, lock: knows.lock))
    }
}

/// Where Witly is off. The words are short, so that the line under the box is in view with the largest text too.
final class WitlyMadeUpKnowsOffWordsScreen: WitlyMadeUpKnowsInnerScreen {
    override class var name: String {
        "knowsOffWords"
    }
    
    override var subject: WitlyKnowsSubject {
        .chat(roomID: WitlyMadeUp.offChat.id)
    }
    
    override func screen(model: WitlyKnowsCardModel, knows: WitlyKnows) -> AnyView {
        let editor = WitlyKnowsEditor(note: .words(about: subject), saved: "Keep it short.", loader: knows.loader)
        return AnyView(WitlyKnowsEditorScreen(model: model, editor: editor, lock: knows.lock))
    }
}

// MARK: - Before something is deleted

/// The check before one line is forgotten. Nothing is deleted: the made-up service answers.
class WitlyMadeUpKnowsForgetScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsForget"
    }
    
    /// What would go, with lines from the invented chat.
    let service = WitlyPreviewContextService(forgetCheckResult: .init(code: "1", things: 12,
                                                                      also: [.init(id: "2", text: "Bring a cape, for whoever sings the solo")],
                                                                      rewritten: [.init(id: "3", text: "You and Priya tease each other")],
                                                                      media: ["photo": 9], aboutYou: 2, askAnswers: 3))
    
    func check(in knows: WitlyKnows) -> WitlyKnowsForgetModel {
        let line = WitlyKnowsLine(id: "1", memoryID: "1", title: "The six-minute solo", text: "Jonah wants to sing all of it")
        return .init(roomID: WitlyMadeUp.chats[0].id, chatName: "Priya", line: line, service: service)
    }
    
    /// A sheet, as in the app.
    override var view: AnyView {
        let knows = knows
        let model = check(in: knows)
        return newLook(WitlyTokens.paper.ignoresSafeArea().sheet(isPresented: .constant(true)) {
            WitlyKnowsForgetScreen(model: model, lock: knows.lock)
        })
    }
}

final class WitlyMadeUpKnowsForgetChatScreen: WitlyMadeUpKnowsForgetScreen {
    override class var name: String {
        "knowsForgetChat"
    }
    
    override func check(in knows: WitlyKnows) -> WitlyKnowsForgetModel {
        .init(roomID: WitlyMadeUp.chats[0].id, chatName: "Priya", line: nil, service: service)
    }
}

/// Opened as a screen outside What Witly knows does it.
final class WitlyMadeUpKnowsTurnOffScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsTurnOff"
    }
    
    override var view: AnyView {
        let chatSwitch = WitlyChatSwitch(roomID: WitlyMadeUp.chats[0].id, loader: knows.loader)
        chatSwitch.set(false)
        return newLook(WitlyTokens.paper.ignoresSafeArea().witlyChatSwitch(chatSwitch))
    }
}
#endif
