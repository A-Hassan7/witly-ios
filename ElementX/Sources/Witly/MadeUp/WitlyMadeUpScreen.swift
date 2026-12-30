//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Compound
import SwiftUI

/// A screen shown on made-up data, without a server or an account. Start a debug build in the simulator with
/// `UI_TESTS_SCREEN=witlyMadeUp WITLY_SCREEN=<name>`, see `AGENTS.md` §13.
///
/// For a new screen, add a case and a line in `view`.
enum WitlyMadeUpScreen: String, CaseIterable {
    /// The whole app on the invented chats, in the bottom bar with `WITLY_BAR=1`.
    case app
    /// The same, with the first chat open.
    case chat
    /// The shared parts: colours, mascot, moods and kinds.
    case parts
    
    static var requested: Self {
        ProcessInfo.processInfo.environment["WITLY_SCREEN"].flatMap(Self.init) ?? .app
    }
    
    private static var session: UserSessionFlowCoordinator?
    
    @ViewBuilder
    private var view: some View {
        switch self {
        case .app, .chat: EmptyView()
        case .parts: WitlyMadeUpPartsScreen()
        }
    }
    
    /// Nil when the screen has put itself into the navigation, as the whole app does.
    func start(navigationRootCoordinator: NavigationRootCoordinator, windowManager: SecureWindowManagerProtocol,
               appSettings: AppSettings, analytics: AnalyticsServiceProtocol) -> CoordinatorProtocol? {
        WitlyCompoundHook().override(colors: Color.compound, uiColors: UIColor.compound)
        guard self == .app || self == .chat else { return WitlyMadeUpCoordinator(view: AnyView(view)) }
        
        appSettings.hasRunIdentityConfirmationOnboarding = true
        appSettings.hasRunNotificationPermissionsOnboarding = true
        appSettings.analyticsConsentState = .optedOut
        
        let appMediator = AppMediatorMock(.init())
        appMediator.windowManager = windowManager
        let flowParameters = CommonFlowParameters(userSession: UserSessionMock(.init(clientProxy: WitlyMadeUp.clientProxy)),
                                                  bugReportService: BugReportServiceMock(.init()),
                                                  elementCallService: ElementCallServiceMock(.init()),
                                                  timelineControllerFactory: WitlyMadeUp.timelineControllerFactory,
                                                  emojiProvider: EmojiProvider(appSettings: appSettings),
                                                  linkMetadataProvider: LinkMetadataProvider(),
                                                  appMediator: appMediator,
                                                  appSettings: appSettings,
                                                  appHooks: AppHooks(),
                                                  analytics: analytics,
                                                  userIndicatorController: UserIndicatorControllerMock(),
                                                  notificationManager: NotificationManagerMock(),
                                                  stateMachineFactory: StateMachineFactory())
        let session = UserSessionFlowCoordinator(isNewLogin: false, navigationRootCoordinator: navigationRootCoordinator,
                                                 appLockService: AppLockService(keychainController: KeychainControllerMock(), appSettings: appSettings),
                                                 flowParameters: flowParameters)
        Self.session = session
        session.start()
        if self == .chat {
            session.handleAppRoute(.room(roomID: WitlyMadeUp.chats[0].id, via: []), animated: false)
        }
        return nil
    }
}

private final class WitlyMadeUpCoordinator: CoordinatorProtocol {
    private let view: AnyView
    
    init(view: AnyView) {
        self.view = view
    }
    
    func toPresentable() -> AnyView {
        view
    }
}

/// Everything that the screens of the redesign share, to compare with the drawing.
private struct WitlyMadeUpPartsScreen: View {
    private let neutrals: [(String, Color)] = [
        ("paper", WitlyTokens.paper), ("soft", WitlyTokens.soft), ("field", WitlyTokens.field), ("input", WitlyTokens.input),
        ("edge", WitlyTokens.edge), ("muted", WitlyTokens.muted), ("ink", WitlyTokens.ink), ("danger", WitlyTokens.danger),
        ("destroy", WitlyTokens.destroy), ("wall", WitlyTokens.wall)
    ]
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(WitlyAccent.allCases) { accent in
                    HStack(spacing: 8) {
                        chip(accent.rawValue, accent.onFill, on: accent.fill)
                        chip("tint", accent.text, on: accent.tint)
                        chip("bubble", accent.onBubble, on: accent.bubble)
                        WitlyMascotView(.idea, size: 40).environment(\.witlyAccent, accent)
                    }
                }
                LazyVGrid(columns: [.init(.adaptive(minimum: 76))]) {
                    ForEach(neutrals, id: \.0) { name, color in
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: WitlyTokens.Radius.textBox).fill(color).stroke(WitlyTokens.edge).frame(height: 40)
                            Text(name).font(.compound.bodyXS)
                        }
                    }
                }
                ForEach(WitlyMadeUp.moods) { mood in
                    Text("\(mood.emoji) \(mood.name): \(WitlyMadeUp.replies.first { $0.mood == mood }?.text ?? "")").font(.compound.bodySM)
                }
                ForEach(WitlyMadeUp.kinds) { kind in
                    Label { Text("\(kind.name), \(kind.price() ?? 0) credits") } icon: { kind.image }.font(.compound.bodyMD)
                }
            }
            .padding(WitlyTokens.Space.screenEdge)
        }
        .foregroundStyle(WitlyTokens.ink)
        .background(WitlyTokens.paper)
    }
    
    private func chip(_ name: String, _ text: Color, on background: Color) -> some View {
        Text(name)
            .font(.compound.bodySMSemibold)
            .foregroundStyle(text)
            .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
            .background(background, in: .capsule)
    }
}
#endif
