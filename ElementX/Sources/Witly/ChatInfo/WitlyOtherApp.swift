//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// What is known about each app that Witly brings chats from, to open it from a chat.
nonisolated struct WitlyOtherApp: Equatable {
    /// One row per app. None of the addresses leads to a chat: they open the app where the user left it.
    static let all = [
        // In WhatsApp's own help for developers.
        WitlyOtherApp(platform: .whatsapp, scheme: "whatsapp", address: "whatsapp://app", canBeChecked: true),
        // Meta only documents the scheme, and `app` is known from use.
        WitlyOtherApp(platform: .instagram, scheme: "instagram", address: "instagram://app", canBeChecked: true),
        // In Slack's own help for developers.
        WitlyOtherApp(platform: .slack, scheme: "slack", address: "slack://open", canBeChecked: true)
    ]
    
    let platform: WitlyPlatformIdentity
    let scheme: String
    let address: String
    /// Whether iOS says if the app is installed. It only does for a scheme in `LSApplicationQueriesSchemes`, in `target.yml`.
    /// Without that there is never a button.
    let canBeChecked: Bool
}

/// Asks iOS about the other apps, and opens them.
struct WitlyAppOpener {
    static let system = WitlyAppOpener { app in
        guard let url = URL(string: app.address) else { return false }
        return UIApplication.shared.canOpenURL(url)
    } open: { app in
        guard let url = URL(string: app.address) else { return false }
        return await UIApplication.shared.open(url)
    }
    
    /// That of the phone, or on made-up data an invented one, as a simulator has none of the apps.
    static var current: WitlyAppOpener {
        #if DEBUG
        if ProcessInfo.testScreenID == .witlyMadeUp {
            return WitlyMadeUp.appOpener
        }
        #endif
        return system
    }
    
    let isInstalled: (WitlyOtherApp) -> Bool
    /// Whether it opened.
    let open: (WitlyOtherApp) async -> Bool
}

/// "Open WhatsApp" for one chat. There is something to show only while the app is installed.
@Observable
final class WitlyOtherAppLink {
    private(set) var isInstalled = false
    
    let title: String
    /// Says that it doesn't lead to this chat.
    let note: String
    
    @ObservationIgnored private let app: WitlyOtherApp
    @ObservationIgnored private let opener: WitlyAppOpener
    @ObservationIgnored private var isOpening = false
    @ObservationIgnored private var cancellable: AnyCancellable?
    
    /// Nil for a chat that is from no other app.
    init?(platform: WitlyPlatformIdentity, opener: WitlyAppOpener = .current, notificationCenter: NotificationCenter = .default) {
        guard let app = WitlyOtherApp.all.first(where: { $0.platform == platform }), let name = platform.displayName else { return nil }
        self.app = app
        self.opener = opener
        title = UntranslatedL10n.screenWitlyChatOpenApp(name)
        note = UntranslatedL10n.screenWitlyChatOpenAppNote(name)
        check()
        
        // The user may have installed or deleted it meanwhile.
        cancellable = notificationCenter.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.check() }
    }
    
    /// For a page that has buttons to call. A call from Witly doesn't reach anybody in another app, so this takes their place.
    /// Nil if the chat is from no other app, and while the new chat info is off.
    static func inPlaceOfCalls(inRoom roomID: String?, clientProxy: ClientProxyProtocol, isOn: Bool = WitlyRedesign.showsChatInfo,
                               opener: WitlyAppOpener = .current) -> WitlyOtherAppLink? {
        guard isOn, let roomID, let platform = clientProxy.roomSummaryForIdentifier(roomID)?.platform else { return nil }
        return .init(platform: platform, opener: opener)
    }
    
    /// A second quick tap does nothing.
    func open() async {
        guard !isOpening else { return }
        isOpening = true
        defer { isOpening = false }
        
        let isOpened = await opener.open(app)
        MXLog.info("Opened \(app.platform.rawValue): \(isOpened)")
        if !isOpened {
            check()
        }
    }
    
    private func check() {
        isInstalled = app.canBeChecked && opener.isInstalled(app)
    }
}

extension RoomScreenViewState {
    /// Whether the top bar of a chat has Element's part for calls. The redesign's has no buttons to start one, but one that
    /// runs can be joined in every look.
    func witlyShowsCallControls(isNewLook: Bool) -> Bool {
        shouldShowCallButton && (hasOngoingCall || !isNewLook)
    }
}
