//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// A text with a number in it, such as AI credits. The number never breaks, as "−1,00" over "0" would read as another one. If it is
/// wider than the place, all of the text gets smaller until it fits. Its font comes from the modifiers around it.
///
/// Not inside a horizontal `fixedSize`: its ideal width is only that of the number.
struct WitlyNumberText: View {
    let text: String
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    /// With the sign and the commas, and with what a no-break space ties to it.
    static func numbers(in text: String) -> [String] {
        text.split { $0 == " " || $0.isNewline }.map(String.init).filter { $0.contains(where: \.isNumber) }
    }
    
    /// From this one down.
    static func sizes(from size: DynamicTypeSize) -> [DynamicTypeSize] {
        DynamicTypeSize.allCases.filter { $0 <= size }.reversed()
    }
    
    var body: some View {
        let numbers = Self.numbers(in: text)
        if numbers.isEmpty {
            Text(text)
        } else {
            ViewThatFits(in: .horizontal) {
                ForEach(Self.sizes(from: dynamicTypeSize), id: \.self) { size in
                    ZStack {
                        // Only these decide whether it fits, as the rest can go on to the next line.
                        ForEach(Array(numbers.enumerated()), id: \.offset) { _, number in
                            Text(number)
                                .fixedSize()
                                .hidden()
                        }
                        Text(text)
                            .frame(minWidth: 0, idealWidth: 0)
                    }
                    .dynamicTypeSize(size)
                }
            }
        }
    }
}
