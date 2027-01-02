//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

// The pages of "Start fresh". None of them can reach a server, an account or the keychain.

extension WitlyMadeUp {
    static func startFresh(_ startFresh: StartFresh, signIn: Deletion = .init(), provider: String = "google",
                           page: WitlyStartFreshModel.Page? = nil, hasNoSignal: Bool = false, freshStart: WitlyFreshStart? = nil) -> AnyView {
        let end = StartFreshEnd()
        let model = WitlyStartFreshModel(startFresh: startFresh, accountService: Deletion.Account(provider: provider), signInService: signIn,
                                         actions: .init(loadApps: {
                                             // With `WITLY_APPS=whatsapp` only one, and with `none` none.
                                             switch ProcessInfo.witlySetting("WITLY_APPS") {
                                             case "whatsapp": [.whatsapp]
                                             case "none": []
                                             default: WitlyPlatform.allCases
                                             }
                                         }, hasMoreDevices: { _ in ProcessInfo.witlySetting("WITLY_DEVICES") != "two" },
                                         isOwner: { true }, askLogOut: { show, logOut in show(.witlyLogOut(id: "logOut", unsent: nil, logOut: logOut)) },
                                         copyCode: { _ in })) { end.value = $0 }
        if let freshStart {
            model.ask(about: freshStart, isTakingBack: ProcessInfo.witlySetting("WITLY_TAKE_BACK") == "page", with: wasThisYou)
            model.canOpenDevices = { ProcessInfo.witlySetting("WITLY_CONFIRMED") != "0" }
        }
        if let page {
            model.stand(on: page, hasNoSignal: hasNoSignal, code: page == .done ? StartFresh.code : nil)
        }
        return WitlyMadeUp.page(WitlyMadeUpStartFreshView(model: model, end: end), keeping: model)
    }
    
    /// Nobody is asked, and nothing stays.
    private static var wasThisYou: WitlyWasThisYou {
        .init(userID: me.id, actions: .init(load: { [] }, answer: { _ in }), defaults: UserDefaults(suiteName: "made-up-\(UUID().uuidString)") ?? .standard)
    }
    
    /// Of another device. With `WITLY_NAME=none` that has no name.
    static var freshStart: WitlyFreshStart {
        .init(deviceID: "made-up", deviceName: ProcessInfo.witlySetting("WITLY_NAME") == "none" ? nil : "iPhone 17",
              date: .now.addingTimeInterval(-3600), resetIDs: ["made-up"])
    }
    
    @Observable
    fileprivate final class StartFreshEnd {
        var value: WitlyStartFreshModel.End?
    }
    
    /// Says yes to everything, unless it is told otherwise.
    final class StartFresh: WitlyStartingFresh {
        static let code = WitlyRecoveryCode(rawValue: "MADE UPMA DEUP MADE UPMA DEUP MADE UPMA DEUP")
        
        private(set) var state: WitlyStartFreshMark.State?
        var onWaiting: ((Bool) -> Void)?
        private(set) var hasSignedOthersOut = false
        private var hasPasscodeNow: Bool
        /// How often Face ID isn't right.
        private var refusals: Int
        private let isBackupMissing: Bool
        /// How the first tries end.
        private var outcomes: [WitlyStartFresh.Outcome]
        
        init(state: WitlyStartFreshMark.State? = nil, hasPasscode: Bool = true, refusals: Int = 0, isBackupMissing: Bool = false,
             outcomes: [WitlyStartFresh.Outcome] = []) {
            self.state = state
            hasPasscodeNow = hasPasscode
            self.refusals = refusals
            self.isBackupMissing = isBackupMissing
            self.outcomes = outcomes
        }
        
        /// Somebody sets one after the first look.
        var hasPasscode: Bool {
            defer { hasPasscodeNow = true }
            return hasPasscodeNow
        }
        
        func pagesOpened() { }
        
        func rememberAccount() async -> Bool {
            true
        }
        
        func stop() -> Bool {
            state == nil
        }
        
        func wasStartedElsewhere() async -> Bool {
            false
        }
        
        func isWithoutBackup() async -> Bool {
            isBackupMissing
        }
        
        func lookAgain() async -> WitlyStartFresh.Reason? {
            nil
        }
        
        func run(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge, isTakingBack: Bool,
                 onConfirmed: @escaping () -> Void) async -> WitlyStartFresh.Outcome {
            guard refusals == 0 else {
                refusals -= 1
                return state == nil ? .nothingChanged(.notConfirmed) : .unfinished(.notConfirmed)
            }
            onConfirmed()
            // Long enough for a look at the page.
            try? await Task.sleep(for: .seconds(4))
            hasSignedOthersOut = isTakingBack && outcomes.first != .nothingChanged(.othersStillSignedIn)
            let outcome = outcomes.isEmpty ? .done(Self.code) : outcomes.removeFirst()
            if case .unfinished = outcome {
                state = .begun
            } else {
                state = nil
            }
            return outcome
        }
        
        func goOn() async -> WitlyStartFresh.Outcome {
            .done(Self.code)
        }
    }
}

private struct WitlyMadeUpStartFreshView: View {
    let model: WitlyStartFreshModel
    let end: WitlyMadeUp.StartFreshEnd
    
    var body: some View {
        if let value = end.value {
            Text(verbatim: "Left: \(value)")
        } else {
            WitlyStartFreshScreen(model: model)
        }
    }
}

/// Every step works from here to the new code, and nothing is changed.
final class WitlyMadeUpStartFreshScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFresh"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init())
    }
}

/// The iPhone has no passcode. After "Try again" it has one.
final class WitlyMadeUpStartFreshNoPasscodeScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshNoPasscode"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(hasPasscode: false))
    }
}

/// The sign-in fails.
final class WitlyMadeUpStartFreshNotSignedInScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshNotSignedIn"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(), signIn: .init(signInFailure: .reauthFailed))
    }
}

/// Witly's server doesn't answer.
final class WitlyMadeUpStartFreshOfflineScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshOffline"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(), signIn: .init(challengeFailure: .networkUnavailable))
    }
}

/// The account's homeserver is too old for it.
final class WitlyMadeUpStartFreshNotYetScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshNotYet"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(), signIn: .init(challengeFailure: .homeserverOutdated))
    }
}

/// An account with an email address, so a password or a code.
final class WitlyMadeUpStartFreshEmailScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshEmail"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(), provider: "email")
    }
}

/// Face ID isn't right the first time.
final class WitlyMadeUpStartFreshNotConfirmedScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshNotConfirmed"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(refusals: 1))
    }
}

/// It fails the first time, before anything has changed.
final class WitlyMadeUpStartFreshRefusedScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshRefused"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(outcomes: [.nothingChanged(.connection)]))
    }
}

/// It stops in the middle the first time.
final class WitlyMadeUpStartFreshCutScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshCut"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(outcomes: [.unfinished(.connection)]))
    }
}

/// No backup runs for the account, so the first page says that one comes on.
final class WitlyMadeUpStartFreshWithoutBackupScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshWithoutBackup"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(isBackupMissing: true))
    }
}

/// Another device has started fresh since the pages opened.
final class WitlyMadeUpStartFreshElsewhereScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshElsewhere"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(outcomes: [.nothingChanged(.startedElsewhere)]))
    }
}

/// Another device has changed the account since the pages opened.
final class WitlyMadeUpStartFreshChangedScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshChanged"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(outcomes: [.nothingChanged(.changed)]))
    }
}

/// An interrupted one that the server can't finish right now, the first time.
final class WitlyMadeUpStartFreshNotNowScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshNotNow"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(state: .begun, outcomes: [.unfinished(.later)]))
    }
}

/// An interrupted one that this phone can't finish.
final class WitlyMadeUpStartFreshCannotFinishScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshCannotFinish"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(state: .begun, outcomes: [.unfinished(.signedOut)]))
    }
}

/// An interrupted one of an account that is being deleted.
final class WitlyMadeUpStartFreshBeingDeletedScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshBeingDeleted"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(state: .begun, outcomes: [.unfinished(.beingDeleted)]))
    }
}

final class WitlyMadeUpStartFreshConfirmScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshConfirm"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(), page: .confirm)
    }
}

final class WitlyMadeUpStartFreshRunningScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshRunning"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(), page: .running)
    }
}

final class WitlyMadeUpStartFreshWaitingScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshWaiting"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(), page: .running, hasNoSignal: true)
    }
}

/// An interrupted one is finished from here.
final class WitlyMadeUpStartFreshUnfinishedScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshUnfinished"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(state: .begun))
    }
}

/// The page Recovery code while one isn't finished. "Finish" says that Witly can't connect.
final class WitlyMadeUpRecoveryUnfinishedScreen: WitlyMadeUpScreen {
    override static var name: String {
        "recoveryUnfinished"
    }
    
    override var view: AnyView {
        let answer = WitlyStartFreshFlow.requests.sink { request in
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                request.onAnswer(.noConnection)
            }
        }
        return WitlyMadeUp.page(WitlyUnfinishedStartPage(userID: WitlyMadeUp.me.id, isUnfinished: { true }, page: { EmptyView() }), keeping: answer)
    }
}

/// Chats after the pages closed by themselves.
final class WitlyMadeUpStartFreshWayBackScreen: WitlyMadeUpInboxScreen {
    override static var name: String {
        "startFreshWayBack"
    }
    
    override func start(in context: Context) -> CoordinatorProtocol? {
        WitlyWayBackNotice.shared.show()
        return super.start(in: context)
    }
}

/// "Was this you?", and from "It wasn't me" on all the way to the new code. With `WITLY_TAKE_BACK=unconfirmed` or `signedOut` the first try fails,
/// and with `page` it opens on "Take your account back".
final class WitlyMadeUpWasThisYouScreen: WitlyMadeUpScreen {
    override static var name: String {
        "wasThisYou"
    }
    
    override var view: AnyView {
        let outcomes: [WitlyStartFresh.Outcome] = switch ProcessInfo.witlySetting("WITLY_TAKE_BACK") {
        case "unconfirmed": [.nothingChanged(.othersStillSignedIn)]
        case "signedOut": [.nothingChanged(.connection)]
        default: []
        }
        let isNotYet = ProcessInfo.witlySetting("WITLY_TAKE_BACK") == "notYet"
        return WitlyMadeUp.startFresh(.init(outcomes: outcomes), signIn: .init(challengeFailure: isNotYet ? .homeserverOutdated : nil),
                                      provider: ProcessInfo.witlySetting("WITLY_PROVIDER") ?? "google", freshStart: WitlyMadeUp.freshStart)
    }
}

/// Chats after taking the account back was put off. A tap on a button closes the notice.
final class WitlyMadeUpWasThisYouNoticeScreen: WitlyMadeUpInboxScreen {
    override static var name: String {
        "wasThisYouNotice"
    }
    
    override func start(in context: Context) -> CoordinatorProtocol? {
        WitlyWasThisYouNotice.shared.show(WitlyMadeUp.freshStart, onOpen: { WitlyWasThisYouNotice.shared.close() }, onAnswer: { _ in WitlyWasThisYouNotice.shared.close() })
        return super.start(in: context)
    }
}

final class WitlyMadeUpStartFreshDoneScreen: WitlyMadeUpScreen {
    override static var name: String {
        "startFreshDone"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startFresh(.init(), page: .done)
    }
}
#endif
