//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Compound
import SwiftUI

/// Element's own parts in the chosen colour. Start it with `WITLY_LOOK=1`, and `WITLY_COLOUR=blue` for another colour than coral.
/// `WITLY_IDEA_CARD=1` gives its bubbles and wallpaper the new look too.
final class WitlyMadeUpColoursScreen: WitlyMadeUpScreen {
    override class var name: String {
        "colours"
    }
    
    override var view: AnyView {
        AnyView(ElementNavigationStack { WitlyMadeUpColoursView() })
    }
}

private struct WitlyMadeUpColoursView: View {
    @Environment(\.witlyAccent) private var accent
    @State private var isOn = true
    @State private var isOff = false
    @State private var text = ""
    
    var body: some View {
        Form {
            Section {
                ListRow(label: .default(title: "A row", description: "Its second line", icon: \.notifications), kind: .navigationLink { })
                ListRow(label: .default(title: "Switched on", icon: \.lock), kind: .toggle($isOn))
                ListRow(label: .default(title: "Switched off", icon: \.visibilityOn), kind: .toggle($isOff))
                ListRow(label: .plain(title: "Chosen"), kind: .selection(isSelected: true) { })
                ListRow(label: .plain(title: "One of several, chosen"), kind: .multiSelection(isSelected: true) { })
                ListRow(label: .plain(title: "One of several, not chosen"), kind: .multiSelection(isSelected: false) { })
                ListRow(label: .action(title: "An action", icon: \.plus), kind: .button { })
                ListRow(label: .action(title: "Delete", icon: \.delete, role: .destructive), kind: .button { })
            } header: {
                Text("A group").compoundListSectionHeader()
            }
            
            Section {
                VStack(spacing: 10) {
                    Button("Main button") { }.buttonStyle(.compound(.primary))
                    Button("Main button, inactive") { }.buttonStyle(.compound(.primary)).disabled(true)
                    Button("Button that deletes", role: .destructive) { }.buttonStyle(.compound(.primary))
                    HStack(spacing: 10) {
                        Button("Outlined") { }.buttonStyle(.compound(.secondary))
                        Button("Only text") { }.buttonStyle(.compound(.tertiary))
                    }
                    WitlyTextButton(title: "Only text, of the redesign") { }
                    WitlyTextButton(title: "Only text, inactive") { }.disabled(true)
                    WitlyQuietButton(title: "Quiet button") { }
                    WitlyQuietButton(title: "Quiet button, inactive") { }.disabled(true)
                    WitlyQuietButton(title: "Quiet button on a group", isOnSoft: true) { }
                        .padding(WitlyTokens.Space.insideTile)
                        .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
                    HStack(spacing: 14) {
                        SendButton { }
                        StopButton { }
                        NotificationCountBadge(count: 42)
                        BadgeLabel(title: "Label", icon: \.lockSolid, style: .accent)
                        Text("A [link](https://example.com)").tint(.compound.textLinkExternal)
                    }
                    TextField("Hint", text: $text).textFieldStyle(.compound(.raised))
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            
            Section {
                VStack(spacing: WitlyTokens.Space.betweenBubbles) {
                    Text("Their message")
                        .bubbleBackground(isOutgoing: false, color: .compound._bgBubbleIncoming)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("Your message")
                        .bubbleBackground(isOutgoing: true, color: .compound._bgBubbleOutgoing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .foregroundStyle(.compound.textPrimary)
                .padding(WitlyTokens.Space.insideTile)
                .background { WitlyRoomBackgroundView(background: WitlyBrand.colorScheme.roomBackground) }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
        .compoundList()
        .navigationTitle(accent.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
