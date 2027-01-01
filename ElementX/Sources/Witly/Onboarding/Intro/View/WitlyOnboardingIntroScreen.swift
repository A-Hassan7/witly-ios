//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The first page of the app: Dub, what Witly is for, and the two ways on.
struct WitlyOnboardingIntroScreen: View {
    let onGetStarted: () -> Void
    let onSignIn: () -> Void
    
    var body: some View {
        WitlyWayInCoralPage(mascot: .idea, title: UntranslatedL10n.screenWitlyWelcomeTitle, message: UntranslatedL10n.screenWitlyWelcomeMessage,
                            isWelcome: true) {
            EmptyView()
        } buttons: {
            WitlyWayInCoralButton(title: UntranslatedL10n.screenWitlyWelcomeGetStarted, action: onGetStarted)
            WitlyWayInCoralLink(title: UntranslatedL10n.screenWitlyWelcomeSignIn, action: onSignIn)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Not the title of the page, which would stand on the back button of the next one.
            ToolbarItem(placement: .principal) {
                Text(UntranslatedL10n.screenWitlyWelcomeBarTitle)
                    .font(WitlyTokens.Fonts.barTitle)
                    .foregroundStyle(WitlyAccent.coral.onFill)
            }
        }
    }
}

struct WitlyOnboardingIntroScreen_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        WitlyOnboardingIntroScreen(onGetStarted: { }, onSignIn: { })
    }
}
