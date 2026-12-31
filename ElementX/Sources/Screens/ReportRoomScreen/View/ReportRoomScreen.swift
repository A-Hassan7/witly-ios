//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Compound
import SwiftUI

struct ReportRoomScreen: View {
    @Bindable var context: ReportRoomScreenViewModel.Context
    var witlyFoot = WitlyReportWords.foot(platform: .unknown) // WITLY SEAM (report words)
    var witlyLeaving = WitlyLeaving.leave // WITLY SEAM (report words)
    
    var body: some View {
        Form {
            reasonSection
            if witlyLeaving != .hidden { // WITLY SEAM (report words)
                leaveRoomSection
            }
        }
        .compoundList()
        .navigationTitle(UntranslatedL10n.screenWitlyChatReportTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .alert(item: $context.alert)
    }
    
    private var reasonSection: some View {
        Section {
            ListRow(label: .plain(title: L10n.screenReportRoomReasonPlaceholder),
                    kind: .textField(text: $context.reason, axis: .vertical))
                .lineLimit(4, reservesSpace: true)
        } footer: {
            Text(witlyFoot)
                .compoundListSectionFooter()
        }
    }
    
    private var leaveRoomSection: some View {
        Section {
            ListRow(label: .plain(title: WitlyReportWords.leave(isRemoval: witlyLeaving.removal != nil)), // WITLY SEAM (report words)
                    kind: .toggle($context.shouldLeaveRoom))
        } footer: {
            // WITLY SEAM (report words)
            if witlyLeaving.removal != nil {
                Text(UntranslatedL10n.screenWitlyChatReportRemoveNote)
                    .compoundListSectionFooter()
            }
        }
    }
    
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(L10n.actionCancel) {
                context.send(viewAction: .dismiss)
            }
        }
        
        ToolbarItem(placement: .confirmationAction) {
            Button(UntranslatedL10n.screenWitlyChatReportSend) {
                context.send(viewAction: .report)
            }
            .disabled(!context.viewState.canReport)
        }
    }
}

// MARK: - Previews

struct ReportRoomScreen_Previews: PreviewProvider, TestablePreview {
    static let viewModel = ReportRoomScreenViewModel(roomProxy: JoinedRoomProxyMock(.init()),
                                                     userIndicatorController: UserIndicatorControllerMock())
    static var previews: some View {
        ElementNavigationStack {
            ReportRoomScreen(context: viewModel.context)
        }
    }
}
