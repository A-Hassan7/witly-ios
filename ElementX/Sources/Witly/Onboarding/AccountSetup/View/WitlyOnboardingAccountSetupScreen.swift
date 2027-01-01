//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// I2-2: the account-setup waiting screen. A line that changes stands over an indeterminate bar, under a stable "Setting up your Witly…".
/// No technical terminology, no percentage/timers — this should feel alive, not frozen, for however long the wait takes. It has no way back,
/// as the form that made the account is below it. After two minutes, and on the white pages after a failure, there is "Log out" instead. While
/// the server doesn't answer it stops, and says that the set-up is paused.
struct WitlyOnboardingAccountSetupScreen: View {
    private static let remarks = [
        "Getting your chats a comfy little home…",
        "Warming up the wit…",
        "Making room for the group chat chaos…",
        "Teaching the servers some manners…",
        "Sharpening the comebacks…",
        "Preparing for messages you definitely won't overthink…",
        "Making you look suspiciously quick-witted…",
        "Almost ready for the chaos…"
    ]
    
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    let context: WitlyOnboardingAccountSetupViewModelType.Context
    
    @State private var index = 0
    
    private var isTakingLong: Bool {
        context.viewState.phase == .takingLong
    }
    
    var body: some View {
        Group {
            switch context.viewState.phase {
            case .working, .takingLong: working
            case .paused(let isTakingLong): paused(canLogOut: isTakingLong)
            case .failed(.accountDeletion): deleting
            case .failed(.other): failed
            }
        }
        .navigationBarBackButtonHidden()
        .interactiveDismissDisabled()
        .onChange(of: context.viewState.phase) { old, new in announce(new, after: old) }
    }
    
    /// Each of them once.
    private func announce(_ phase: WitlyAccountSetupPhase, after old: WitlyAccountSetupPhase) {
        switch (old, phase) {
        case (_, .failed), (.failed, _):
            // Another page in the same place. VoiceOver goes to its title and says that.
            AccessibilityNotification.ScreenChanged().post()
        case (.paused, .paused):
            break
        case (_, .paused):
            let paused = "\(UntranslatedL10n.screenWitlySetupPausedTitle). \(UntranslatedL10n.screenWitlySetupPausedMessage)"
            AccessibilityNotification.Announcement(paused).post()
        case (.paused, _):
            AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlySetupTitle).post()
        case (_, .takingLong):
            AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlySetupSlow).post()
        case (_, .working):
            break
        }
    }
    
    private var working: some View {
        WitlyWayInCoralPage(mascot: .think, title: UntranslatedL10n.screenWitlySetupTitle, aboveContent: 10) {
            VStack(spacing: 16) {
                remark
                WitlyIndeterminateBar(color: WitlyAccent.coral.onFill, track: WitlyAccent.coral.onFill.opacity(0.17), height: 4)
                    .frame(width: 216)
            }
        } buttons: {
            if isTakingLong {
                coralLogOut
            }
        }
        .animation(reduceMotion ? nil : .elementDefault, value: isTakingLong)
        .task(id: isTakingLong) {
            while !isTakingLong, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                withAnimation(reduceMotion ? nil : .elementDefault) {
                    index += 1
                }
            }
        }
    }
    
    private func paused(canLogOut: Bool) -> some View {
        WitlyWayInCoralPage(mascot: .off, title: UntranslatedL10n.screenWitlySetupPausedTitle,
                            message: UntranslatedL10n.screenWitlySetupPausedMessage) {
            EmptyView()
        } buttons: {
            if canLogOut {
                coralLogOut
            }
        }
    }
    
    private var coralLogOut: some View {
        WitlyWayInCoralLink(title: UntranslatedL10n.screenWitlyAccountLogoutTitle) {
            context.send(viewAction: .logOut)
        }
        .accessibilityIdentifier("witlySetupLogOutButton")
    }
    
    /// As high as the longest one, so that nothing moves when they change.
    private var remark: some View {
        ZStack(alignment: .top) {
            ForEach(Self.remarks, id: \.self) { remark in
                Text(remark)
                    .hidden()
            }
            Text(UntranslatedL10n.screenWitlySetupSlow)
                .hidden()
            if isTakingLong {
                Text(UntranslatedL10n.screenWitlySetupSlow)
                    .transition(.opacity)
            } else {
                Text(Self.remarks[index % Self.remarks.count])
                    .id(index)
                    .transition(.opacity)
            }
        }
        .font(WitlyTokens.Fonts.body)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
    
    private var failed: some View {
        WitlyWayInPage(mark: .mascot(.none), title: UntranslatedL10n.screenWitlySetupFailedTitle,
                       message: UntranslatedL10n.screenWitlySetupFailedMessage, messageIdentifier: "witlySetupErrorMessage") {
            EmptyView()
        } buttons: {
            WitlyMainButton(title: L10n.actionTryAgain) {
                context.send(viewAction: .tryAgain)
            }
            .accessibilityIdentifier("witlySetupTryAgainButton")
            WitlyTextButton(title: UntranslatedL10n.screenWitlyAccountLogoutTitle) {
                context.send(viewAction: .logOut)
            }
            .accessibilityIdentifier("witlySetupLogOutButton")
        }
    }
    
    private var deleting: some View {
        WitlyWayInPage(mark: .mascot(.none), title: UntranslatedL10n.screenWitlySetupDeletingTitle,
                       message: UntranslatedL10n.screenWitlySetupDeletingMessage, messageIdentifier: "witlySetupErrorMessage") {
            EmptyView()
        } buttons: {
            WitlyMainButton(title: UntranslatedL10n.screenWitlyAccountLogoutTitle) {
                context.send(viewAction: .logOut)
            }
            .accessibilityIdentifier("witlySetupLogOutButton")
        }
    }
}

// MARK: - Previews

struct WitlyOnboardingAccountSetupScreen_Previews: PreviewProvider, TestablePreview {
    static let viewModel = WitlyOnboardingAccountSetupViewModel.endless(.working)
    static let longViewModel = WitlyOnboardingAccountSetupViewModel.endless(.takingLong)
    static let failedViewModel = WitlyOnboardingAccountSetupViewModel.endless(.failed(.other))
    static let pausedViewModel = WitlyOnboardingAccountSetupViewModel.endless(.paused(isTakingLong: false))
    static let pausedLongViewModel = WitlyOnboardingAccountSetupViewModel.endless(.paused(isTakingLong: true))
    static let deletingViewModel = WitlyOnboardingAccountSetupViewModel.endless(.failed(.accountDeletion))
    
    static var previews: some View {
        WitlyOnboardingAccountSetupScreen(context: viewModel.context)
            .previewDisplayName("Working")
        WitlyOnboardingAccountSetupScreen(context: longViewModel.context)
            .previewDisplayName("Taking long")
        WitlyOnboardingAccountSetupScreen(context: failedViewModel.context)
            .previewDisplayName("Failed")
        WitlyOnboardingAccountSetupScreen(context: pausedViewModel.context)
            .previewDisplayName("Paused")
        WitlyOnboardingAccountSetupScreen(context: pausedLongViewModel.context)
            .previewDisplayName("Paused for long")
        WitlyOnboardingAccountSetupScreen(context: deletingViewModel.context)
            .previewDisplayName("Account deletion")
    }
}

extension WitlyOnboardingAccountSetupViewModel {
    /// A setup that never ends and asks no server, for previews and made-up screens.
    static func endless(_ phase: WitlyAccountSetupPhase = .working, connection: WitlySetupConnection = .init { true }) -> WitlyOnboardingAccountSetupViewModel {
        let preparer = WitlyMatrixSessionPreparer(restore: { _ in .failure(.failedRestoringSession(CancellationError())) },
                                                  readiness: { _ in .failure(.syncDidNotStart) })
        let gate = WitlyOnboardingSessionGate(provision: {
            try await Task.sleep(for: .seconds(86400))
            throw CancellationError()
        }, preparer: preparer)
        let viewModel = WitlyOnboardingAccountSetupViewModel(sessionGate: gate, connection: connection)
        viewModel.state.phase = phase
        return viewModel
    }
}
