//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// I2-2: the account-setup waiting screen. A line that changes stands over an indeterminate bar, under a stable "Setting up your Witly…".
/// No technical terminology, no percentage/timers — this should feel alive, not frozen, for however long the wait takes. It has no way back,
/// as the form that made the account is below it. After two minutes, and on the white pages after a failure, there is "Log out" instead.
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
    
    /// Of the white page, if it shows.
    private var problemTitle: String? {
        guard case .failed(let failure) = context.viewState.phase else { return nil }
        return failure == .accountDeletion ? UntranslatedL10n.screenWitlySetupDeletingTitle : UntranslatedL10n.screenWitlySetupFailedTitle
    }
    
    var body: some View {
        Group {
            if case .failed(.accountDeletion) = context.viewState.phase {
                deleting
            } else if case .failed(let failure) = context.viewState.phase {
                failed(failure)
            } else {
                working
            }
        }
        .navigationBarBackButtonHidden()
        .interactiveDismissDisabled()
        .onChange(of: problemTitle) {
            // Another page in the same place. VoiceOver goes to its title and says that.
            AccessibilityNotification.ScreenChanged().post()
        }
        .onChange(of: isTakingLong) {
            guard isTakingLong else { return }
            AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlySetupSlow).post()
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
                WitlyWayInCoralLink(title: UntranslatedL10n.screenWitlyAccountLogoutTitle) {
                    context.send(viewAction: .logOut)
                }
                .accessibilityIdentifier("witlySetupLogOutButton")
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
    
    private func failed(_ failure: WitlySetupFailure) -> some View {
        WitlyWayInPage(mark: .mascot(.off), title: UntranslatedL10n.screenWitlySetupFailedTitle,
                       message: failure == .offline ? UntranslatedL10n.screenWitlySetupFailedOfflineMessage : UntranslatedL10n.screenWitlySetupFailedMessage,
                       isProblem: true, messageIdentifier: "witlySetupErrorMessage") {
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
        WitlyWayInPage(mark: .mascot(.off), title: UntranslatedL10n.screenWitlySetupDeletingTitle,
                       message: UntranslatedL10n.screenWitlySetupDeletingMessage,
                       isProblem: true, messageIdentifier: "witlySetupErrorMessage") {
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
    static let offlineViewModel = WitlyOnboardingAccountSetupViewModel.endless(.failed(.offline))
    static let deletingViewModel = WitlyOnboardingAccountSetupViewModel.endless(.failed(.accountDeletion))
    
    static var previews: some View {
        WitlyOnboardingAccountSetupScreen(context: viewModel.context)
            .previewDisplayName("Working")
        WitlyOnboardingAccountSetupScreen(context: longViewModel.context)
            .previewDisplayName("Taking long")
        WitlyOnboardingAccountSetupScreen(context: failedViewModel.context)
            .previewDisplayName("Failed")
        WitlyOnboardingAccountSetupScreen(context: offlineViewModel.context)
            .previewDisplayName("Failed offline")
        WitlyOnboardingAccountSetupScreen(context: deletingViewModel.context)
            .previewDisplayName("Account deletion")
    }
}

extension WitlyOnboardingAccountSetupViewModel {
    /// A setup that never ends and asks no server, for previews and made-up screens.
    static func endless(_ phase: WitlyAccountSetupPhase) -> WitlyOnboardingAccountSetupViewModel {
        let preparer = WitlyMatrixSessionPreparer(restore: { _ in .failure(.failedRestoringSession(CancellationError())) },
                                                  readiness: { _ in .failure(.syncDidNotStart) })
        let gate = WitlyOnboardingSessionGate(provision: {
            try await Task.sleep(for: .seconds(86400))
            throw CancellationError()
        }, preparer: preparer)
        let viewModel = WitlyOnboardingAccountSetupViewModel(sessionGate: gate)
        viewModel.state.phase = phase
        return viewModel
    }
}
