//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Compound
import SwiftUI

/// The shared parts: colours, mascot, moods, style controls and kinds.
final class WitlyMadeUpPartsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "parts"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpPartsView())
    }
}

/// The main button with its longest titles, and in every state. Look at it on an iPhone SE, at the usual and the largest text size.
final class WitlyMadeUpMainButtonScreen: WitlyMadeUpScreen {
    override class var name: String {
        "main-button"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpMainButtonView())
    }
}

private struct WitlyMadeUpMainButtonView: View {
    private let turnOff = UntranslatedL10n.screenWitlyOffConfirm
    private let connect = UntranslatedL10n.screenWitlyInboxConnectAnother
    
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Button(turnOff) { }.buttonStyle(WitlyMainButtonStyle(isDestructive: true))
                WitlyMainButton(title: connect) { }
                WitlyMainButton(title: turnOff) { }.disabled(true)
                WitlyMainButton(title: connect, isBusy: true) { }.disabled(true)
                WitlyMainButton(title: connect, isIncomplete: true) { }
                WitlyMainButton(title: connect, isCompact: true) { }
                // As narrow as in an empty inbox.
                WitlyMainButton(title: connect) { }.frame(width: 240)
            }
            .padding(WitlyTokens.Space.screenEdge)
        }
        .background(WitlyTokens.paper)
    }
}

/// Everything that the screens of the redesign share, to compare with the drawing.
private struct WitlyMadeUpPartsView: View {
    private let neutrals: [(String, Color)] = [
        ("paper", WitlyTokens.paper), ("soft", WitlyTokens.soft), ("field", WitlyTokens.field), ("input", WitlyTokens.input),
        ("edge", WitlyTokens.edge), ("muted", WitlyTokens.muted), ("ink", WitlyTokens.ink), ("danger", WitlyTokens.danger),
        ("destroy", WitlyTokens.destroy), ("wall", WitlyTokens.wall)
    ]
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(WitlyAccent.allCases) { accent in
                    HStack(spacing: 8) {
                        chip(accent.rawValue, accent.onFill, on: accent.fill)
                        chip("tint", accent.text, on: accent.tint)
                        chip("bubble", accent.onBubble, on: accent.bubble)
                        WitlyMascotView(.idea, size: 40).environment(\.witlyAccent, accent)
                    }
                }
                LazyVGrid(columns: [.init(.adaptive(minimum: 76))]) {
                    ForEach(neutrals, id: \.0) { name, color in
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: WitlyTokens.Radius.textBox).fill(color).stroke(WitlyTokens.edge).frame(height: 40)
                            Text(name).font(.compound.bodyXS)
                        }
                    }
                }
                VStack(spacing: 8) {
                    WitlyMainButton(title: "Main button") { }
                    WitlyMainButton(title: "Main button, inactive") { }.disabled(true)
                    Button("Button that deletes") { }.buttonStyle(WitlyMainButtonStyle(isDestructive: true))
                }
                ForEach(WitlyMadeUp.moods) { mood in
                    Text("\(mood.emoji) \(mood.name): \(WitlyMadeUp.replies.first { $0.mood == mood }?.text ?? "")").font(.compound.bodySM)
                }
                ForEach(WitlyMadeUp.styleControls) { control in
                    Text("\(control.name): \(control.isSwitch ? "switch" : control.options.map(\.label).joined(separator: ", "))").font(.compound.bodySM)
                }
                ForEach(WitlyMadeUp.kinds) { kind in
                    Label { Text("\(kind.name), \(kind.price() ?? 0) credits") } icon: { kind.image }.font(.compound.bodyMD)
                }
            }
            .padding(WitlyTokens.Space.screenEdge)
        }
        .foregroundStyle(WitlyTokens.ink)
        .background(WitlyTokens.paper)
    }
    
    private func chip(_ name: String, _ text: Color, on background: Color) -> some View {
        Text(name)
            .font(.compound.bodySMSemibold)
            .foregroundStyle(text)
            .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
            .background(background, in: .capsule)
    }
}
#endif
