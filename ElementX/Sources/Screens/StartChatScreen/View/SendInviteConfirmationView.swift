//
// Copyright 2025 Element Creations Ltd.
// Copyright 2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Compound
import SwiftUI

struct SendInviteConfirmationView: View {
    let userToInvite: UserToInvite
    let mediaProvider: MediaProviderProtocol?
    var witlyName: String? // WITLY SEAM (groups): a newer name than that of `userToInvite`.
    let onInvite: () -> Void
    
    @Environment(\.dismiss) private var dismiss
    
    @State private var sheetHeight: CGFloat = .zero
    private let topPadding: CGFloat = 24
    
    private var title: String {
        if userToInvite.isUnknown {
            L10n.screenBottomSheetCreateDmUnknownUserTitle
        } else {
            L10n.screenBottomSheetCreateDmTitle
        }
    }
    
    var subtitle: String {
        if userToInvite.isUnknown {
            L10n.screenBottomSheetCreateDmUnknownUserContent
        } else {
            L10n.screenBottomSheetCreateDmMessage(witlyPerson)
        }
    }
    
    /// WITLY SEAM (groups)
    var witlyPerson: String {
        UserProfile(userID: userToInvite.id, displayName: witlyName ?? userToInvite.displayName).witlyInvitedName
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 40) {
                header
                actions
            }
            .witlySteadyButtons() // WITLY SEAM (slow scroll): or a slow pull at the sheet presses a button.
            .readHeight($sheetHeight)
        }
        .witlyFadesWhereCut(height: 40) // WITLY SEAM (sheet height)
        .padding(.top, topPadding) // For the drag indicator
        .witlySheetHeight(sheetHeight + topPadding) // WITLY SEAM (sheet height)
        .presentationDragIndicator(.visible)
        .presentationBackground(.compound.bgCanvasDefault)
    }
    
    private var header: some View {
        VStack(spacing: 16) {
            LoadableAvatarImage(url: userToInvite.avatarURL,
                                name: userToInvite.displayName,
                                contentID: userToInvite.id,
                                avatarSize: .user(on: .sendInviteConfirmation),
                                mediaProvider: mediaProvider)
                .accessibilityHidden(true) // Decorative: the user's name and ID are read from the subtitle below.
            VStack(spacing: 8) {
                Text(title)
                    .multilineTextAlignment(.center)
                    .font(.compound.headingMDBold)
                    .foregroundStyle(.compound.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if userToInvite.isUnknown { // WITLY SEAM (groups): Element's words for a new contact don't say who it is.
                    Text(witlyPerson)
                        .multilineTextAlignment(.center)
                        .font(.compound.bodyMDSemibold)
                        .foregroundStyle(.compound.textPrimary)
                }
                Text(subtitle)
                    .multilineTextAlignment(.center)
                    .font(.compound.bodyMD)
                    .foregroundStyle(.compound.textSecondary)
            }
        }
        .padding(.horizontal, 24)
    }
    
    private var actions: some View {
        VStack(spacing: 16) {
            WitlySteadyButton { // WITLY SEAM (slow scroll)
                dismiss()
                onInvite()
            } label: {
                Label(L10n.screenBottomSheetCreateDmConfirmationButtonTitle,
                      icon: \.userAdd,
                      iconSize: .medium,
                      relativeTo: .compound.bodyLGSemibold)
            }
            .buttonStyle(.compound(.primary))
            
            WitlySteadyButton { // WITLY SEAM (slow scroll)
                dismiss()
            } label: {
                Text(L10n.actionCancel)
            }
            .buttonStyle(.compound(.tertiary))
        }
        .padding(.horizontal, 16)
    }
}

struct SendInviteConfirmationView_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        SendInviteConfirmationView(userToInvite: .mockKnownBob,
                                   mediaProvider: nil) { }
            .previewDisplayName("With Known Identity")
        
        SendInviteConfirmationView(userToInvite: .mockUnknownBob,
                                   mediaProvider: nil) { }
            .previewDisplayName("With Unknown Identity")
    }
}

private extension UserToInvite {
    static var mockKnownBob: Self {
        .init(user: .mockBob, isUnknown: false)
    }
    
    static var mockUnknownBob: Self {
        .init(user: .mockBob, isUnknown: true)
    }
}
