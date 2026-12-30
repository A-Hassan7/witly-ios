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

/// "Security and privacy" of a chat: who can read it, and the link to it.
struct WitlyChatSecurityScreen: View {
    @Environment(\.witlyAccent) private var accent
    @ScaledMetric(relativeTo: .title2) private var iconSize = 46.0
    
    let context: RoomDetailsScreenViewModel.Context
    let model: WitlyChatInfoModel
    
    private var message: String? {
        guard let app = model.platform.displayName else { return nil }
        return model.chatSwitch?.isOn == true
            ? UntranslatedL10n.screenWitlyChatSecurityBridgeAndAi(app)
            : UntranslatedL10n.screenWitlyChatSecurityBridge(app)
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                WitlyChatPageHero(title: UntranslatedL10n.screenWitlyChatSecurityTitle, message: message) {
                    Image(systemSymbol: .shield)
                        .font(.system(size: min(iconSize, 80)))
                        .foregroundStyle(accent.text)
                }
                WitlyBoardGroup {
                    if let chatSwitch = model.chatSwitch {
                        // Opens the page of that name once it is there (pull request 78), like the tile in chat info.
                        WitlyBoardRow(icon: .system(.sparkles), title: UntranslatedL10n.screenWitlyOffSwitchTitle,
                                      value: chatSwitch.isOn ? UntranslatedL10n.screenWitlySettingsOn : UntranslatedL10n.screenWitlySettingsOff) {
                            chatSwitch.set(!chatSwitch.isOn)
                        }
                        .disabled(chatSwitch.isTurningOn)
                        .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.chatInfoSwitch)
                    }
                    if let link = context.viewState.witlySharedLink {
                        ShareLink(item: link) {
                            WitlyBoardRow(icon: .compound(\.link), title: UntranslatedL10n.screenWitlyChatSecurityLink,
                                          note: UntranslatedL10n.screenWitlyChatSecurityLinkNote)
                        }
                        .buttonStyle(WitlyBoardPressedStyle())
                    }
                    // Element's own page, for the few who may change who can join.
                    if context.viewState.canSeeSecurityAndPrivacy {
                        WitlyBoardRow(icon: .compound(\.admin), title: L10n.screenSecurityAndPrivacyRoomAccessSectionHeader) {
                            context.send(viewAction: .processTapSecurityAndPrivacy)
                        }
                    }
                }
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.bottom, 24)
        }
        .witlyChatPage(title: UntranslatedL10n.screenWitlyChatInfoSecurity)
        .witlyChatSwitch(model.chatSwitch)
        .environment(\.witlyShowsNewKnows, true)
    }
}
