//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import PhotosUI
import SwiftUI

/// Report a problem. What is sent, and how, is up to the view model of `BugReportScreen`.
struct WitlyReportScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var context: BugReportScreenViewModel.Context
    
    @State private var chosenScreenshot: PhotosPickerItem?
    @State private var isLeaving = false
    
    private var hasDraft: Bool {
        !context.reportText.isEmpty || context.viewState.screenshot != nil
    }
    
    var body: some View {
        WitlyPage(title: WitlySetting.report.title) {
            VStack(alignment: .leading, spacing: 8) {
                WitlyPageField(hint: UntranslatedL10n.screenWitlySettingsReportHint, text: $context.reportText, minHeight: 156, isMultiline: true)
                    .accessibilityIdentifier(A11yIdentifiers.bugReportScreen.report)
                WitlyBoardFoot(text: UntranslatedL10n.screenWitlySettingsReportFoot)
            }
            WitlyBoardGroup(foot: context.viewState.canSendLogFiles ? UntranslatedL10n.screenWitlySettingsReportLogsFoot : L10n.screenBugReportIncludeLogsError) {
                screenshotRow
                if context.viewState.screenshot != nil {
                    WitlyBoardRow(icon: .compound(\.close), title: UntranslatedL10n.screenWitlySettingsReportRemoveScreenshot, leads: false) {
                        chosenScreenshot = nil
                        context.send(viewAction: .removeScreenshot)
                    }
                    .accessibilityIdentifier(A11yIdentifiers.bugReportScreen.removeScreenshot)
                }
                if context.viewState.canSendLogFiles {
                    WitlyToggleRow(icon: .compound(\.document), title: UntranslatedL10n.screenWitlySettingsReportLogs, isOn: $context.includeLogs)
                        .disabled(!context.viewState.canChangeIncludeLogs)
                        .accessibilityIdentifier(A11yIdentifiers.bugReportScreen.sendLogs)
                }
                WitlyBoardRow(icon: .compound(\.search), title: L10n.screenBugReportViewLogs) { context.send(viewAction: .viewLogs) }
            }
            WitlyBoardGroup {
                WitlyToggleRow(icon: .compound(\.chat), title: UntranslatedL10n.screenWitlySettingsReportContact,
                               note: UntranslatedL10n.screenWitlySettingsReportContactNote, isOn: $context.canContact)
                    .accessibilityIdentifier(A11yIdentifiers.bugReportScreen.canContact)
            }
            WitlyMainButton(title: L10n.actionSend) { context.send(viewAction: .submit) }
                .disabled(context.reportText.count < 5)
        }
        .disabled(context.viewState.shouldDisableInteraction)
        // Also stops the swipe, which would lose the report.
        .navigationBarBackButtonHidden(hasDraft)
        .toolbar {
            if hasDraft {
                ToolbarItem(placement: .navigation) {
                    Button { isLeaving = true } label: { WitlyPageBackIcon() }
                        .accessibilityLabel(L10n.actionBack)
                }
            }
        }
        .alert(UntranslatedL10n.screenWitlySettingsReportDiscardTitle, isPresented: $isLeaving) {
            Button(L10n.actionDiscard, role: .destructive) { dismiss() }
            Button(L10n.actionCancel, role: .cancel) { }
                .keyboardShortcut(.defaultAction)
        } message: {
            Text(UntranslatedL10n.screenWitlySettingsReportDiscardMessage)
        }
        .task(id: chosenScreenshot) {
            guard let data = try? await chosenScreenshot?.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
            context.send(viewAction: .attachScreenshot(image))
        }
    }
    
    private var screenshotRow: some View {
        PhotosPicker(selection: $chosenScreenshot, matching: .screenshots, photoLibrary: .shared()) {
            // The label builder isn't isolated in SwiftUI's signature but is only ever called on the main actor.
            MainActor.assumeIsolated {
                WitlyBoardRow(icon: .compound(\.image),
                              title: context.viewState.screenshot == nil ? L10n.screenBugReportAttachScreenshot : L10n.screenBugReportEditScreenshot)
            }
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityIdentifier(A11yIdentifiers.bugReportScreen.attachScreenshot)
    }
}
