//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

extension UserIndicator {
    /// After a message, its caption or a block of code was copied. Copying again starts its time anew.
    static var witlyCopied: UserIndicator {
        .init(id: "io.element.elementx.witly.copied", type: .toast, title: UntranslatedL10n.screenWitlyAskCopied, icon: \.check, witlyStay: WitlyTokens.Stay.shortMessage)
    }
}
