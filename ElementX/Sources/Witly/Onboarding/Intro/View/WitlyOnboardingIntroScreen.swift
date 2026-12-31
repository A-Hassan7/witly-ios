//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Value-prop intro screen shown first in onboarding: brand mark, headline, Dub with the apps around
/// it, and two CTAs ("Get started" for new users, "Sign in" for returning ones — both lead to the
/// same Supabase auth step on iOS).
struct WitlyOnboardingIntroScreen: View {
    let onGetStarted: () -> Void
    let onSignIn: () -> Void
    
    var body: some View {
        // Dub gives way first. Only then does the page scroll, so that no word or button is ever cut.
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    brand
                        .padding(.top, 24)
                        .padding(.bottom, 20)
                    
                    headline
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 20)
                    
                    WitlyWelcomeMascot()
                        .frame(maxHeight: .infinity)
                    
                    actions
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 16)
                        .padding(.bottom, 16)
                }
                .padding(.horizontal, 20)
                .frame(minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize) // swiftlint:disable:this witly_sheet_bounce
        }
        .background()
        .backgroundStyle(.compound.bgCanvasDefault)
    }
    
    private var brand: some View {
        WitlyOnboardingBrandLabel()
    }
    
    private var headline: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Be effortlessly witty.")
                .font(.compound.headingLGBold)
                .foregroundColor(.compound.textPrimary)
            Text("Replies like you — just quicker, sharper and funnier.")
                .font(.compound.bodyMD)
                .foregroundColor(.compound.textSecondary)
        }
    }
    
    private var actions: some View {
        VStack(spacing: 12) {
            Button(action: onGetStarted) {
                Text("Get started")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.compound(.primary))
            
            Button(action: onSignIn) {
                Text("Already have an account? Sign in")
            }
            .buttonStyle(.compound(.tertiary, size: .small))
        }
    }
}

/// The compact "✨ Witly" wordmark shared by the intro and auth chooser.
struct WitlyOnboardingBrandLabel: View {
    var body: some View {
        HStack(spacing: 8) {
            Text("✨")
                .font(.title2)
            Text("Witly")
                .font(.compound.headingMDBold)
                .foregroundColor(.compound.textPrimary)
        }
    }
}

struct WitlyOnboardingIntroScreen_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        WitlyOnboardingIntroScreen(onGetStarted: { }, onSignIn: { })
    }
}
