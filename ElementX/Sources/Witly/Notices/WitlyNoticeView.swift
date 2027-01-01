//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The bubble of a bridge's notice, on the side of who sent the original.
struct WitlyNoticeTimelineView: View {
    let timelineItem: NoticeRoomTimelineItem
    
    var body: some View {
        TimelineStyler(timelineItem: timelineItem) {
            if let notice = timelineItem.content.witlyNotice {
                WitlyNoticeView(notice: notice)
            }
        }
    }
}

/// What is in it. A tap opens the other app, if it is installed.
struct WitlyNoticeView: View {
    @Environment(\.witlyBubble) private var bubble
    @Environment(\.witlyStacksInBubble) private var isStacked
    
    let notice: WitlyNotice
    var opener = WitlyAppOpener.current
    
    var body: some View {
        // The icon above, so that the words have the whole width of the bubble.
        let layout = isStacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        layout {
            CompoundIcon(notice.icon, size: .small, relativeTo: .compound.bodyLG)
                .foregroundStyle(quietColor)
                .accessibilityHidden(true)
            
            VStack(alignment: .leading, spacing: 2) {
                if let title = notice.title {
                    Text(title)
                        .font(.compound.bodyLG)
                        .foregroundStyle(color)
                }
                if let caption = notice.caption {
                    Text(caption)
                        .font(.compound.bodyLG)
                        .foregroundStyle(color)
                }
                if let secondLine = notice.secondLine {
                    Text(secondLine)
                        .font(.compound.bodySM)
                        .foregroundStyle(quietColor)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
        .contentShape(.rect)
        .onTapGesture(perform: openApp)
    }
    
    private var color: Color {
        bubble?.text ?? .compound.textPrimary
    }
    
    private var quietColor: Color {
        bubble?.time ?? .compound.textSecondary
    }
    
    private func openApp() {
        guard let app = WitlyOtherApp.all.first(where: { $0.platform == notice.platform }), app.canBeChecked, opener.isInstalled(app) else { return }
        Task { _ = await opener.open(app) }
    }
}
