//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// One page per chat: Witly on or off, its switches, and why it suggests what it does.
struct WitlyInChatScreen: View {
    let model: WitlyInChatModel
    @ObservedObject var styleControls: WitlyStyleControlsStore
    /// Nil while an idea has nowhere to go in the chat, such as while a message is edited.
    let onShowIdeas: (() -> Void)?
    let onAsk: () -> Void
    let onOpenKnows: () -> Void
    let onOpenWhy: () -> Void
    
    private static let cornerRadius: CGFloat = 16
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    init(model: WitlyInChatModel, onShowIdeas: (() -> Void)? = { }, onAsk: @escaping () -> Void = { },
         onOpenKnows: @escaping () -> Void = { }, onOpenWhy: @escaping () -> Void = { }) {
        self.model = model
        styleControls = model.styleControls
        self.onShowIdeas = onShowIdeas
        self.onAsk = onAsk
        self.onOpenKnows = onOpenKnows
        self.onOpenWhy = onOpenWhy
    }
    
    private var chatSwitch: WitlyChatSwitch {
        model.chatSwitch
    }
    
    var body: some View {
        WitlyInChatPage(title: model.chatName.isEmpty ? L10n.commonNoRoomName : model.chatName, hasLine: true) {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                header
                knowsGroup
                if chatSwitch.isOn {
                    ideasGroup
                    WitlyRowGroup(cornerRadius: Self.cornerRadius) {
                        WitlyRow(icon: CompoundIcon(\.block), title: UntranslatedL10n.screenWitlyOffRow, leads: true) { chatSwitch.set(false) }
                            .accessibilityIdentifier(WitlyInChatA11yIdentifiers.turnOff)
                    }
                    WitlyBoardFoot(text: UntranslatedL10n.screenWitlyChatPageCredits)
                        .padding(.top, 8)
                } else {
                    WitlyMainButton(title: UntranslatedL10n.screenWitlyOffTurnOn, isBusy: chatSwitch.isTurningOn) { chatSwitch.set(true) }
                        .disabled(chatSwitch.isTurningOn)
                        .accessibilityIdentifier(WitlyInChatA11yIdentifiers.turnOn)
                }
            }
            .environment(\.witlyRowHeight, 58)
            // The page can be in a sheet, such as the settings.
            .witlySteadyButtons()
        }
        .task { await model.load() }
        .witlyChatSwitch(chatSwitch)
        // The check looks like this page, also while What Witly knows still has its old look.
        .environment(\.witlyShowsNewKnows, true)
        .alert(L10n.errorUnknown, isPresented: .init { model.saveFailed } set: { model.saveFailed = $0 }) {
            Button(L10n.actionOk) { }
        }
    }
    
    private var header: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 11))
            : AnyLayout(HStackLayout(spacing: 11))
        return layout {
            WitlyMascotView(chatSwitch.isOn ? .rest : .doze, size: 49, isAnimated: true)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(UntranslatedL10n.screenWitlyOffSwitchTitle)
                    .font(WitlyTokens.Fonts.dialogTitle)
                    .foregroundStyle(WitlyTokens.ink)
                Text(chatSwitch.isOn ? UntranslatedL10n.screenWitlyOffSwitchOn : UntranslatedL10n.screenWitlyOffSwitchOff)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, 22)
        .padding(.bottom, 24 - WitlyTokens.Space.betweenGroups)
        .accessibilityElement(children: .combine)
    }
    
    /// Both open behind the lock. While Witly is off there are no replies to explain, but the user's own words are still there.
    private var knowsGroup: some View {
        WitlyRowGroup(cornerRadius: Self.cornerRadius) {
            WitlyRow(icon: CompoundIcon(\.lock), title: UntranslatedL10n.screenWitlyKnowsTitle, spokenValue: UntranslatedL10n.screenWitlyChatPageLocked,
                     isNew: model.showsNews, leads: true, action: onOpenKnows)
                .accessibilityIdentifier(WitlyInChatA11yIdentifiers.knows)
            if chatSwitch.isOn {
                WitlyRow(icon: CompoundIcon(\.info), title: UntranslatedL10n.screenWitlyKnowsWhyTheseReplies, leads: true, action: onOpenWhy)
                    .accessibilityIdentifier(WitlyInChatA11yIdentifiers.why)
            }
        }
    }
    
    /// Without a switch, as when the server lists none or can't be reached, or while Flirting is hidden, nothing is said about new ideas.
    private var ideasGroup: some View {
        WitlyRowGroup(footer: styleControls.switches.isEmpty ? nil : UntranslatedL10n.screenWitlyChatPageNewIdeas, cornerRadius: Self.cornerRadius) {
            if model.hasField {
                WitlyRow(icon: CompoundIcon(\.chat), title: UntranslatedL10n.screenWitlyChatPageIdeas, leads: true, action: onShowIdeas ?? { })
                    .disabled(onShowIdeas == nil)
                    .accessibilityIdentifier(WitlyInChatA11yIdentifiers.ideas)
            }
            WitlyRow(icon: CompoundIcon(\.search), title: UntranslatedL10n.screenWitlyChatAskAbout, leads: true, action: onAsk)
                .accessibilityIdentifier(WitlyInChatA11yIdentifiers.ask)
            ForEach(styleControls.switches) { control in
                WitlyToggleRow(icon: .asset(Asset.witlyTune), title: control.name, note: control.description,
                               isOn: .init { styleControls.isOn(control, inRoom: model.roomID) } set: { isOn in
                                   Task { await model.set(control, isOn: isOn) }
                               })
                               .accessibilityLabel(control.name)
                               .accessibilityHint(control.description)
                               .accessibilityIdentifier(WitlyInChatA11yIdentifiers.control(control.id))
            }
        }
    }
}

/// Keep them stable, QA uses them.
enum WitlyInChatA11yIdentifiers {
    static let menu = "witly-chat-menu"
    /// What it opens.
    static let menuCard = "witly-chat-menu-card"
    static let ideas = "witly-in_chat-ideas"
    static let ask = "witly-in_chat-ask"
    static let knows = "witly-in_chat-knows"
    static let why = "witly-in_chat-why"
    static let turnOn = "witly-in_chat-turn_on"
    static let turnOff = "witly-in_chat-turn_off"
    /// On "Flirting", without an app or with one that stopped.
    static let connectApp = "witly-flirting-connect_app"
    /// In Developer options.
    static let flirtingOption = "witly-developer-flirting"
    
    static func control(_ id: String) -> String {
        "witly-in_chat-control-\(id)"
    }
}
