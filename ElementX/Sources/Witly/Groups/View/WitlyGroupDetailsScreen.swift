//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Group details": the picture, the name and the topic, each only where the user may change it and the app has one.
struct WitlyGroupDetailsScreen: View {
    @ObservedObject var context: RoomDetailsEditScreenViewModel.Context
    let platform: WitlyPlatformIdentity
    
    private var state: RoomDetailsEditScreenViewState {
        context.viewState
    }
    
    var body: some View {
        WitlyInChatPage(title: UntranslatedL10n.screenWitlyChatInfoGroupDetails, isForm: true) {
            picture
            if state.canEditName {
                field(L10n.commonName, hint: L10n.commonName, text: $context.name)
            }
            if state.canEditTopic, platform.witlyHasTopics {
                field(platform.witlyTopicTitle, hint: platform.witlyTopicHint, text: $context.topic, isMultiline: true)
            }
            if let app = platform.displayName {
                WitlyChatPageFoot(text: UntranslatedL10n.screenWitlyDetailsFoot(app))
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(L10n.actionCancel) { context.send(viewAction: .cancel) }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(L10n.actionSave) { context.send(viewAction: .save) }
                    .disabled(!state.canSave)
            }
        }
        .alert(item: $context.alertInfo)
        .track(screen: .RoomSettings)
    }
    
    private var picture: some View {
        VStack(spacing: 2) {
            OverridableAvatarImage(overrideURL: state.localMedia?.thumbnailURL, url: state.avatarURL, name: state.initialName, contentID: state.roomID,
                                   shape: .circle, avatarSize: .custom(88), mediaProvider: context.mediaProvider)
                .accessibilityHidden(true)
            if state.canEditAvatar, platform.witlyHasGroupPictures {
                WitlyTextButton(title: UntranslatedL10n.screenWitlyDetailsChangePicture) { context.send(viewAction: .presentMediaSource) }
                    .confirmationDialog("", isPresented: $context.showMediaSheet) { sources }
            }
            if !state.canEditName {
                Text(state.initialName)
                    .font(WitlyTokens.Fonts.message)
                    .foregroundStyle(WitlyTokens.ink)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.top, 10)
        .frame(maxWidth: .infinity)
        .witlySteadyButtons()
    }
    
    /// As in `RoomDetailsEditScreen`.
    @ViewBuilder
    private var sources: some View {
        Button(L10n.actionTakePhoto) { context.send(viewAction: .displayCameraPicker) }
        Button(L10n.actionChoosePhoto) { context.send(viewAction: .displayMediaPicker) }
        Button(L10n.actionChooseFile) { context.send(viewAction: .displayFilePicker) }
        if state.showDeleteImageAction {
            Button(L10n.actionRemove, role: .destructive) { context.send(viewAction: .removeImage) }
        }
    }
    
    private func field(_ title: String, hint: String, text: Binding<String>, isMultiline: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            WitlyBoardHeading(title: title)
                // The field has the same name.
                .accessibilityHidden(true)
            WitlyPageField(hint: hint, name: title, text: text, minHeight: isMultiline ? 90 : 50, isMultiline: isMultiline, wrapsLargeText: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension WitlyPlatformIdentity {
    /// Slack's channels have no picture.
    var witlyHasGroupPictures: Bool {
        self != .slack
    }
    
    /// Instagram's groups have none.
    var witlyHasTopics: Bool {
        self != .instagram
    }
    
    /// What the app calls the topic of a group.
    var witlyTopicTitle: String {
        hasDescriptions ? L10n.commonDescription : L10n.commonTopic
    }
    
    var witlyTopicHint: String {
        hasDescriptions ? UntranslatedL10n.screenWitlyDetailsAddDescription : UntranslatedL10n.screenWitlyDetailsAddTopic
    }
    
    private var hasDescriptions: Bool {
        self == .whatsapp || self == .instagram
    }
}
