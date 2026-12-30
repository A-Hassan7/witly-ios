//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

enum WitlyStatus {
    static let presets: [UserStatus.Raw] = [
        .init(text: L10n.screenSettingsUserStatusInAMeeting, emoji: "💬"),
        .init(text: L10n.screenSettingsUserStatusFocusTime, emoji: "💡"),
        .init(text: L10n.screenSettingsUserStatusOnTheRoad, emoji: "🚙"),
        .init(text: L10n.screenSettingsUserStatusBeRightBack, emoji: "☕️"),
        .init(text: L10n.screenSettingsUserStatusAway, emoji: "🌴")
    ]
    
    static let maximumLength = 30
    
    /// What the user wrote: an emoji and words, or only words. Nil without any words, as with today's field.
    static func written(_ text: String) -> UserStatus.Raw? {
        let text = text.prefix(maximumLength).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = text.first else { return nil }
        guard isEmoji(first) else { return .init(text: text, emoji: "😄") }
        let words = text.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
        return words.isEmpty ? nil : .init(text: words, emoji: first)
    }
    
    private static func isEmoji(_ character: Character) -> Bool {
        guard let first = character.unicodeScalars.first else { return false }
        // Digits count as emoji too, unless they are alone.
        return first.properties.isEmojiPresentation || (first.properties.isEmoji && character.unicodeScalars.count > 1)
    }
}

extension UserStatus.Raw {
    var witlyText: String {
        "\(emoji) \(text)"
    }
}

/// The user's status, one of five or their own words. Saved and cleared by the view model of Element's settings list, which
/// also says when that fails.
struct WitlyStatusScreen: View {
    @Environment(\.dismiss) private var dismiss
    let context: SettingsScreenViewModel.Context
    
    /// Nil until the user chooses another.
    @State private var newStatus: UserStatus.Raw?
    @State private var isWriting = false
    @State private var written = ""
    
    private var savedStatus: UserStatus.Raw? {
        context.viewState.userProfile.status.raw
    }
    
    private var status: UserStatus.Raw? {
        newStatus ?? savedStatus
    }
    
    var body: some View {
        WitlyPage(title: WitlySetting.status.title) {
            WitlyBoardFoot(text: UntranslatedL10n.screenWitlySettingsStatusFoot)
            WitlyBoardGroup(hasIcons: false) {
                ForEach(WitlyStatus.presets, id: \.self) { preset in
                    WitlyChoiceRow(title: preset.witlyText, isSelected: status == preset) { newStatus = preset }
                }
                WitlyBoardRow(icon: .compound(\.edit), title: UntranslatedL10n.screenWitlySettingsStatusWrite,
                              value: status.flatMap { WitlyStatus.presets.contains($0) ? nil : $0.witlyText }, leads: false) {
                    written = status.flatMap { WitlyStatus.presets.contains($0) ? nil : $0.witlyText } ?? ""
                    isWriting = true
                }
            }
            VStack(spacing: 4) {
                WitlyMainButton(title: L10n.actionSave) {
                    guard let newStatus else { return }
                    context.send(viewAction: .userStatus(.set(newStatus)))
                    dismiss()
                }
                .disabled(newStatus == nil || newStatus == savedStatus)
                WitlyBoardButton(title: L10n.actionCancel, isQuiet: true) { dismiss() }
                if savedStatus != nil {
                    WitlyBoardButton(title: UntranslatedL10n.screenWitlySettingsStatusClear, isQuiet: true) {
                        context.send(viewAction: .userStatus(.clear))
                        dismiss()
                    }
                }
            }
        }
        .alert(UntranslatedL10n.screenWitlySettingsStatusOwnTitle, isPresented: $isWriting) {
            TextField(UntranslatedL10n.screenWitlySettingsStatusOwnHint, text: Binding { written } set: { written = String($0.prefix(WitlyStatus.maximumLength)) })
            Button(UntranslatedL10n.screenWitlySettingsStatusOwnUse) {
                if let status = WitlyStatus.written(written) {
                    newStatus = status
                }
            }
            Button(L10n.actionCancel, role: .cancel) { }
        } message: {
            Text(UntranslatedL10n.screenWitlySettingsStatusOwnMessage)
        }
    }
}
