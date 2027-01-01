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

/// The picture of a chat in its top bar, with the logo of the chat's app on the corner. Around the logo a round gap is cut out of the
/// picture, so that whatever is behind it shows there: iOS's glass in light and dark, or the bar before iOS 26.
nonisolated enum WitlyTitlePicture {
    static let size: CGFloat = 36
    static let logoSize: CGFloat = 16
    /// How far the logo goes beyond the right edge of the picture. Its lower edge is level with the picture's.
    static let logoBeyond: CGFloat = 4
    static let gap: CGFloat = 2
    /// From the picture, not from the logo, to the words.
    static let toWords: CGFloat = 14
    static let toWordsWithoutLogo: CGFloat = 10
    
    /// The picture without the gap. Fill it with the even-odd rule.
    nonisolated struct Cut: Shape {
        func path(in rect: CGRect) -> Path {
            let logo = CGRect(x: rect.maxX + logoBeyond - logoSize, y: rect.maxY - logoSize, width: logoSize, height: logoSize)
            var path = Path(rect)
            path.addEllipse(in: logo.insetBy(dx: -gap, dy: -gap))
            return path
        }
    }
}

extension View {
    /// The logo of a chat's app, on the corner of the chat's picture. An unknown app has none.
    /// - Parameters:
    ///   - size: of the logo.
    ///   - background: what the picture stands on.
    func witlyAppLogo(of platform: WitlyPlatformIdentity, size: CGFloat = 20, on background: Color) -> some View {
        overlay(alignment: .bottomTrailing) {
            if platform != .unknown {
                WitlyAppLogo(platform: platform, size: size)
                    .padding(2)
                    .background(background, in: .circle)
                    .offset(x: 3, y: 2)
            }
        }
    }
    
    /// The same for the picture in a chat's top bar, which is `WitlyTitlePicture.size` large.
    func witlyTitleLogo(of platform: WitlyPlatformIdentity) -> some View {
        mask {
            if platform == .unknown {
                Rectangle()
            } else {
                WitlyTitlePicture.Cut().fill(style: .init(eoFill: true))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            WitlyAppLogo(platform: platform, size: WitlyTitlePicture.logoSize)
                .padding(.trailing, -WitlyTitlePicture.logoBeyond)
        }
    }
}
