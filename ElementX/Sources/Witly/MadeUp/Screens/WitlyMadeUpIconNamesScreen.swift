//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

/// Places of Element's where a button is only an icon, for its name in VoiceOver. `WITLY_ICON` says which one.
final class WitlyMadeUpIconNamesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "iconNames"
    }
    
    override var view: AnyView {
        switch ProcessInfo.witlySetting("WITLY_ICON") {
        case "map": AnyView(ElementNavigationStack { LocationSharingScreen(context: map.context) })
        case "photo": AnyView(WitlyMadeUpViewer(isOwn: false))
        case "ownPhoto": AnyView(WitlyMadeUpViewer(isOwn: true))
        default:
            AnyView(WitlyMadeUpBanner())
        }
    }
    
    private lazy var map = LocationSharingScreenViewModel.mock(type: .staticPinLocation)
}

/// It goes with either button, so that a test can see a tap.
private struct WitlyMadeUpBanner: View {
    @State private var isShown = true
    
    var body: some View {
        VStack(spacing: 0) {
            if isShown {
                KnockRequestsBannerView(requests: KnockRequestsBannerView_Previews.multipleRequests, onDismiss: { isShown = false }, onAccept: nil,
                                        onViewAll: { isShown = false })
            }
            Spacer()
        }
    }
}

/// The viewer for photos and files. Without `WITLY_SENDER`, which is `number` or `unknown`, the sender has a name.
private struct WitlyMadeUpViewer: View {
    @State private var viewModel: TimelineMediaPreviewViewModel?
    
    /// - Parameter isOwn: whether the user sent it, and so can delete it.
    init(isOwn: Bool) {
        _viewModel = State(initialValue: TimelineMediaPreviewModifier_Previews.makeViewModel(isOutgoing: isOwn, sender: Self.sender))
    }
    
    private static var sender: TimelineItemSender {
        switch ProcessInfo.witlySetting("WITLY_SENDER") {
        case "number": .init(id: "@whatsapp_447700900123:example.com")
        case "unknown": .init(id: "@instagram_1001:example.com", displayName: "Unknown user")
        default: .init(id: "@whatsapp_447700900456:example.com", displayName: "Sally Sanderson")
        }
    }
    
    var body: some View {
        Color.clear.timelineMediaPreview(viewModel: $viewModel)
            // As the screens that open it do, such as after deleting.
            .onReceive(viewModel?.actions ?? Empty().eraseToAnyPublisher()) { action in
                if action == .dismiss {
                    viewModel = nil
                }
            }
    }
}
#endif
