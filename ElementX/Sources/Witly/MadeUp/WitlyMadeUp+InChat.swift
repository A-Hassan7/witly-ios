//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import UIKit

/// The invented chats as "Witly in this chat" and "Flirting" take them.
extension WitlyMadeUp {
    static let knownChats = chats.map { chat in
        let summary = chat.summary
        return WitlyKnowsChat(id: summary.id, name: summary.name, avatar: summary.avatar, platform: summary.platform, isGroup: chat.isGroup)
    }
    
    /// Knows the invented chats. What it learned in the first of them is new.
    static func assistant(service: WitlyPreviewContextService? = nil, isOff: Bool = false) -> WitlyAssistant {
        let roomID = chats[0].id
        let news = WitlyContextLine(title: "Karaoke", text: "Priya wants to sing a duet on Friday", lastSeen: Date(timeIntervalSince1970: 1_790_000_000))
        let service = service ?? .init(briefs: [roomID: .init(sections: ["open": [news]])])
        let knows = WitlyKnows.preview(service: service, directory: .init(chats: knownChats))
        if isOff {
            knows.loader.chatsOff.changed(roomID, isOff: true)
        }
        return .inert(knows: knows)
    }
    
    /// With `WITLY_END=1` the screen shows its end, and with `WITLY_MIDDLE=1` its middle, for pictures with the largest text.
    static func scrollIfAsked() {
        guard let part: CGFloat = WitlyRedesign.isOn("WITLY_END") ? 1 : WitlyRedesign.isOn("WITLY_MIDDLE") ? 0.5 : nil else { return }
        Task {
            try? await Task.sleep(for: .seconds(2))
            let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            for scrollView in windows.flatMap(scrollViews) {
                let end = scrollView.contentSize.height - scrollView.bounds.height + scrollView.adjustedContentInset.bottom
                scrollView.setContentOffset(.init(x: 0, y: max(end * part, -scrollView.adjustedContentInset.top)), animated: false)
            }
        }
    }
    
    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        [view as? UIScrollView].compactMap(\.self) + view.subviews.flatMap(scrollViews)
    }
}
#endif
