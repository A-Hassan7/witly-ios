//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

// The pages behind the Board. Each is opened on it, so that it has its way back.

final class WitlyMadeUpNotificationsScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "notifications"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        WitlyMadeUp.boardParameters(clientProxy: WitlyMadeUp.accountProxy(status: nil))
    }
    
    override var setting: WitlySetting? {
        .notifications
    }
}

final class WitlyMadeUpNotificationsOffScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "notificationsOff"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        let userSettings = UserSettings.mock()
        userSettings.account.enableNotifications = false
        return WitlyMadeUp.boardParameters(clientProxy: WitlyMadeUp.accountProxy(status: nil), userSettings: userSettings)
    }
    
    override var setting: WitlySetting? {
        .notifications
    }
}

/// The iPhone doesn't let Witly show any.
final class WitlyMadeUpNotificationsBlockedScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "notificationsBlocked"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        WitlyMadeUp.boardParameters(clientProxy: WitlyMadeUp.accountProxy(status: nil), alerts: .denied)
    }
    
    override var setting: WitlySetting? {
        .notifications
    }
}

/// Groups have another rule than chats with one person.
final class WitlyMadeUpNotificationsDifferentScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "notificationsDifferent"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        WitlyMadeUp.boardParameters(clientProxy: WitlyMadeUp.accountProxy(status: nil, rule: .mentionsAndKeywordsOnly, pairs: .allMessages))
    }
    
    override var setting: WitlySetting? {
        .notifications
    }
}

/// With the note about encrypted chats.
final class WitlyMadeUpAllChatsScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "allChats"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        WitlyMadeUp.boardParameters(clientProxy: WitlyMadeUp.accountProxy(status: nil, rule: .mentionsAndKeywordsOnly, canAlertForMentionsOnly: false))
    }
    
    override var setting: WitlySetting? {
        .allChats
    }
}

final class WitlyMadeUpSoundScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "sound"
    }
    
    override var setting: WitlySetting? {
        .sound
    }
}

final class WitlyMadeUpPrivacyScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "privacy"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        WitlyMadeUp.boardParameters(clientProxy: WitlyMadeUp.accountProxy(status: nil))
    }
    
    override var setting: WitlySetting? {
        .privacy
    }
}

/// Privacy and lock with "Show when I read and type". `WITLY_READS=waiting` names Instagram until it is asked about again, `refused` changes
/// nothing, `offline` never answers, and `old` is a server without the switch.
final class WitlyMadeUpReadMarksScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "readMarks"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        WitlyMadeUp.boardParameters(clientProxy: WitlyMadeUp.accountProxy(status: nil))
    }
    
    override var setting: WitlySetting? {
        .privacy
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let bridges = WitlyMadeUp.bridgesAnswer([.whatsapp: .connected, .instagram: .connected])
        return super.answers.merging(readMarks) { $1 }.merging(["GET /bridges": .init(bridges)]) { $1 }
    }
    
    private var readMarks: [String: WitlyMadeUpAnswer] {
        let on = WitlyMadeUpAnswer(Self.json(isOn: true))
        switch ProcessInfo.witlySetting("WITLY_READS") {
        case "old":
            return [:]
        case "offline":
            var offline = on
            offline.isOffline = true
            return [Self.get: offline]
        case "refused":
            return [Self.get: on, Self.put: .init(#"{"detail": "Invented"}"#, status: 500)]
        case let setting:
            return [Self.get: on, Self.put: Self.change(toOn: false, isWaiting: setting == "waiting", changesLeft: 10)]
        }
    }
    
    private static let get = "GET /account/read-marks"
    private static let put = "PUT /account/read-marks"
    
    /// Each change answers the next one the other way round.
    private static func change(toOn isOn: Bool, isWaiting: Bool, changesLeft: Int) -> WitlyMadeUpAnswer {
        var answer = WitlyMadeUpAnswer(json(isOn: isOn, waiting: isWaiting ? #""instagram""# : ""))
        answer.changes[get] = .init(json(isOn: isOn))
        if changesLeft > 0 {
            answer.changes[put] = change(toOn: !isOn, isWaiting: isWaiting, changesLeft: changesLeft - 1)
        }
        return answer
    }
    
    private static func json(isOn: Bool, waiting: String = "") -> String {
        #"{"reads": \#(isOn), "typing": \#(isOn), "waiting": [\#(waiting)]}"#
    }
}

/// Witly could not make sure that the recovery code is saved.
final class WitlyMadeUpPrivacyNotConfirmedScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "privacyNotConfirmed"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        WitlyMadeUp.boardParameters(isCodeConfirmed: false, clientProxy: WitlyMadeUp.accountProxy(status: nil))
    }
    
    override var setting: WitlySetting? {
        .privacy
    }
}

final class WitlyMadeUpStatusScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "status"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        WitlyMadeUp.boardParameters(clientProxy: WitlyMadeUp.accountProxy(status: WitlyStatus.presets[3]))
    }
    
    override var setting: WitlySetting? {
        .status
    }
}

/// In the user's own words.
final class WitlyMadeUpStatusOwnScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "statusOwn"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        WitlyMadeUp.boardParameters(clientProxy: WitlyMadeUp.accountProxy(status: .init(text: "Band practice", emoji: "🎸")))
    }
    
    override var setting: WitlySetting? {
        .status
    }
}

final class WitlyMadeUpHelpScreen: WitlyMadeUpBoardScreen {
    override class var name: String {
        "help"
    }
    
    override var parameters: WitlyBoardCoordinatorParameters {
        let userSettings = UserSettings.mock()
        userSettings.app.developerOptionsEnabled = true
        return WitlyMadeUp.boardParameters(userSettings: userSettings)
    }
    
    override var setting: WitlySetting? {
        .help
    }
}

/// What Privacy policy and Terms open.
final class WitlyMadeUpTestingNoteScreen: WitlyMadeUpScreen {
    override class var name: String {
        "testingNote"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { _ in WitlyTestingNote() })
    }
}

/// A page that Element's coordinators open, on top of another, so that it has its back button.
struct WitlyMadeUpPushed<Page: View>: View {
    @ViewBuilder let page: () -> Page
    @State private var isOpen = true
    
    var body: some View {
        ElementNavigationStack {
            WitlyTokens.paper.ignoresSafeArea()
                .navigationDestination(isPresented: $isOpen) { page() }
        }
    }
}

/// The profile, on the view model of Element's page.
final class WitlyMadeUpProfileScreen: WitlyMadeUpScreen {
    private static var kept: [Any] = []
    
    override class var name: String {
        "profile"
    }
    
    override var view: AnyView {
        let parameters = WitlyMadeUp.boardParameters(clientProxy: WitlyMadeUp.accountProxy(status: WitlyStatus.presets[3]))
        let board = WitlyBoardCoordinator(parameters: parameters)
        let viewModel = UserDetailsEditScreenViewModel(userSession: parameters.userSession,
                                                       mediaUploadingPreprocessor: .init(userSettings: parameters.userSession.userSettings),
                                                       appMediator: AppMediatorMock(.init()),
                                                       userIndicatorController: parameters.userIndicatorController)
        Self.kept = [board, viewModel]
        return AnyView(WitlyMadeUpPushed { board.profilePage(viewModel.context) })
    }
}

class WitlyMadeUpReportScreen: WitlyMadeUpScreen {
    private static var kept: BugReportScreenViewModel?
    
    override class var name: String {
        "report"
    }
    
    var text: String {
        ""
    }
    
    var screenshot: UIImage? {
        nil
    }
    
    override var view: AnyView {
        let viewModel = BugReportScreenViewModel(flow: .userSession(UserSessionMock(.init(clientProxy: WitlyMadeUp.clientProxy))),
                                                 bugReportService: BugReportServiceMock(.init()), bugReportHook: DefaultBugReportHook(), logFiles: [],
                                                 screenshot: screenshot, isModallyPresented: false)
        viewModel.context.reportText = text
        Self.kept = viewModel
        return AnyView(WitlyMadeUpPushed { WitlyReportScreen(context: viewModel.context) })
    }
}

/// Ready to send, with a screenshot.
final class WitlyMadeUpReportFilledScreen: WitlyMadeUpReportScreen {
    override class var name: String {
        "reportFilled"
    }
    
    override var text: String {
        "I tapped a photo and nothing happened. I expected it to open."
    }
    
    override var screenshot: UIImage? {
        Asset.Images.appLogo.image
    }
}
#endif
