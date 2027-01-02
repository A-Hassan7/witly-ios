//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Find a setting": words to try and the pages opened most, or the settings that match.
struct WitlyFindSettingScreen: View {
    private static let words = [UntranslatedL10n.screenWitlySettingsFindWordMute, UntranslatedL10n.screenWitlySettingsFindWordDark,
                                UntranslatedL10n.screenWitlySettingsFindWordBackup, UntranslatedL10n.screenWitlySettingsFindWordLogOut,
                                UntranslatedL10n.screenWitlySettingsFindWordFlirting, UntranslatedL10n.screenWitlySettingsPin,
                                UntranslatedL10n.screenWitlySettingsFindWordSlack]
    private static let links = [WitlySetting.notifications, .rules, .connectedApps, .privacy]
    
    @Environment(\.witlyAccent) private var accent
    
    /// Developer options, which this page leads to, can hide Flirting or show it again.
    @ObservedObject var styleControls: WitlyStyleControlsStore
    /// Those that this build or this account doesn't have.
    let findHidden: () -> Set<WitlySetting>
    let onOpen: (WitlySetting) -> Void
    
    @State private var query: String
    @State private var hasAppeared = false
    @FocusState private var isFocused: Bool
    
    init(query: String = "", styleControls: WitlyStyleControlsStore = .init(), hidden: @escaping () -> Set<WitlySetting>,
         onOpen: @escaping (WitlySetting) -> Void) {
        self.styleControls = styleControls
        findHidden = hidden
        self.onOpen = onOpen
        _query = State(initialValue: query)
    }
    
    private var hasQuery: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WitlyTokens.Space.betweenGroups) {
                field
                if hasQuery {
                    results
                } else {
                    suggestions
                }
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.vertical, 6)
        }
        .scrollDismissesKeyboard(.immediately)
        .background { WitlyTokens.paper.ignoresSafeArea() }
        .witlyMakesRoomForConnectionNotice(on: WitlyTokens.paper, space: 6)
        .navigationTitle(UntranslatedL10n.screenWitlySettingsFind)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            // Not on the way back from a setting, where the keyboard would cover what was found.
            guard !hasAppeared else { return }
            hasAppeared = true
            // A moment later, as the field has to be on the screen.
            Task { isFocused = true }
        }
    }
    
    private var field: some View {
        HStack(spacing: 8) {
            CompoundIcon(\.search, size: .small, relativeTo: WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
                .accessibilityHidden(true)
            TextField(UntranslatedL10n.screenWitlySettingsFind, text: $query, prompt: Text(UntranslatedL10n.screenWitlySettingsFind).foregroundStyle(WitlyTokens.muted))
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.ink)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .focused($isFocused)
                .accessibilityIdentifier(WitlyBoardA11yIdentifiers.searchField)
            if !query.isEmpty {
                Button { query = "" } label: {
                    CompoundIcon(\.close, size: .small, relativeTo: WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                        .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(UntranslatedL10n.screenWitlySettingsFindClear)
                .padding(.trailing, -14)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: WitlyTokens.tapSize)
        .background(WitlyTokens.field, in: .capsule)
        .contentShape(.capsule)
        .onTapGesture { isFocused = true }
    }
    
    // MARK: - Before the user types
    
    @ViewBuilder
    private var suggestions: some View {
        let hidden = findHidden()
        WitlyBoardHeading(title: UntranslatedL10n.screenWitlySettingsFindTry)
            .padding(.top, 6)
        WitlyWrappingRow(spacing: 8) {
            // Not one that finds nothing.
            ForEach(Self.words.filter { !WitlySetting.matching($0, hidden: hidden).isEmpty }, id: \.self) { word in
                Button {
                    query = word
                    // Nothing more to type, so all that was found can be seen.
                    isFocused = false
                } label: {
                    Text(word)
                        .font(WitlyTokens.Fonts.heading)
                        .foregroundStyle(accent.text)
                        .padding(.horizontal, 15)
                        .frame(minHeight: WitlyTokens.tapSize)
                        .background(accent.tint, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(WitlyBoardPressedStyle())
            }
        }
        WitlyBoardGroup(title: UntranslatedL10n.screenWitlySettingsFindLinks) {
            ForEach(Self.links) { row($0) }
        }
        .padding(.top, 6)
    }
    
    // MARK: - Results
    
    @ViewBuilder
    private var results: some View {
        let found = WitlySetting.matching(query, hidden: findHidden())
        if found.isEmpty {
            WitlyBoardMessage(mascot: .none, title: UntranslatedL10n.screenWitlySettingsFindNone, message: UntranslatedL10n.screenWitlySettingsFindNoneMessage,
                              actionTitle: UntranslatedL10n.screenWitlySettingsFindClear, isMainAction: false) { query = "" }
        } else {
            WitlyBoardGroup(title: UntranslatedL10n.screenWitlySettingsFindResults) {
                ForEach(found) { row($0, note: $0.place) }
            }
            .padding(.top, 6)
        }
    }
    
    private func row(_ setting: WitlySetting, note: String? = nil) -> some View {
        WitlyBoardRow(icon: setting.icon, title: setting.title, note: note) {
            isFocused = false
            onOpen(setting)
        }
        .accessibilityIdentifier(WitlyBoardA11yIdentifiers.setting(setting))
    }
}

/// Goes on in the next line when a line is full.
private struct WitlyWrappingRow: Layout {
    let spacing: CGFloat
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(in: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: proposal.width ?? frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(in: bounds.width, subviews: subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .init(frame.size))
        }
    }
    
    private func frames(in width: CGFloat, subviews: Subviews) -> [CGRect] {
        var next = CGPoint.zero
        var lineHeight: CGFloat = 0
        return subviews.map { subview in
            let size = subview.sizeThatFits(.init(width: width, height: nil))
            if next.x > 0, next.x + size.width > width {
                next = CGPoint(x: 0, y: next.y + lineHeight + spacing)
                lineHeight = 0
            }
            defer { next.x += size.width + spacing }
            lineHeight = max(lineHeight, size.height)
            return CGRect(origin: next, size: size)
        }
    }
}

// MARK: - Previews

#if DEBUG
struct WitlyFindSettingScreen_Previews: PreviewProvider {
    static var previews: some View {
        ForEach(["", "lock", "zebra"], id: \.self) { query in
            ElementNavigationStack { WitlyFindSettingScreen(query: query, hidden: { [] }, onOpen: { _ in }) }
                .previewDisplayName(query.isEmpty ? "Suggestions" : query)
        }
    }
}
#endif
