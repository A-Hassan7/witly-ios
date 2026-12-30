//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

extension View {
    /// The bar and the paper of chat info, of its pages and of "Witly in this chat".
    func witlyChatPage(title: String) -> some View {
        modifier(WitlyChatPageModifier(title: title))
    }
    
    /// "Muted in Witly" with "Undo", for a screen on which a chat can be muted.
    /// - Parameter hasProblem: whether the screen says that something went wrong.
    func witlyMutedNotice(_ alerts: WitlyChatAlerts, hasProblem: Bool) -> some View {
        modifier(WitlyMutedNoticeModifier(alerts: alerts, hasProblem: hasProblem))
    }
}

private struct WitlyChatPageModifier: ViewModifier {
    @Environment(\.witlyAccent) private var accent
    
    let title: String
    
    func body(content: Content) -> some View {
        content
            .background(WitlyTokens.paper, ignoresSafeAreaEdges: .all)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(WitlyTokens.Fonts.barTitle)
                        .foregroundStyle(WitlyTokens.ink)
                        // The bar doesn't grow with the text.
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            .toolbar(.visible, for: .navigationBar)
            .tint(accent.text)
    }
}

private struct WitlyMutedNoticeModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    @Bindable var alerts: WitlyChatAlerts
    let hasProblem: Bool
    
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if alerts.showsMuted {
                    notice
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: alerts.showsMuted)
            .onChange(of: alerts.showsMuted, initial: true) { _, isShown in
                guard isShown else { return }
                AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlyChatAlertsMutedNotice).post()
            }
            .onChange(of: hasProblem) { _, hasProblem in
                if hasProblem { alerts.muteMayHaveFailed() }
            }
            .alert(L10n.commonError, isPresented: $alerts.isUndoFailed) {
                Button(L10n.actionCancel, role: .cancel) { alerts.dismissNotice() }
                Button(L10n.actionTryAgain) { Task { await alerts.undo() } }
            } message: {
                Text(UntranslatedL10n.screenWitlyChatInfoUnmuteError)
            }
    }
    
    private var notice: some View {
        HStack(spacing: 12) {
            Text(UntranslatedL10n.screenWitlyChatAlertsMutedNotice)
                .font(WitlyTokens.Fonts.preview)
            Button {
                Task { await alerts.undo() }
            } label: {
                Text(L10n.actionUndo)
                    .font(WitlyTokens.Fonts.mood)
                    .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
                    .contentShape(.rect)
            }
            .buttonStyle(WitlyBoardPressedStyle())
            .accessibilityIdentifier(WitlyChatInfoA11yIdentifiers.undo)
        }
        .foregroundStyle(WitlyTokens.paper)
        .padding(.horizontal, 18)
        .padding(.vertical, 4)
        .background(WitlyTokens.ink, in: .rect(cornerRadius: WitlyTokens.Radius.notice))
        .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
        .padding(.horizontal, WitlyTokens.Space.screenEdge)
        .padding(.bottom, 24)
    }
}

/// A picture, a title and what there is to say about it, in the middle at the top of one of chat info's pages.
struct WitlyChatPageHero<Art: View>: View {
    let title: String
    /// Each is a paragraph.
    let messages: [String]
    @ViewBuilder let art: Art
    
    var body: some View {
        VStack(spacing: 10) {
            art
                .accessibilityHidden(true)
            Text(title)
                .font(WitlyTokens.Fonts.message)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
            ForEach(messages, id: \.self) { message in
                Text(message)
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.muted)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
        .frame(maxWidth: .infinity)
    }
}

/// A quiet line under a group.
struct WitlyChatPageFoot: View {
    let text: String
    
    var body: some View {
        Text(text)
            .font(WitlyTokens.Fonts.note)
            .foregroundStyle(WitlyTokens.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
    }
}
