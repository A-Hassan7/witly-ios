//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// What the pill becomes once it was swiped away: a small sign in the title line of each page, without a background. Nothing before that.
/// It says and opens the same as the pill, whose container on the same page has its sheets.
struct WitlyMakingSmall: View {
    nonisolated static let size: CGFloat = 44
    
    let assistant: WitlyAssistant
    /// The same as that of the pill on this page.
    let pillPlace: WitlyPillPlace
    /// On a page that never has the pill, and not only once that was swiped away.
    var isAlways = false
    
    @State private var hop: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    private var status: WitlyMakingStatus {
        assistant.making
    }
    
    var body: some View {
        if let small = isAlways ? status.sign : status.small {
            button(small)
                .scaleEffect(pillPlace.isSmallComing && !reduceMotion ? WitlyTokens.Pill.small : 1)
                .opacity(pillPlace.isSmallComing ? 0 : 1)
                // Here and not in the transition, as the bar of a chat has none.
                .onAppear {
                    withAnimation(.easeOut(duration: WitlyTokens.Pill.comes)) { pillPlace.isSmallComing = false }
                }
                .onChange(of: small.readyCount) { old, new in
                    if new > old, case .ready = small.sign {
                        jump()
                    }
                }
                .transition(WitlyPillTransition(reduceMotion: reduceMotion))
        }
    }
    
    // MARK: - Private
    
    private func button(_ small: WitlyMakingStatus.Small) -> some View {
        WitlySteadyButton { pillPlace.onOpenSmall() } label: {
            Sign(small: small, store: assistant.creations)
                .offset(y: hop)
                .frame(width: Self.size, height: Self.size)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label(of: small))
        .accessibilityActions {
            if !isAlways {
                Button(UntranslatedL10n.screenWitlyMakingShowInFull) {
                    withAnimation(.easeOut(duration: WitlyTokens.Pill.goes)) { status.showInFull() }
                }
            }
        }
        .accessibilityIdentifier("witly-making-small")
    }
    
    private func label(of small: WitlyMakingStatus.Small) -> String {
        if case .failed = small.sign {
            UntranslatedL10n.screenWitlyMakingFailedLabel
        } else if small.opens == nil {
            UntranslatedL10n.screenWitlyMakingOpenAll(small.title)
        } else {
            UntranslatedL10n.screenWitlyMakingOpen(small.title)
        }
    }
    
    /// Once, when something has just got ready.
    private func jump() {
        guard !reduceMotion else { return }
        withAnimation(.easeOut(duration: 0.14)) {
            hop = -5
        } completion: {
            withAnimation(.spring(duration: 0.3, bounce: 0.4)) { hop = 0 }
        }
    }
}

extension WitlyMakingSmall {
    /// The mascot in its ring, the picture with a dot, or an exclamation mark. Each has a shape of its own, so none needs its colour.
    struct Sign: View {
        private static let pictureSize: CGFloat = 30
        
        let small: WitlyMakingStatus.Small
        let store: WitlyCreationStore
        @Environment(\.witlyAccent) private var accent
        
        var body: some View {
            switch small.sign {
            case .making:
                WitlyMakingSign(size: WitlyMakingSign.inTitleLine, ink: accent.text)
            case .ready(let creation):
                WitlyCreationThumbnail(creation: creation, store: store, cornerRadius: 10)
                    .frame(width: Self.pictureSize, height: Self.pictureSize)
                    .overlay(alignment: .topTrailing) { dot(small.readyCount).offset(x: 4, y: -4) }
            case .failed:
                Image(systemName: "exclamationmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(WitlyTokens.danger)
                    .frame(width: Self.pictureSize, height: Self.pictureSize)
                    .background(WitlyTokens.input, in: .circle)
                    .overlay { Circle().strokeBorder(WitlyTokens.edge, lineWidth: 1) }
            }
        }
        
        /// 10 wide, and with a number as much as that needs.
        private func dot(_ count: Int) -> some View {
            Group {
                if count > 1 {
                    Text(count.formatted())
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(WitlyTokens.paper)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 15, minHeight: 15)
                } else {
                    Color.clear.frame(width: 10, height: 10)
                }
            }
            .background(accent.text, in: .capsule)
            .padding(2)
            .background(WitlyTokens.paper, in: .capsule)
        }
    }
}

// MARK: - Previews

#if DEBUG
/// Not a `TestablePreview`, as made-up data isn't in a release build. The app shows it on its pages with `WITLY_SMALL=1`.
struct WitlyMakingSmall_Previews: PreviewProvider {
    static let assistant = WitlyMadeUp.assistant(clientProxy: WitlyMadeUp.clientProxy)
    
    static var previews: some View {
        HStack(spacing: 8) {
            small([WitlyMadeUp.runningPicture])
            small([WitlyMadeUp.readyMeme])
            small([WitlyMadeUp.readyMeme, WitlyMadeUp.readyPicture])
            small([WitlyMadeUp.runningVideo, WitlyMadeUp.readyMeme])
            small([WitlyMadeUp.failedPicture])
        }
        .padding()
        .background(WitlyTokens.paper)
    }
    
    private static func small(_ creations: [WitlyCreation]) -> some View {
        let small = assistant.making.small(of: creations)
        return WitlyMakingSmall.Sign(small: small, store: assistant.creations)
    }
}
#endif
