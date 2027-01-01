//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Reports an invitation to the user's own server and declines it, and blocks the person if asked to.
struct WitlyReportInvitationPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    @State var answer: WitlyInvitationAnswer
    
    var body: some View {
        ElementNavigationStack {
            Form {
                reasonSection
                if answer.canBlock {
                    blockSection
                }
                if dynamicTypeSize.isAccessibilitySize {
                    Section {
                        button
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    }
                }
            }
            .compoundList()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                // Words that large need the room above the keyboard for themselves.
                if !dynamicTypeSize.isAccessibilitySize {
                    button
                        .padding(.horizontal, WitlyTokens.Space.screenEdge)
                        .padding(.vertical, 12)
                        .witlySteadyButtons()
                        .witlyTakesPulls()
                        .background(Color.compound.bgSubtleSecondaryLevel0, ignoresSafeAreaEdges: .bottom)
                }
            }
            .navigationTitle(UntranslatedL10n.screenWitlyRequestsReport)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.actionCancel) { dismiss() }
                        .disabled(answer.isWorking)
                }
            }
        }
        .alert(item: $answer.alert)
        .modifier(WitlyInvitationAnswerPage(answer: answer))
    }
    
    private var reasonSection: some View {
        Section {
            ListRow(label: .plain(title: L10n.screenDeclineAndBlockReportUserReasonPlaceholder),
                    kind: .textField(text: $answer.reason, axis: .vertical))
                .lineLimit(4, reservesSpace: true)
                .accessibilityIdentifier(WitlyRequestsA11yIdentifiers.reason)
        } footer: {
            Text(UntranslatedL10n.screenWitlyChatReportFootNoApp)
                .compoundListSectionFooter()
        }
    }
    
    private var blockSection: some View {
        Section {
            ListRow(label: .plain(title: L10n.screenDeclineAndBlockBlockUserOptionTitle),
                    kind: .toggle($answer.blocks))
                .accessibilityIdentifier(WitlyRequestsA11yIdentifiers.blockPerson)
        } footer: {
            Text(L10n.screenDeclineAndBlockBlockUserOptionDescription)
                .compoundListSectionFooter()
        }
    }
    
    private var button: some View {
        VStack(spacing: 0) {
            if answer.hasFailed {
                WitlyInvitationFailure()
            }
            WitlyMainButton(title: UntranslatedL10n.screenWitlyRequestsReportAndDecline) {
                Task { await answer.reportAndDecline() }
            }
            .disabled(answer.reason.isEmpty)
            .accessibilityIdentifier(WitlyRequestsA11yIdentifiers.reportAndDecline)
        }
    }
}

/// Declines and blocks without another question, and stays with its sheet if that fails.
struct WitlyDeclineAndBlockButton: View {
    let answer: WitlyInvitationAnswer
    
    var body: some View {
        VStack(spacing: 0) {
            WitlyTextButton(title: UntranslatedL10n.screenWitlyRequestsDeclineAndBlock) {
                Task { await answer.declineAndBlock() }
            }
            .accessibilityIdentifier(WitlyRequestsA11yIdentifiers.declineAndBlock)
            if answer.hasFailed {
                WitlyInvitationFailure()
            }
        }
        .modifier(WitlyInvitationAnswerPage(answer: answer))
    }
}

/// Closes the page or the sheet once the answer is given and not before, and tells the answer when it is gone.
private struct WitlyInvitationAnswerPage: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    
    let answer: WitlyInvitationAnswer
    
    func body(content: Content) -> some View {
        content
            .interactiveDismissDisabled(answer.isWorking)
            .onChange(of: answer.isDone) { dismiss() }
            .onAppear(perform: answer.pageOpened)
            .onDisappear(perform: answer.pageClosed)
    }
}

/// Says beside a button that it didn't work.
private struct WitlyInvitationFailure: View {
    var body: some View {
        Text(UntranslatedL10n.screenWitlyInboxActionFailed)
            .font(WitlyTokens.Fonts.note)
            .foregroundStyle(WitlyTokens.danger)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 8)
            .accessibilityIdentifier(WitlyRequestsA11yIdentifiers.failure)
            .onAppear {
                var announcement = AttributedString(UntranslatedL10n.screenWitlyInboxActionFailed)
                announcement.accessibilitySpeechAnnouncementPriority = .high
                AccessibilityNotification.Announcement(announcement).post()
            }
    }
}
