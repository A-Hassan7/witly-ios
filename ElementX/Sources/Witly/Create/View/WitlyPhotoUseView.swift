//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The small line under every Make button, with the details one tap away.
struct WitlyPhotoUseLine: View {
    @State private var isPresented = false
    
    var body: some View {
        WitlySteadyButton { isPresented = true } label: {
            Text("\(UntranslatedL10n.screenWitlyCreateConsent) \(Text(UntranslatedL10n.screenWitlyCreateConsentLink).fontWeight(.semibold).foregroundStyle(WitlyBrand.colorScheme.accentText))")
                .font(.compound.bodyXS)
                .foregroundStyle(.compound.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .witlyTouchArea()
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $isPresented) {
            WitlyPhotoUseView()
        }
    }
}

/// Who sees the photos and descriptions, how long they are kept and who can be in them.
struct WitlyPhotoUseView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        VStack(spacing: 0) {
            WitlySheetHeader(title: UntranslatedL10n.screenWitlyCreatePhotoUseTitle) { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    section(UntranslatedL10n.screenWitlyCreatePhotoUseWhoTitle, UntranslatedL10n.screenWitlyCreatePhotoUseWhoMessage)
                    section(UntranslatedL10n.screenWitlyCreatePhotoUseTimeTitle, UntranslatedL10n.screenWitlyCreatePhotoUseTimeMessage)
                    section(UntranslatedL10n.screenWitlyCreatePhotoUsePeopleTitle, UntranslatedL10n.screenWitlyCreatePhotoUsePeopleMessage)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color.compound.bgCanvasDefault)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
    
    private func section(_ title: String, _ message: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.compound.bodyMDSemibold)
                .foregroundStyle(.compound.textPrimary)
            Text(message)
                .font(.compound.bodyMD)
                .foregroundStyle(.compound.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Previews

struct WitlyPhotoUseView_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        WitlyPhotoUseView()
    }
}
