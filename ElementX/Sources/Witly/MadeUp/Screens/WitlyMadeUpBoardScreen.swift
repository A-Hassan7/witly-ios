//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// "You", with a navigation bar around it for the pages it opens.
class WitlyMadeUpBoardScreen: WitlyMadeUpScreen {
    private static var board: WitlyBoardCoordinator?
    
    override class var name: String {
        "board"
    }
    
    var parameters: WitlyBoardCoordinatorParameters {
        WitlyMadeUp.boardParameters()
    }
    
    /// A page to open on the Board.
    var setting: WitlySetting? {
        nil
    }
    
    override func start(in context: Context) -> CoordinatorProtocol? {
        let parameters = parameters
        let board = WitlyBoardCoordinator(parameters: parameters)
        Self.board = board
        parameters.navigationStackCoordinator.setRootCoordinator(board)
        if let setting {
            board.open(setting)
        }
        WitlyMadeUp.scrollIfAsked()
        return parameters.navigationStackCoordinator
    }
}

/// A name that is one long word.
final class WitlyMadeUpBoardLongNameScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "boardLongName"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        let clientProxy: ClientProxyMock = WitlyMadeUp.clientProxy
        clientProxy.userProfilePublisher = .init(UserProfile(userID: WitlyMadeUp.me.id, displayName: "Christopher"))
        return WitlyMadeUp.boardParameters(clientProxy: clientProxy)
    }
}

/// Slack stopped, and the recovery code isn't saved.
final class WitlyMadeUpBoardNeedsScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "boardNeeds"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        WitlyMadeUp.boardParameters(recoveryState: .disabled)
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let bridges = WitlyMadeUp.bridgesAnswer([.whatsapp: .connected, .instagram: .connected, .slack: .stopped])
        return super.answers.merging(["GET /bridges": .init(bridges)]) { $1 }
    }
}

/// Three things need the user, one more than the row names.
final class WitlyMadeUpBoardNeedsMoreScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "boardNeedsMore"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        WitlyMadeUp.boardParameters(recoveryState: .disabled)
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let bridges = WitlyMadeUp.bridgesAnswer([.whatsapp: .unfinished, .instagram: .connected, .slack: .stopped])
        return super.answers.merging(["GET /bridges": .init(bridges)]) { $1 }
    }
}

/// Witly could not make sure that the recovery code is saved.
final class WitlyMadeUpBoardNotConfirmedScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "boardNotConfirmed"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        WitlyMadeUp.boardParameters(isCodeConfirmed: false)
    }
}

/// The account of WhatsApp is gone completely, and its chats are still there.
final class WitlyMadeUpBoardSignedOutScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "boardSignedOut"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /bridges": .init(WitlyMadeUp.bridgesAnswer([.whatsapp: .signedOut]))]) { $1 }
    }
}

/// A new user, without an app and without a lock.
final class WitlyMadeUpBoardNoAppsScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "boardNoApps"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        WitlyMadeUp.boardParameters(hasLock: false)
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /bridges": .init(WitlyMadeUp.bridgesAnswer([:]))]) { $1 }
    }
}

/// The only app is away for a moment.
final class WitlyMadeUpBoardReconnectingScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "boardReconnecting"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /bridges": .init(WitlyMadeUp.bridgesAnswer([.whatsapp: .reconnecting]))]) { $1 }
    }
}

/// What a tap on "2 things need you" opens.
class WitlyMadeUpBoardNeedsSheetScreen: WitlyMadeUpScreen {
    override class var name: String {
        "boardNeedsSheet"
    }
    
    var needs: [WitlyBoardModel.Need] {
        [.saveCode, .reconnect(.slack)]
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { [needs] close in
            WitlyBoardNeedsSheet(needs: needs) { _ in close() }
        })
    }
}

/// The same for three things.
final class WitlyMadeUpBoardNeedsMoreSheetScreen: WitlyMadeUpBoardNeedsSheetScreen {
    override class var name: String {
        "boardNeedsMoreSheet"
    }
    
    override var needs: [WitlyBoardModel.Need] {
        [.saveCode, .reconnect(.slack), .finishSetup(.whatsapp)]
    }
}

final class WitlyMadeUpCreditsScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "credits"
    }
    
    override var setting: WitlySetting? {
        .credits
    }
}

/// Flirting, as the search opens it while Developer options show it.
final class WitlyMadeUpBoardFlirtingScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "boardFlirting"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        let userSettings = UserSettings.mock()
        userSettings.app.witlyFlirtingEnabled = true
        return WitlyMadeUp.boardParameters(userSettings: userSettings)
    }
    
    override var setting: WitlySetting? {
        .flirting
    }
}

/// The Board from its end, for pictures with the largest text.
final class WitlyMadeUpBoardEndScreen: WitlyMadeUpScreen {
    private let board = WitlyBoardCoordinator(parameters: WitlyMadeUp.boardParameters())
    
    override class var name: String {
        "boardEnd"
    }
    
    override var view: AnyView {
        AnyView(board.toPresentable().defaultScrollAnchor(.bottom))
    }
}

final class WitlyMadeUpFindScreen: WitlyMadeUpScreen {
    override class var name: String {
        "find"
    }
    
    override var view: AnyView {
        WitlyFindPreview.view(query: "")
    }
}

final class WitlyMadeUpFindResultsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "findResults"
    }
    
    override var view: AnyView {
        WitlyFindPreview.view(query: "lock")
    }
}

final class WitlyMadeUpFindFlirtingScreen: WitlyMadeUpScreen {
    override class var name: String {
        "findFlirting"
    }
    
    override var view: AnyView {
        WitlyFindPreview.view(query: "Flirting", showsFlirting: true)
    }
}

final class WitlyMadeUpFindNothingScreen: WitlyMadeUpScreen {
    override class var name: String {
        "findNothing"
    }
    
    override var view: AnyView {
        WitlyFindPreview.view(query: "zebra")
    }
}

private enum WitlyFindPreview {
    static func view(query: String, showsFlirting: Bool = false) -> AnyView {
        AnyView(ElementNavigationStack { WitlyFindSettingScreen(query: query, hidden: { showsFlirting ? [] : [.flirting] }, onOpen: { _ in }) })
    }
}

/// Written already, and unlocked.
final class WitlyMadeUpRulesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "rules"
    }
    
    override var view: AnyView {
        let knows = WitlyKnows.preview(service: WitlyMadeUp.rules)
        return AnyView(ElementNavigationStack { WitlyRulesScreen(model: .init(loader: knows.loader), lock: knows.lock) { _ in } })
    }
}

/// Nothing written yet.
final class WitlyMadeUpRulesEmptyScreen: WitlyMadeUpScreen {
    override class var name: String {
        "rulesEmpty"
    }
    
    override var view: AnyView {
        let knows = WitlyKnows.preview(service: .init())
        return AnyView(ElementNavigationStack { WitlyRulesScreen(model: .init(loader: knows.loader), lock: knows.lock) { _ in } })
    }
}
#endif
