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
        WitlyInChatPage(title: UntranslatedL10n.screenWitlyOffSwitchTitle) {
            header
            if chatSwitch.isOn {
                switches
                WitlyRowGroup {
                    if model.hasField {
                        WitlyRow(icon: CompoundIcon(\.chat), title: UntranslatedL10n.screenWitlyChatPageIdeas, action: onShowIdeas ?? { })
                            .disabled(onShowIdeas == nil)
                            .accessibilityIdentifier(WitlyInChatA11yIdentifiers.ideas)
                    }
                    WitlyRow(icon: CompoundIcon(\.search), title: UntranslatedL10n.screenWitlyChatAskAbout, action: onAsk)
                        .accessibilityIdentifier(WitlyInChatA11yIdentifiers.ask)
                }
            } else {
                WitlyMainButton(title: UntranslatedL10n.screenWitlyOffTurnOn, isBusy: chatSwitch.isTurningOn) { chatSwitch.set(true) }
                    .disabled(chatSwitch.isTurningOn)
                    .accessibilityIdentifier(WitlyInChatA11yIdentifiers.turnOn)
            }
            WitlyRowGroup {
                WitlyRow(icon: CompoundIcon(\.lock), title: UntranslatedL10n.screenWitlyKnowsTitle, value: UntranslatedL10n.screenWitlyChatPageLocked,
                         isNew: model.showsNews, leads: true, action: onOpenKnows)
                    .accessibilityIdentifier(WitlyInChatA11yIdentifiers.knows)
                WitlyRow(icon: CompoundIcon(\.info), title: UntranslatedL10n.screenWitlyKnowsWhyTheseReplies, action: onOpenWhy)
                    .accessibilityIdentifier(WitlyInChatA11yIdentifiers.why)
            }
            if chatSwitch.isOn {
                WitlyRowGroup {
                    WitlyRow(icon: CompoundIcon(\.block), title: UntranslatedL10n.screenWitlyOffRow, isDanger: true) { chatSwitch.set(false) }
                        .accessibilityIdentifier(WitlyInChatA11yIdentifiers.turnOff)
                }
            }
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
        VStack(spacing: 10) {
            WitlyMascotView(chatSwitch.isOn ? .rest : .doze, size: 76, isAnimated: true)
            Text(chatSwitch.isOn ? UntranslatedL10n.screenWitlyChatPageOn : UntranslatedL10n.screenWitlyChatPageOff)
                .font(WitlyTokens.Fonts.message)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
            Text(chatSwitch.isOn ? UntranslatedL10n.screenWitlyChatPageOnMessage : UntranslatedL10n.screenWitlyChatPageOffMessage)
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(EdgeInsets(top: 20, leading: 14, bottom: 14, trailing: 14))
    }
    
    private var switchesHeading: String {
        guard !model.chatName.isEmpty else { return UntranslatedL10n.screenWitlyChatPageOnlyHere }
        return UntranslatedL10n.screenWitlyChatPageOnlyHereNamed(model.chatName)
    }
    
    /// Nothing at all without any, as when the server lists none or can't be reached, or while Flirting is hidden.
    @ViewBuilder
    private var switches: some View {
        if !styleControls.switches.isEmpty {
            WitlyRowGroup(heading: switchesHeading, footer: UntranslatedL10n.screenWitlyChatPageNewIdeas, lines: .wholeRow) {
                ForEach(styleControls.switches) { control in
                    Toggle(isOn: .init { styleControls.isOn(control, inRoom: model.roomID) } set: { isOn in
                        Task { await model.set(control, isOn: isOn) }
                    }) {
                        WitlyRowText(title: control.name, subtitle: control.description)
                    }
                    .toggleStyle(WitlySwitchStyle())
                    .accessibilityIdentifier(WitlyInChatA11yIdentifiers.control(control.id))
                }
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
