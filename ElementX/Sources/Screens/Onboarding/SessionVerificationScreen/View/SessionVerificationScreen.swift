//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Compound
import MatrixRustSDK
import SwiftUI

struct SessionVerificationScreen: View {
    enum AccessibilityFocus {
        case title
    }
    
    @ObservedObject var context: SessionVerificationScreenViewModel.Context
    @AccessibilityFocusState private var accessibilityFocus: AccessibilityFocus?
    
    var body: some View {
        FullscreenDialog {
            VStack(spacing: 24) { // WITLY SEAM (emoji check): for the wheel.
                VStack(spacing: 32) {
                    screenHeader
                    mainContent
                }
                
                if context.viewState.witlyShowsWheel {
                    ProgressView()
                        .tint(.compound.textSecondary)
                        .accessibilityHidden(true)
                }
            }
        } bottomContent: {
            actionButtons
        }
        .background()
        .backgroundStyle(.compound.bgCanvasDefault)
        .interactiveDismissDisabled()
        .navigationBarBackButtonHidden(context.viewState.verificationState == .verified)
        .toolbar { toolbar }
        // WITLY SEAM (emoji check): "Cancel" comes and goes in these, and the page would move with the bar.
        .toolbar(context.viewState.flow.isResponder ? .visible : .automatic, for: .navigationBar)
        .onChange(of: context.viewState.witlyShowsWheel) { _, showsWheel in // WITLY SEAM (emoji check): the button that was tapped is gone.
            if showsWheel {
                accessibilityFocus = .title
            }
        }
        .onChange(of: context.viewState.witlyOffersToAskAgain) { _, offersToAskAgain in // WITLY SEAM (emoji check): without moving the focus.
            if offersToAskAgain {
                AccessibilityNotification.Announcement(context.viewState.witlyAskAgainMessage).post()
            }
        }
        .onAppear {
            var announcement = AttributedString(L10n.a11ySessionVerificationTimeLimitedActionRequired)
            announcement.accessibilitySpeechAnnouncementPriority = .high
            AccessibilityNotification.Announcement(announcement).post()
        }
    }
    
    // MARK: - Private
    
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if context.viewState.witlyShowsCancelButton { // WITLY SEAM (emoji check)
            ToolbarItem(placement: .cancellationAction) {
                Button(L10n.actionCancel) {
                    context.send(viewAction: .cancel)
                }
            }
        }
    }
    
    private var screenHeader: some View {
        VStack(spacing: 0) {
            BigIcon(icon: context.viewState.headerIcon.keyPath,
                    style: context.viewState.headerIcon.style)
                .padding(.bottom, 16)
            
            Text(context.viewState.title ?? "")
                .font(.compound.headingMDBold)
                .multilineTextAlignment(.center)
                .foregroundColor(.compound.textPrimary)
                .padding(.bottom, 8)
                .accessibilityIdentifier(context.viewState.titleAccessibilityIdentifier)
                .onChange(of: context.viewState.title) { _, _ in
                    accessibilityFocus = .title
                }
                .accessibilityFocused($accessibilityFocus, equals: .title)
            
            Text(context.viewState.message)
                .font(.compound.bodyMD)
                .multilineTextAlignment(.center)
                .foregroundColor(.compound.textSecondary)
        }
    }
    
    @ViewBuilder
    private var mainContent: some View {
        switch context.viewState.verificationState {
        case .initial, .acceptingVerificationRequest, .requestingVerification, .verificationRequestAccepted, .startingSasVerification, .sasVerificationStarted:
            switch context.viewState.flow {
            case .deviceResponder(let details) where !context.viewState.witlyAsksItself: // WITLY SEAM (emoji check)
                SessionVerificationRequestDetailsView(details: details,
                                                      ownProfile: context.viewState.ownProfile,
                                                      isUserVerification: false,
                                                      mediaProvider: context.mediaProvider)
            case .userResponder(let details):
                SessionVerificationRequestDetailsView(details: details,
                                                      ownProfile: context.viewState.ownProfile,
                                                      isUserVerification: true,
                                                      mediaProvider: context.mediaProvider)
            default: // WITLY SEAM (no Element links): also `.userInitiator`.
                EmptyView()
            }
            
        case .showingChallenge(let emojis), .acceptingChallenge(let emojis), .decliningChallenge(let emojis):
            emojisPanel(with: emojis)
                .accessibilityIdentifier(A11yIdentifiers.sessionVerificationScreen.emojiWrapper)
        default:
            EmptyView()
        }
    }
    
    private func emojisPanel(with emojis: [SessionVerificationEmoji]) -> some View {
        VStack(spacing: 32) {
            HStack(spacing: 16) {
                ForEach(emojis.prefix(4), id: \.self) { emoji in
                    EmojiView(emoji: emoji)
                }
            }
            HStack(spacing: 16) {
                ForEach(emojis.suffix(from: 4), id: \.self) { emoji in
                    EmojiView(emoji: emoji)
                }
            }
        }
    }
    
    @ViewBuilder
    private var actionButtons: some View {
        switch context.viewState.verificationState {
        case .initial, .acceptingVerificationRequest, .requestingVerification,
             .verificationRequestAccepted, .startingSasVerification, .sasVerificationStarted, .cancelling:
            if !context.viewState.witlyShowsWheel { // WITLY SEAM (emoji check)
                VStack(spacing: 16) {
                    startVerificationButton
                    
                    if context.viewState.showIgnoreButton {
                        Button(L10n.actionIgnore) {
                            context.send(viewAction: .ignoreVerificationRequest)
                        }
                        .buttonStyle(.compound(.tertiary))
                        .accessibilityIdentifier(A11yIdentifiers.sessionVerificationScreen.ignoreVerificationRequest)
                        .disabled(context.viewState.isWaiting)
                    }
                }
            } else if context.viewState.witlyWaitsForTheOther {
                witlyAskAgain
            }
        case .cancelled:
            // WITLY SEAM (emoji check): "Try again" on both devices.
            VStack(spacing: 16) {
                Button(L10n.actionTryAgain) {
                    context.send(viewAction: .witlyTryAgain)
                }
                .buttonStyle(.compound(.primary))
                
                switch context.viewState.flow {
                case .deviceInitiator, .userInitiator:
                    EmptyView()
                case .deviceResponder, .userResponder:
                    Button(L10n.actionDone) {
                        context.send(viewAction: .done)
                    }
                    .buttonStyle(.compound(.tertiary))
                }
            }
            
        case .showingChallenge, .acceptingChallenge, .decliningChallenge:
            VStack(spacing: 16) {
                acceptChallengeButton
                
                declineChallengeButton
                    .opacity(context.viewState.isWaiting ? 0 : 1) // Keeps the space so the accept button doesn't move.
                    .disabled(context.viewState.isWaiting)
            }
            
        default:
            EmptyView()
        }
    }
    
    /// WITLY SEAM (emoji check): has its space from the start, so that nothing moves when it appears. It fades in and goes at once.
    private var witlyAskAgain: some View {
        let isShown = context.viewState.witlyOffersToAskAgain
        return ZStack {
            witlyAskAgainParts
                .witlyKeepsPlace()
            // Put in and taken out, as VoiceOver could still find parts that are only transparent.
            if isShown {
                witlyAskAgainParts
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
        }
        .animation(isShown ? .easeInOut(duration: 0.3) : nil, value: isShown)
    }
    
    /// WITLY SEAM (emoji check)
    private var witlyAskAgainParts: some View {
        VStack(spacing: 16) {
            Text(context.viewState.witlyAskAgainMessage)
                .font(.compound.bodyMD)
                .multilineTextAlignment(.center)
                .foregroundColor(.compound.textSecondary)
            
            WitlyQuietButton(title: UntranslatedL10n.screenWitlyEmojiCheckAskAgain) {
                accessibilityFocus = .title // The button goes.
                context.send(viewAction: .witlyAskAgain)
            }
        }
    }
    
    private var startVerificationButton: some View {
        Button {
            switch context.viewState.flow {
            case .deviceInitiator, .userInitiator:
                context.send(viewAction: .requestVerification)
            case .deviceResponder, .userResponder:
                context.send(viewAction: .acceptVerificationRequest)
            }
        } label: {
            Label {
                Text(L10n.actionStartVerification)
            } icon: {
                if context.viewState.isWaiting {
                    ProgressView()
                        .tint(.compound.iconOnSolidPrimary)
                }
            }
        }
        .buttonStyle(.compound(.primary))
        .disabled(context.viewState.isWaiting)
        .accessibilityIdentifier(startVerificationButtonAccessibilityIdentifier)
    }
    
    private var startVerificationButtonAccessibilityIdentifier: String {
        switch context.viewState.flow {
        case .deviceInitiator, .userInitiator:
            A11yIdentifiers.sessionVerificationScreen.requestVerification
        case .deviceResponder, .userResponder:
            A11yIdentifiers.sessionVerificationScreen.acceptVerificationRequest
        }
    }
    
    private var acceptChallengeButton: some View {
        WitlySteadyButton { // WITLY SEAM (slow scroll): it confirms at once.
            context.send(viewAction: .accept)
        } label: {
            Label {
                Text(context.viewState.isWaiting ? L10n.screenSessionVerificationPositiveButtonVerifyingOngoing : L10n.screenSessionVerificationTheyMatch)
            } icon: {
                if context.viewState.isWaiting {
                    ProgressView()
                        .tint(.compound.iconOnSolidPrimary)
                }
            }
        }
        .buttonStyle(.compound(.primary))
        .disabled(context.viewState.isWaiting)
        .accessibilityIdentifier(A11yIdentifiers.sessionVerificationScreen.acceptChallenge)
    }
    
    private var declineChallengeButton: some View {
        WitlySteadyButton(L10n.screenSessionVerificationTheyDontMatch) { // WITLY SEAM (slow scroll)
            context.send(viewAction: .decline)
        }
        .buttonStyle(.compound(.tertiary))
        .accessibilityIdentifier(A11yIdentifiers.sessionVerificationScreen.declineChallenge)
    }
    
    struct EmojiView: View {
        let emoji: SessionVerificationEmoji
        
        var body: some View {
            VStack(spacing: 16.0) {
                Text(emoji.symbol)
                    .font(.compound.headingXLBold)
                    .accessibilityHidden(true)
                Text(emoji.localizedDescription.capitalized)
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
            }
            .accessibilityElement(children: .combine)
            .padding(8.0)
        }
    }
}

struct SessionVerification_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        sessionVerificationScreen(state: .initial, flow: .deviceInitiator)
            .previewDisplayName("Initial - Device Initiator")
        
        sessionVerificationScreen(state: .initial, flow: .userInitiator(userID: "@bob:matrix.org"))
            .previewDisplayName("Initial - User Initiator")
        
        let details = SessionVerificationRequestDetails(senderProfile: UserProfile(userID: "@bob:matrix.org",
                                                                                   displayName: "Billy Bob",
                                                                                   avatarURL: .mockMXCUserAvatar),
                                                        flowID: "123",
                                                        deviceID: "CODEMISTAKE",
                                                        deviceDisplayName: "Bob's Element X iOS",
                                                        firstSeenDate: .init(timeIntervalSince1970: 0))
        
        sessionVerificationScreen(state: .initial,
                                  flow: .deviceResponder(requestDetails: details))
            .previewDisplayName("Initial - Device Responder")
        
        sessionVerificationScreen(state: .initial,
                                  flow: .userResponder(requestDetails: details))
            .previewDisplayName("Initial - User Responder")
        
        sessionVerificationScreen(state: .acceptingVerificationRequest,
                                  flow: .deviceResponder(requestDetails: details))
            .previewDisplayName("Accepting Verification Request - Device Responder")
        
        sessionVerificationScreen(state: .requestingVerification,
                                  flow: .deviceInitiator)
            .previewDisplayName("Requesting Verification - Device Initiator")
        
        sessionVerificationScreen(state: .verificationRequestAccepted,
                                  flow: .userInitiator(userID: "@bob:matrix.org"))
            .previewDisplayName("Request Accepted - User Initiator")
        
        sessionVerificationScreen(state: .startingSasVerification,
                                  flow: .userResponder(requestDetails: details))
            .previewDisplayName("Starting SAS Verification - User Responder")
        
        sessionVerificationScreen(state: .sasVerificationStarted,
                                  flow: .deviceResponder(requestDetails: details))
            .previewDisplayName("SAS Verification started - Device Responder")
        
        sessionVerificationScreen(state: .showingChallenge(emojis: SessionVerificationControllerProxyMock.emojis))
            .previewDisplayName("Showing Challenge")
        sessionVerificationScreen(state: .acceptingChallenge(emojis: SessionVerificationControllerProxyMock.emojis))
            .previewDisplayName("Accepting Challenge")
        sessionVerificationScreen(state: .decliningChallenge(emojis: SessionVerificationControllerProxyMock.emojis))
            .previewDisplayName("Declining Challenge")
        
        sessionVerificationScreen(state: .verified)
            .previewDisplayName("Verified")
        
        sessionVerificationScreen(state: .cancelling, flow: .deviceInitiator)
            .previewDisplayName("Cancelling - Device Initiator")
        
        sessionVerificationScreen(state: .cancelled)
            .previewDisplayName("Cancelled")
        
        // WITLY SEAM (emoji check)
        sessionVerificationScreen(state: .cancelled, witlyEmojisDiffer: true)
            .previewDisplayName("Cancelled - Emojis Don't Match")
        sessionVerificationScreen(state: .cancelled, flow: .deviceResponder(requestDetails: details))
            .previewDisplayName("Cancelled - Device Responder")
        sessionVerificationScreen(state: .cancelled, flow: .userInitiator(userID: "@bob:matrix.org"))
            .previewDisplayName("Cancelled - User Initiator")
    }
    
    static func sessionVerificationScreen(state: SessionVerificationScreenStateMachine.State,
                                          flow: SessionVerificationScreenFlow = .deviceInitiator,
                                          witlyEmojisDiffer: Bool = false) -> some View {
        let viewModel = SessionVerificationScreenViewModel(sessionVerificationControllerProxy: SessionVerificationControllerProxyMock.configureMock(),
                                                           flow: flow,
                                                           userSession: UserSessionMock(.init()),
                                                           verificationState: state)
        viewModel.state.witlyEmojisDiffer = witlyEmojisDiffer // WITLY SEAM (emoji check)
        
        return SessionVerificationScreen(context: viewModel.context)
    }
}
