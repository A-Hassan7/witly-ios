//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The top of Witly's sheets: close or back on the left, unless there is nothing to go back to, the title, and at most two more buttons on the right.
struct WitlySheetHeader<Trailing: View>: View {
    let title: String
    var isBack = false
    /// The room kept free for the buttons on each side.
    var titleInset: CGFloat = 56
    let onClose: (() -> Void)?
    @ViewBuilder var trailing: () -> Trailing
    
    var body: some View {
        ZStack {
            Text(title)
                .font(.compound.bodyLGSemibold)
                .foregroundStyle(.compound.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, titleInset)
            HStack(spacing: 8) {
                if let onClose {
                    WitlyRoundButton(icon: isBack ? \.chevronLeft : \.close,
                                     accessibilityLabel: isBack ? L10n.actionBack : L10n.actionClose, action: onClose)
                }
                Spacer()
                trailing()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .witlyIsTopBar()
    }
}

extension WitlySheetHeader where Trailing == EmptyView {
    init(title: String, isBack: Bool = false, onClose: @escaping () -> Void) {
        self.init(title: title, isBack: isBack, onClose: onClose) { EmptyView() }
    }
}
