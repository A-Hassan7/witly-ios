//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Says that something is ready while the user is elsewhere in the app. Tapping it goes there.
struct WitlyReadyToast: Equatable {
    let kind: WitlyCreationKind
    let image: UIImage
    let onTap: () -> Void
    
    var title: String {
        kind.medium == .image ? UntranslatedL10n.screenWitlyCreateReadyImage : UntranslatedL10n.screenWitlyCreateReadyVideo
    }
    
    static func == (lhs: WitlyReadyToast, rhs: WitlyReadyToast) -> Bool {
        lhs.image === rhs.image
    }
}

struct WitlyReadyToastView: View {
    let toast: WitlyReadyToast
    
    var body: some View {
        Button(action: toast.onTap) {
            HStack(spacing: 12) {
                Image(uiImage: toast.image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 0) {
                    Text(toast.title)
                        .font(.compound.bodyMDSemibold)
                        .foregroundStyle(.compound.textPrimary)
                    Text(UntranslatedL10n.screenWitlyCreateReadyAction)
                        .font(.compound.bodySM)
                        .foregroundStyle(.compound.textSecondary)
                }
            }
            .padding(.vertical, 8)
            .padding(.leading, 8)
            .padding(.trailing, 20)
            .background(Color.compound.bgCanvasDefaultLevel1, in: RoundedRectangle(cornerRadius: 18))
            .shadow(color: .black.opacity(0.16), radius: 12, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .witlyKeepsTapsOfNotice()
        .padding(.horizontal, 16)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

// MARK: - Previews

struct WitlyReadyToast_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        WitlyReadyToastView(toast: .init(kind: .video, image: .witlyPreview(.systemTeal)) { })
            .padding(24)
            .previewLayout(.sizeThatFits)
    }
}
