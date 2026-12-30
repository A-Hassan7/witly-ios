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
        return parameters.navigationStackCoordinator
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
        super.answers.merging(["GET /bridges": .init("[" + [("whatsapp", "CONNECTED"), ("instagram", "CONNECTED"), ("slack", "DISCONNECTED")].map {
            #"{"service": "\#($0)", "deploy_status": "READY", "registration_status": "REGISTERED", "login_status": "\#($1)", "remote_state": "\#($1)", "status_stale": false}"#
        }.joined(separator: ", ") + "]")]) { $1 }
    }
}

/// What a tap on "2 things need you" opens.
final class WitlyMadeUpBoardNeedsSheetScreen: WitlyMadeUpScreen {
    override class var name: String {
        "boardNeedsSheet"
    }
    
    override var view: AnyView {
        AnyView(WitlyTokens.paper.ignoresSafeArea().sheet(isPresented: .constant(true)) {
            WitlyBoardNeedsSheet(needs: [.saveCode, .reconnect(.slack)]) { _ in }
        })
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

final class WitlyMadeUpFindNothingScreen: WitlyMadeUpScreen {
    override class var name: String {
        "findNothing"
    }
    
    override var view: AnyView {
        WitlyFindPreview.view(query: "zebra")
    }
}

private enum WitlyFindPreview {
    static func view(query: String) -> AnyView {
        AnyView(ElementNavigationStack { WitlyFindSettingScreen(query: query, hidden: []) { _ in } })
    }
}

/// Written already, and unlocked.
final class WitlyMadeUpRulesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "rules"
    }
    
    override var view: AnyView {
        let knows = WitlyKnows.preview(service: WitlyMadeUp.rules)
        return AnyView(ElementNavigationStack { WitlyRulesScreen(model: .init(loader: knows.loader), lock: knows.lock) { } })
    }
}

/// Nothing written yet.
final class WitlyMadeUpRulesEmptyScreen: WitlyMadeUpScreen {
    override class var name: String {
        "rulesEmpty"
    }
    
    override var view: AnyView {
        let knows = WitlyKnows.preview(service: .init())
        return AnyView(ElementNavigationStack { WitlyRulesScreen(model: .init(loader: knows.loader), lock: knows.lock) { } })
    }
}
#endif
