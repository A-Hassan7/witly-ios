//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The Witly bottom sheet (product-spec §7.3): the deeper, deliberate control surface behind the ✨
/// button, distinct from the always-visible carousel above the composer. Presented as a native sheet
/// from `WitlySuggestionsBarContainer` — see `PATCHES.md` for why no new core seam was needed.
///
/// Suggestions, Ask Witly and Settings (response-style controls) work; Wits is a placeholder.
struct WitlyPanelView: View {
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    @State private var detent = PresentationDetent.medium
    
    private var conversation: WitlyAskConversation {
        viewModel.assistant.conversation(for: .room(id: viewModel.roomID))
    }
    
    var body: some View {
        VStack(spacing: 0) {
            tabStrip
            Divider()
            content
                .frame(maxHeight: .infinity)
        }
        .background(Color.compound.bgCanvasDefault)
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .onAppear(perform: makeRoom)
        .onChange(of: viewModel.panelTab) { makeRoom() }
        .onChange(of: conversation.isEmpty) { makeRoom() }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            detent = .large
        }
    }
    
    /// An answer and its messages need the whole height.
    private func makeRoom() {
        if viewModel.panelTab == .askWitly, !conversation.isEmpty {
            detent = .large
        }
    }
    
    private var tabStrip: some View {
        HStack(spacing: 0) {
            ForEach(WitlyPanelTab.allCases) { tab in
                tabButton(tab)
            }
        }
        .padding(.top, 8)
    }
    
    private func tabButton(_ tab: WitlyPanelTab) -> some View {
        Button {
            viewModel.panelTab = tab
        } label: {
            VStack(spacing: 4) {
                Image(systemName: tab.systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    // The symbols differ in height, the titles below them line up.
                    .frame(height: 20)
                Text(tab.title)
                    .font(viewModel.panelTab == tab ? .compound.bodyXSSemibold : .compound.bodyXS)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            // Four titles share the width. As in a tab bar, holding one shows it large instead.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(viewModel.panelTab == tab ? WitlyBrand.colorScheme.accentText : Color.compound.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                if viewModel.panelTab == tab {
                    Capsule()
                        .fill(WitlyBrand.colorScheme.accentText)
                        .frame(width: 40, height: 2)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(viewModel.panelTab == tab ? [.isSelected] : [])
        .accessibilityShowsLargeContentViewer { Label(tab.title, systemImage: tab.systemImage) }
    }
    
    @ViewBuilder
    private var content: some View {
        switch viewModel.panelTab {
        case .suggestions:
            WitlyPanelSuggestionsView(viewModel: viewModel)
        case .askWitly:
            VStack(alignment: .trailing, spacing: 0) {
                WitlyPanelAskButtons(conversation: conversation, assistant: viewModel.assistant)
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                WitlyAskView(conversation: conversation, assistant: viewModel.assistant, room: viewModel.room,
                             mediaProvider: viewModel.mediaProvider)
            }
        case .wits:
            WitlyPanelPlaceholderView(title: "Wits",
                                      message: "Browse and manage Witly personas. Coming soon.",
                                      systemImage: "person.2")
        case .settings:
            WitlyStyleControlsView(viewModel: viewModel)
        }
    }
}

private struct WitlyPanelAskButtons: View {
    let conversation: WitlyAskConversation
    let assistant: WitlyAssistant
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        // Large titles don't fit next to each other.
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            if !conversation.isEmpty {
                WitlyPillButton(title: UntranslatedL10n.screenWitlyAskNewQuestion, icon: \.compose, action: conversation.startOver)
            }
            WitlyAskHistoryButton(conversation: conversation, assistant: assistant, style: .pill)
        }
    }
}

/// A reusable "not built yet" shell for panel tabs out of scope this pass, so the tab strip is real
/// and navigable without pretending the feature exists.
struct WitlyPanelPlaceholderView: View {
    let title: String
    let message: String
    let systemImage: String
    
    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: systemImage)
                .font(.system(size: 32))
                .foregroundStyle(.compound.iconSecondary)
            Text(title)
                .font(.compound.headingSMSemibold)
                .foregroundStyle(.compound.textPrimary)
            Text(message)
                .font(.compound.bodyMD)
                .foregroundStyle(.compound.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Previews

struct WitlyPanelView_Previews: PreviewProvider, TestablePreview {
    static let empty = makeViewModel(.preview())
    static let answered = makeViewModel(.preview(events: [.answer(.preview)]))
    
    static var previews: some View {
        WitlyPanelView(viewModel: empty)
            .previewDisplayName("Ask Witly")
        asked(answered)
            .previewDisplayName("Ask Witly with an answer")
    }
    
    private static func asked(_ viewModel: WitlyRoomSuggestionsViewModel) -> some View {
        let conversation = viewModel.assistant.conversation(for: .room(id: viewModel.roomID))
        if conversation.isEmpty {
            conversation.ask("When does Sam land?")
        }
        return WitlyPanelView(viewModel: viewModel)
    }
    
    private static func makeViewModel(_ assistant: WitlyAssistant) -> WitlyRoomSuggestionsViewModel {
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: "!sam:example.com",
                                                      timelineController: TimelineControllerMock(.init()),
                                                      apiClient: AGChatAPIClient(session: WitlySession()),
                                                      styleControlsStore: WitlyStyleControlsStore(clientProxy: ClientProxyMock(.init())),
                                                      assistant: assistant,
                                                      roomInfo: { .init(id: "!sam:example.com", name: "Sam", isDirect: true) })
        viewModel.panelTab = .askWitly
        return viewModel
    }
}
