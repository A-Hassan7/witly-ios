//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The user's photo, name and status. The photo and the name are those of `UserDetailsEditScreen`, through the same view model.
struct WitlyProfileScreen: View {
    @Bindable var context: UserDetailsEditScreenViewModel.Context
    let statusContext: SettingsScreenViewModel.Context
    let onOpenStatus: () -> Void
    
    /// What the user changed here. The view model forgets it when the profile changes on the server, as it does when they
    /// save a status meanwhile.
    @State private var typedName: String?
    @State private var removesPhoto = false
    
    var body: some View {
        WitlyPage(title: WitlySetting.profile.title) {
            photo
            VStack(alignment: .leading, spacing: 8) {
                WitlyBoardHeading(title: L10n.screenEditProfileDisplayName)
                    // The field has the same name.
                    .accessibilityHidden(true)
                WitlyPageField(hint: L10n.screenEditProfileDisplayNamePlaceholder, name: L10n.screenEditProfileDisplayName,
                               text: Binding { context.name } set: {
                                   context.name = $0
                                   typedName = $0
                               })
                               .disabled(!context.viewState.canEditDisplayName)
                WitlyBoardFoot(text: UntranslatedL10n.screenWitlyProfileFoot)
            }
            if statusContext.viewState.showUserStatusInput {
                WitlyBoardGroup {
                    WitlyBoardRow(icon: WitlySetting.status.icon, title: WitlySetting.status.title,
                                  value: statusContext.viewState.userProfile.status.raw?.witlyText ?? UntranslatedL10n.screenWitlySettingsNone,
                                  action: onOpenStatus)
                        .accessibilityIdentifier(WitlyBoardA11yIdentifiers.setting(.status))
                }
            }
            WitlyMainButton(title: L10n.actionSave) { context.send(viewAction: .save) }
                .disabled(!context.viewState.canSave)
        }
        // Also stops the swipe, which would lose the changes.
        .navigationBarBackButtonHidden(context.viewState.canSave)
        .toolbar {
            if context.viewState.canSave {
                ToolbarItem(placement: .navigation) {
                    Button { context.send(viewAction: .cancel) } label: { WitlyPageBackIcon() }
                        .accessibilityLabel(L10n.actionBack)
                }
            }
        }
        .onChange(of: context.viewState.currentUserProfile) {
            if let typedName, typedName != context.name {
                context.name = typedName
            }
            if removesPhoto {
                context.send(viewAction: .removeImage)
            }
        }
        .alert(item: $context.alertInfo)
    }
    
    private var photo: some View {
        Button { context.send(viewAction: .presentMediaSource) } label: {
            VStack(spacing: 10) {
                OverridableAvatarImage(overrideURL: context.viewState.localMedia?.thumbnailURL,
                                       url: context.viewState.selectedAvatarURL,
                                       name: context.viewState.currentUserProfile.displayName,
                                       contentID: context.viewState.currentUserProfile.id,
                                       shape: .circle,
                                       avatarSize: .custom(100),
                                       mediaProvider: context.mediaProvider)
                    .accessibilityHidden(true)
                WitlyPhotoButtonLabel()
            }
            .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .disabled(!context.viewState.canEditAvatar)
        .padding(.top, 14)
        .confirmationDialog("", isPresented: $context.showMediaSheet) {
            Button(L10n.actionTakePhoto) { choosePhoto(.displayCameraPicker) }
            Button(L10n.actionChoosePhoto) { choosePhoto(.displayMediaPicker) }
            Button(L10n.actionChooseFile) { choosePhoto(.displayFilePicker) }
            if context.viewState.showDeleteImageAction {
                Button(L10n.actionRemove, role: .destructive) {
                    removesPhoto = true
                    context.send(viewAction: .removeImage)
                }
            }
        }
    }
    
    private func choosePhoto(_ action: UserDetailsEditScreenViewAction) {
        removesPhoto = false
        context.send(viewAction: action)
    }
}

private struct WitlyPhotoButtonLabel: View {
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        Text(UntranslatedL10n.screenWitlyProfileChangePhoto)
            .font(WitlyTokens.Fonts.bodyStrong)
            .foregroundStyle(accent.text)
            .frame(minHeight: WitlyTokens.tapSize)
    }
}
