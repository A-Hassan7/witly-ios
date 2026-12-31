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
            AnyView(VStack(spacing: 0) {
                KnockRequestsBannerView(requests: KnockRequestsBannerView_Previews.multipleRequests, onDismiss: { }, onAccept: nil, onViewAll: { })
                Spacer()
            })
        }
    }
    
    private lazy var map = LocationSharingScreenViewModel.mock(type: .staticPinLocation)
}

/// The viewer for photos and files.
private struct WitlyMadeUpViewer: View {
    @State private var viewModel: TimelineMediaPreviewViewModel?
    
    /// - Parameter isOwn: whether the user sent it, and so can delete it.
    init(isOwn: Bool) {
        _viewModel = State(initialValue: TimelineMediaPreviewModifier_Previews.makeViewModel(isOutgoing: isOwn))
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
