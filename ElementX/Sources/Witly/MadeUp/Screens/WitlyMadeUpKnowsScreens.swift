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
    
    /// The switch is for the app as it is today. These screens are only ever the new ones.
    fileprivate func newLook(_ view: some View) -> AnyView {
        AnyView(view.environment(\.witlyShowsNewKnows, true))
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

final class WitlyMadeUpKnowsLockedScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsLocked"
    }
    
    override var knows: WitlyKnows {
        WitlyMadeUp.knows(isOpen: false)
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

final class WitlyMadeUpKnowsGroupScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsGroup"
    }
    
    override var destination: WitlyKnowsDestination {
        .card(.chat(roomID: WitlyMadeUp.chat("Sunday five-a-side").id))
    }
}

final class WitlyMadeUpKnowsOffScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "knowsOff"
    }
    
    override var destination: WitlyKnowsDestination {
        .card(.chat(roomID: WitlyMadeUp.offChat.id))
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

class WitlyMadeUpKnowsWordsScreen: WitlyMadeUpKnowsInnerScreen {
    override class var name: String {
        "knowsWords"
    }
    
    var note: WitlyKnowsNote {
        .words(about: subject)
    }
    
    var saved: String {
        "My oldest friend. We met at school.\nHates phone calls."
    }
    
    override func screen(model: WitlyKnowsCardModel, knows: WitlyKnows) -> AnyView {
        AnyView(WitlyKnowsEditorScreen(model: model, editor: .init(note: note, saved: saved, loader: knows.loader), lock: knows.lock))
    }
}

final class WitlyMadeUpKnowsRulesScreen: WitlyMadeUpKnowsWordsScreen {
    override class var name: String {
        "knowsRules"
    }
    
    override var subject: WitlyKnowsSubject {
        .you
    }
    
    override var note: WitlyKnowsNote {
        .init(kind: .instructions)
    }
    
    override var saved: String {
        ""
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
    
    override var view: AnyView {
        let knows = knows
        return newLook(WitlyKnowsForgetScreen(model: check(in: knows), lock: knows.lock))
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

final class WitlyMadeUpKnowsTurnOffScreen: WitlyMadeUpKnowsForgetScreen {
    override class var name: String {
        "knowsTurnOff"
    }
    
    override func check(in knows: WitlyKnows) -> WitlyKnowsForgetModel {
        knows.loader.turnOffModel(roomID: WitlyMadeUp.chats[0].id)
    }
}
#endif
