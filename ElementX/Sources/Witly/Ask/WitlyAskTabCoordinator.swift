//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Ask Witly as a tab of the bottom bar, for `WitlyAssistantNavigator`.
struct WitlyAskTab {
    let isShown: () -> Bool
    /// Whether another tab or a sheet can be shown now.
    let isFree: () -> Bool
    let show: () -> Void
    /// Closes what the page has open over it, such as Create. False if there is nothing.
    let closeSheets: () -> Bool
}

/// The conversation about all chats, which is a sheet as long as there is no bottom bar.
final class WitlyAskTabCoordinator: CoordinatorProtocol {
    /// A new one makes the page anew, without what it has open. The conversation itself stays.
    @Observable
    final class Visit {
        var id = UUID()
        /// Whether the page shows another one, such as the past questions. The bar goes then.
        var hasPushedPage = false
    }
    
    let visit = Visit()
    private let assistant: WitlyAssistant
    private let mediaProvider: MediaProviderProtocol?
    private let onBack: () -> Void
    
    /// - Parameter onBack: leaves the start page.
    init(assistant: WitlyAssistant, mediaProvider: MediaProviderProtocol?, onBack: @escaping () -> Void) {
        self.onBack = onBack
        self.assistant = assistant
        self.mediaProvider = mediaProvider
    }
    
    /// Closes what the page has open over it, such as Create.
    func renew() {
        visit.id = UUID()
        visit.hasPushedPage = false
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyAskTabView(visit: visit, assistant: assistant, mediaProvider: mediaProvider, onBack: onBack))
    }
}

private struct WitlyAskTabView: View {
    let visit: WitlyAskTabCoordinator.Visit
    let assistant: WitlyAssistant
    let mediaProvider: MediaProviderProtocol?
    let onBack: () -> Void
    
    var body: some View {
        // Not a group: a navigation stack with an `id` of its own can crash on iOS 26, see `ElementNavigationStack`.
        VStack(spacing: 0) {
            if WitlyRedesign.showsAskPage {
                ElementNavigationStack {
                    WitlyAskPage(conversation: assistant.conversation(for: .inbox), assistant: assistant, onBack: onBack,
                                 onPushedPage: { visit.hasPushedPage = $0 })
                }
            } else {
                WitlyAskScreen(conversation: assistant.conversation(for: .inbox), assistant: assistant, mediaProvider: mediaProvider)
            }
        }
        .id(visit.id)
    }
}
