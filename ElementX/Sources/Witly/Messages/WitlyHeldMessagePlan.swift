//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CoreGraphics

/// What stands on the card below a held message. What is offered, and until when, is that of `WitlyMessageMenuPlan`.
struct WitlyHeldMessagePlan: Equatable {
    /// What Witly does with the message, above the rows.
    enum Tile: Hashable {
        case suggest, make, popular
    }
    
    let tiles: [Tile]
    let rows: [TimelineItemMenuAction]
    /// Behind "More". Without any there is no such row.
    let more: [TimelineItemMenuAction]
    
    /// - Parameter hasPopular: whether a GIF or meme can be sent as a reply to the message.
    init(actions: TimelineItemMenuActions, item: EventBasedTimelineItemProtocol, canEdit: Bool, canDelete: Bool, hasPopular: Bool = WitlyRedesign.repliesWithPopular) {
        let wasSent = item.isRemoteMessage && !item.hasFailedToSend
        let plan = WitlyMessageMenuPlan(actions: actions, hasFailedToSend: !wasSent, canEdit: canEdit, canDelete: canDelete)
        let offered = plan.quick + plan.rows
        tiles = [offered.contains(.suggestReply) ? .suggest : nil,
                 offered.contains(.makeSomething) ? .make : nil,
                 hasPopular && offered.contains(.suggestReply) ? .popular : nil].compactMap(\.self)
        
        let others = offered.filter { $0 != .suggestReply && $0 != .makeSomething }
        let first = others.filter { Self.isFirst($0, isOutgoing: item.isOutgoing) }
        // One that wasn't sent, or can't be read, has few rows, and all of them at once.
        if wasSent, !first.isEmpty {
            rows = first
            more = others.filter { !first.contains($0) }
        } else {
            rows = others
            more = []
        }
    }
    
    private static func isFirst(_ action: TimelineItemMenuAction, isOutgoing: Bool) -> Bool {
        switch action {
        case .reply, .edit, .copy, .downloadMedia, .forward, .viewInRoomTimeline: true
        // Somebody else's is behind "More".
        case .redact: isOutgoing
        default: false
        }
    }
}

/// The sizes of the card in the drawing. With larger text it gets higher.
nonisolated struct WitlyHeldMessageCardMetrics: Equatable {
    static let width: CGFloat = 284
    static let padding: CGFloat = 7
    static let belowTiles: CGFloat = 5
    
    let measures: WitlyHeldMessagePlace.Measures
    let tileHeight: CGFloat
    let reactionsWidth: CGFloat
    
    init(windowWidth: CGFloat) {
        measures = .fitting(windowWidth: windowWidth)
        (tileHeight, reactionsWidth) = windowWidth > 320 ? (74, 318) : (66, 300)
    }
    
    /// - Parameter tiles: one alone is as high as a row.
    func height(tiles: Int, rows: Int) -> CGFloat {
        let tilesHeight = tiles == 0 ? 0 : (tiles == 1 ? measures.rowHeight : tileHeight) + Self.belowTiles
        return 2 * Self.padding + tilesHeight + CGFloat(rows) * measures.rowHeight
    }
    
    /// With three rows.
    var leastHeight: CGFloat {
        height(tiles: 3, rows: 3)
    }
}
