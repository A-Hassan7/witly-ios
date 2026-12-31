//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SFSafeSymbols
import SwiftUI

final class WitlyChatSecurityCoordinator: CoordinatorProtocol {
    private let context: RoomDetailsScreenViewModel.Context
    private let model: WitlyChatInfoModel
    
    init(context: RoomDetailsScreenViewModel.Context, model: WitlyChatInfoModel) {
        self.context = context
        self.model = model
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyChatSecurityScreen(context: context, model: model))
    }
}

/// "Security and privacy" of a chat: who can read it, once those texts are approved (`WitlyRedesign.showsChatReaders`), whether Witly is on,
/// and the link to it.
struct WitlyChatSecurityScreen: View {
    @Environment(\.witlyAccent) private var accent
    @ScaledMetric(relativeTo: .title2) private var iconSize = 46.0
    
    let context: RoomDetailsScreenViewModel.Context
    let model: WitlyChatInfoModel
    
    var body: some View {
        ScrollView {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                if model.showsReaders {
                    WitlyChatPageHero(title: UntranslatedL10n.screenWitlyChatSecurityTitle, messages: model.readers) {
                        Image(systemSymbol: .shield)
                            .font(.system(size: min(iconSize, 80)))
                            .foregroundStyle(accent.text)
                    }
                }
                WitlyBoardGroup {
                    if let chatSwitch = model.chatSwitch {
                        WitlyBoardRow(icon: .asset(Asset.witlyTune), title: UntranslatedL10n.screenWitlyOffSwitchTitle,
                                      value: chatSwitch.isOn ? UntranslatedL10n.screenWitlySettingsOn : UntranslatedL10n.screenWitlySettingsOff) {
                            model.openWitlyInChat()
                        }
                        .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.chatInfoSwitch)
                    }
                    if let link = context.viewState.witlySharedLink {
                        ShareLink(item: link) {
                            WitlyBoardRow(icon: .compound(\.link), title: UntranslatedL10n.screenWitlyChatSecurityLink,
                                          note: UntranslatedL10n.screenWitlyChatSecurityLinkNote)
                        }
                        .buttonStyle(WitlyBoardPressedStyle())
                    }
                }
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.top, model.showsReaders ? 0 : 6) // As on the pages of You without a picture at the top.
            .padding(.bottom, 24)
        }
        .witlyChatPage(title: UntranslatedL10n.screenWitlyChatInfoSecurity)
        .onAppear { model.pageAppeared() }
        .task { await model.confirmSwitch() }
    }
}
