//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Witly in this chat", in the chat's Witly panel and in chat info.
struct WitlyChatSwitchRow: View {
    let chatSwitch: WitlyChatSwitch
    let identifier: String
    /// In chat info it is a row of the list.
    var isListRow = false
    /// The check closed, whether or not it switched Witly off.
    var onCheckDismissed: () -> Void = { }
    
    private var isOn: Binding<Bool> {
        .init { chatSwitch.isOn } set: { chatSwitch.set($0) }
    }
    
    private var description: String {
        chatSwitch.isOn ? UntranslatedL10n.screenWitlyOffSwitchOn : UntranslatedL10n.screenWitlyOffSwitchOff
    }
    
    var body: some View {
        row
            .disabled(chatSwitch.isTurningOn)
            .accessibilityIdentifier(identifier)
            .witlyChatSwitch(chatSwitch, onCheckDismissed: onCheckDismissed)
    }
    
    @ViewBuilder
    private var row: some View {
        if isListRow {
            ListRow(label: .default(title: UntranslatedL10n.screenWitlyOffSwitchTitle, description: description, systemIcon: .sparkles),
                    kind: .toggle(isOn))
        } else {
            Toggle(isOn: isOn) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(UntranslatedL10n.screenWitlyOffSwitchTitle)
                        .font(.compound.bodyMDSemibold)
                        .foregroundStyle(.compound.textPrimary)
                    Text(description)
                        .font(.compound.bodyXS)
                        .foregroundStyle(.compound.textSecondary)
                }
            }
            .tint(WitlyBrand.colorScheme.accent)
        }
    }
}

extension View {
    /// What a `WitlyChatSwitch` shows over the screen: the check, and why switching on didn't work. On a page of What
    /// Witly knows the check is behind its lock.
    ///
    /// The one way to turn Witly off, for every screen that offers it. The check follows `witlyShowsNewKnows`: a new screen
    /// with a switch of its own sets that to true outside this modifier.
    func witlyChatSwitch(_ chatSwitch: WitlyChatSwitch?, lock: WitlyKnowsLock? = nil, onCheckDismissed: @escaping () -> Void = { }) -> some View {
        modifier(WitlyChatSwitchModifier(chatSwitch: chatSwitch, lock: lock, onCheckDismissed: onCheckDismissed))
    }
}

private struct WitlyChatSwitchModifier: ViewModifier {
    let chatSwitch: WitlyChatSwitch?
    let lock: WitlyKnowsLock?
    let onCheckDismissed: () -> Void
    
    @Environment(\.witlyShowsNewKnows) private var isNewLook
    
    private var title: String {
        switch chatSwitch?.problem {
        case .offline: UntranslatedL10n.screenWitlyKnowsForgetOffline
        case .unconfirmed: UntranslatedL10n.screenWitlyKnowsForgetUnconfirmed
        case .nothingDone, nil: UntranslatedL10n.screenWitlyOffTurnOnFailed
        }
    }
    
    private var message: String {
        switch chatSwitch?.problem {
        case .offline: UntranslatedL10n.screenWitlyKnowsOfflineMessage
        case .unconfirmed: UntranslatedL10n.screenWitlyOffMaybeOn
        case .nothingDone, nil: UntranslatedL10n.screenWitlyOffStillOff
        }
    }
    
    func body(content: Content) -> some View {
        content
            .sheet(item: .init { chatSwitch?.check } set: { chatSwitch?.check = $0 }, onDismiss: onCheckDismissed) { check in
                if isNewLook {
                    WitlyTurnOffSheet(model: check, lock: lock)
                } else {
                    WitlyKnowsForgetScreen(model: check, lock: lock)
                }
            }
            // It waits while the lock is closed, as it would be over the cover and could switch Witly on from there.
            .alert(title, isPresented: .init { chatSwitch?.problem != nil && lock?.isCovered != true } set: { isShown in
                if !isShown, lock?.isCovered != true {
                    chatSwitch?.problem = nil
                }
            }) {
                Button(L10n.actionTryAgain) {
                    Task { await chatSwitch?.turnOn() }
                }
                .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.turnOnTryAgain)
                Button(L10n.actionClose, role: .cancel) { }
                    .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.turnOnClose)
            } message: {
                Text(message)
            }
    }
}

/// In the chat, in place of the suggestion bar.
struct WitlyOffNote: View {
    var body: some View {
        Text(UntranslatedL10n.screenWitlyOffNote)
            .font(.compound.bodySM)
            .foregroundStyle(.compound.textSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.compound.bgCanvasDefault)
            .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.offNote)
    }
}

// MARK: - Previews

struct WitlyChatSwitch_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        WitlyOffNote().previewDisplayName("Note in the chat")
        chatInfo(isOff: false).previewDisplayName("Chat info, on")
        chatInfo(isOff: true).previewDisplayName("Chat info, off")
    }
    
    static func chatInfo(isOff: Bool) -> some View {
        let knows = WitlyKnows.preview()
        knows.loader.chatsOff.changed("!sam:example.com", isOff: isOff)
        return Form {
            Section {
                WitlyChatSwitchRow(chatSwitch: .init(roomID: "!sam:example.com", loader: knows.loader),
                                   identifier: WitlyKnowsA11yIdentifiers.chatInfoSwitch, isListRow: true)
                WitlyKnowsRow { }
            }
        }
        .compoundList()
    }
}
