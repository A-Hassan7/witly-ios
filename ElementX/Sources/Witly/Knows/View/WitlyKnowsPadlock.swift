//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The lock's face. It looks around while it checks who is there, and opens when it is the user.
/// With Reduce Motion it is a still image.
struct WitlyKnowsPadlock: View {
    enum Pose {
        case resting, looking, open
    }
    
    let pose: Pose
    
    /// Where the eyes are turned to, from -1 to 1.
    @State private var gaze = Self.restingGaze
    @ScaledMetric private var size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    private static let restingGaze = CGSize(width: 0.6, height: -0.4)
    private static let looks: [CGSize] = [.init(width: -1, height: -0.2), .init(width: 1, height: -0.2),
                                          .init(width: 0.2, height: -0.9), .init(width: -0.8, height: 0.6), restingGaze]
    
    private var isOpen: Bool {
        pose == .open && !reduceMotion
    }
    
    /// Grows with the text, but leaves room for it.
    private var width: CGFloat {
        min(size, 220)
    }
    
    init(pose: Pose, size: CGFloat = 180) {
        self.pose = pose
        _size = ScaledMetric(wrappedValue: size)
    }
    
    var body: some View {
        // Drawn 120 points wide.
        ZStack {
            Shackle()
                .stroke(WitlyBrand.colorScheme.accent.opacity(0.5), style: .init(lineWidth: 9, lineCap: .round))
                // Turns around the leg that stays in.
                .rotationEffect(.degrees(isOpen ? 24 : 0), anchor: .init(x: 82 / 120, y: 56 / 120))
                .offset(y: isOpen ? -7 : 0)
            RoundedRectangle(cornerRadius: 20)
                .fill(WitlyBrand.colorScheme.accent)
                .frame(width: 76, height: 58)
                .position(x: 60, y: 81)
            eye.position(x: 47, y: 78)
            eye.position(x: 73, y: 78)
            Smile()
                .stroke(.white, style: .init(lineWidth: 3.5, lineCap: .round))
                .scaleEffect(isOpen ? 1.35 : 1, anchor: .init(x: 0.5, y: 95 / 120))
        }
        .frame(width: 120, height: 120)
        .scaleEffect(width / 120)
        .frame(width: width, height: width)
        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.45), value: isOpen)
        .accessibilityHidden(true)
        .task(id: pose == .looking && !reduceMotion) {
            guard pose == .looking, !reduceMotion else {
                gaze = Self.restingGaze
                return
            }
            var index = 0
            while !Task.isCancelled {
                withAnimation(.easeInOut(duration: 0.25)) { gaze = Self.looks[index % Self.looks.count] }
                index += 1
                try? await Task.sleep(for: .milliseconds(650))
            }
        }
    }
    
    private var eye: some View {
        Circle()
            .fill(.white)
            .frame(width: 18, height: 18)
            .overlay {
                Circle()
                    .fill(Color(white: 0.11))
                    .frame(width: 9, height: 9)
                    .offset(x: gaze.width * 4, y: gaze.height * 4)
            }
    }
    
    private nonisolated struct Shackle: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: .init(x: 38, y: 56))
                path.addLine(to: .init(x: 38, y: 40))
                path.addArc(center: .init(x: 60, y: 40), radius: 22, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                path.addLine(to: .init(x: 82, y: 56))
            }
        }
    }
    
    private nonisolated struct Smile: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: .init(x: 53, y: 95))
                path.addQuadCurve(to: .init(x: 67, y: 95), control: .init(x: 60, y: 100))
            }
        }
    }
}

/// What covers a screen while the lock isn't open.
struct WitlyKnowsLockCover: View {
    let pose: WitlyKnowsPadlock.Pose
    /// Whether the iPhone's question was cancelled or failed, and is gone.
    var canUnlock = false
    var onUnlock: () -> Void = { }
    /// For a sheet without a navigation bar.
    var onClose: (() -> Void)?
    
    /// Where the room for the words starts in the window. Nil until it is known.
    @State private var edge: CGFloat?
    @Environment(\.witlyKnowsLook) private var look
    @Environment(\.witlyChatListWidth) private var listWidth
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    private var hiddenWidth: CGFloat {
        layoutDirection == .leftToRight ? Self.hiddenWidth(listWidth: listWidth, edge: edge) : 0
    }
    
    /// How much of the page the list of chats hides. Beside the page it hides nothing, as the page starts where the list ends. On an upright
    /// iPad it can also lie over the page, and iOS tells the page nothing about that.
    static func hiddenWidth(listWidth: CGFloat, edge: CGFloat?) -> CGFloat {
        guard let edge else { return 0 }
        return max(0, listWidth - edge)
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // It scrolls only where large text needs more than there is.
            ViewThatFits(in: .vertical) {
                words
                ScrollView { words }
            }
            .frame(maxHeight: .infinity)
            WitlyKnowsUnlockButton(canUnlock: canUnlock, onUnlock: onUnlock)
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topLeading) {
            if let onClose {
                WitlyRoundButton(icon: \.close, accessibilityLabel: L10n.actionClose, action: onClose)
                    .padding(16)
            }
        }
        .padding(.leading, hiddenWidth)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: { edge = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: listWidth)
        // The colour covers everything, also what lies under the bars and, on an iPad, under the list of chats. The words stay clear of those.
        .background {
            (look.isNew ? WitlyTokens.paper : Color.compound.bgSubtleSecondaryLevel0)
                .ignoresSafeArea()
        }
    }
    
    private var words: some View {
        VStack(spacing: look.isNew ? 16 : 8) {
            if look.isNew {
                WitlyMascotView(.lock, size: 98, isAnimated: true)
            } else {
                WitlyKnowsPadlock(pose: pose)
            }
            VStack(spacing: 6) {
                Text(UntranslatedL10n.screenWitlyKnowsLockTitle)
                    .font(.compound.headingMDBold)
                    .foregroundStyle(look.ink)
                Text(UntranslatedL10n.screenWitlyKnowsLockMessage)
                    .font(.compound.bodyLG)
                    .foregroundStyle(look.muted)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}

/// "Unlock" at the bottom of the cover. Until the user can be asked again there is only its room, so that nothing moves when it comes:
/// a hidden button could still be reached.
struct WitlyKnowsUnlockButton: View {
    /// On an iPad it doesn't run across the whole page.
    static let maxWidth: CGFloat = 400
    
    let canUnlock: Bool
    let onUnlock: () -> Void
    
    @Environment(\.witlyKnowsLook) private var look
    
    var body: some View {
        Group {
            if !canUnlock {
                room
            } else if look.isNew {
                WitlyMainButton(title: L10n.commonUnlock, action: onUnlock)
                    .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.unlock)
            } else {
                WitlyPrimaryButton(title: L10n.commonUnlock, action: onUnlock)
                    .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.unlock)
            }
        }
        .frame(maxWidth: Self.maxWidth)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }
    
    /// As high as the button with any text size.
    @ViewBuilder
    private var room: some View {
        if look.isNew {
            Text(L10n.commonUnlock)
                .witlyMainButtonSize()
                .witlyKeepsPlace()
        } else {
            // One line of its text, and what the button has around it.
            Text(verbatim: " ")
                .font(.compound.bodyLGSemibold)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 50)
                .accessibilityHidden(true)
        }
    }
}

struct WitlyKnowsPadlock_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        WitlyKnowsLockCover(pose: .resting).previewDisplayName("Closed")
        WitlyKnowsLockCover(pose: .resting, canUnlock: true).previewDisplayName("Asks again")
        WitlyKnowsLockCover(pose: .open).previewDisplayName("Open")
        WitlyKnowsLockCover(pose: .resting, canUnlock: true).dynamicTypeSize(.accessibility3).previewDisplayName("Closed, large text")
    }
}
