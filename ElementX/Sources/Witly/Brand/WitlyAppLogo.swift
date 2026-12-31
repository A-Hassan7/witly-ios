//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The logo of an app in white, on a disc in the app's colour. Draws nothing for `unknown`.
struct WitlyAppLogo: View {
    let platform: WitlyPlatformIdentity
    /// Of the whole disc. It doesn't grow with the text.
    let size: CGFloat
    /// For an app that isn't connected.
    var isGrey = false
    
    private var logo: ImageAsset? {
        switch platform {
        case .whatsapp: Asset.witlyWhatsAppLogo
        case .instagram: Asset.witlyInstagramLogo
        case .slack: Asset.witlySlackLogo
        case .unknown: nil
        }
    }
    
    var body: some View {
        if let logo {
            Image(asset: logo)
                .resizable()
                .foregroundStyle(.white)
                .frame(width: size * 0.64, height: size * 0.64)
                .frame(width: size, height: size)
                .background { disc }
                .accessibilityHidden(true)
        }
    }
    
    @ViewBuilder
    private var disc: some View {
        switch platform {
        case _ where isGrey: Circle().fill(WitlyTokens.Logo.grey)
        case .whatsapp: Circle().fill(WitlyTokens.Logo.whatsApp)
        case .instagram: Circle().fill(WitlyTokens.Logo.instagram)
        case .slack: Circle().fill(WitlyTokens.Logo.slack)
        case .unknown: EmptyView()
        }
    }
}

extension View {
    /// The logo of a chat's app, on the corner of the chat's picture. An unknown app has none.
    /// - Parameters:
    ///   - size: of the logo.
    ///   - background: what the picture stands on.
    ///   - offset: how far the logo, with the ring around it, goes beyond the corner of the picture.
    func witlyAppLogo(of platform: WitlyPlatformIdentity, size: CGFloat = 20, on background: Color,
                      offset: CGSize = .init(width: 3, height: 2)) -> some View {
        overlay(alignment: .bottomTrailing) {
            if platform != .unknown {
                WitlyAppLogo(platform: platform, size: size)
                    .padding(2)
                    .background(background, in: .circle)
                    .offset(offset)
            }
        }
    }
}
