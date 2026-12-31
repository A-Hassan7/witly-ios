//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// Places of Element's where a button is only an icon, for its name in VoiceOver. `WITLY_ICON` says which one.
final class WitlyMadeUpIconNamesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "iconNames"
    }
    
    override var view: AnyView {
        switch ProcessInfo.witlySetting("WITLY_ICON") {
        case "map": AnyView(ElementNavigationStack { LocationSharingScreen(context: map.context) })
        case "photo": AnyView(WitlyMadeUpViewer())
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

/// The viewer for photos and files.
private struct WitlyMadeUpViewer: View {
    @State private var viewModel: TimelineMediaPreviewViewModel? = TimelineMediaPreviewModifier_Previews.makeViewModel()
    
    var body: some View {
        Color.clear.timelineMediaPreview(viewModel: $viewModel)
    }
}
#endif
