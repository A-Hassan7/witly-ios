//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// A chat in which somebody sent where they are, a place and their live location, in an app without a key for maps.
/// Start it with `WITLY_LOOK=1` and `WITLY_IDEA_CARD=1`, or it looks like today's.
final class WitlyMadeUpLocationScreen: WitlyMadeUpScreen {
    override class var name: String {
        "location"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpLocationView())
    }
}

private struct WitlyMadeUpLocationView: View {
    @State private var chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[0], items: Self.items, hasMapKey: false)
    
    var body: some View {
        chat.screen
    }
    
    private static var items: [RoomTimelineItemProtocol] {
        let sender = TimelineItemSender(id: WitlyMadeUp.priya.id, displayName: WitlyMadeUp.priya.name)
        let park = GeoURI(latitude: 51.5073, longitude: -0.1657)
        func id(_ number: Int) -> TimelineItemIdentifier {
            .event(uniqueID: .init("location-\(number)"), eventOrTransactionID: .eventID("$location-\(number)"))
        }
        func place(_ number: Int, _ kind: StaticLocationKind) -> LocationRoomTimelineItem {
            .init(id: id(number), timestamp: .now, isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: sender,
                  content: .init(body: "Location", geoURI: park, kind: kind))
        }
        return [
            SeparatorRoomTimelineItem(id: .virtual(uniqueID: .init("today")), timestamp: .now),
            place(1, .sender),
            place(2, .pin),
            LiveLocationRoomTimelineItem(id: id(3), timestamp: .now, isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: sender,
                                         content: .init(isLive: true, timeoutDate: .now.addingTimeInterval(3600), lastGeoURI: park))
        ]
    }
}
#endif
