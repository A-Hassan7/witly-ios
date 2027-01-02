//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

// What the pages of "Delete account" and "Start fresh" have in common: one step on each, the sign-in between them, and the way from page to page.

/// One step, with its buttons fixed at the bottom, above the keyboard too. VoiceOver starts at the heading. With a mascot all of it stands
/// in the middle.
struct WitlyStepPage<Content: View, Buttons: View>: View {
    /// Such as "Step 1 of 2".
    let step: String?
    let mascot: WitlyMascotState?
    let title: String
    let content: Content
    let buttons: Buttons
    /// Nil where nothing leads away.
    let onEscape: (() -> Void)?
    
    @AccessibilityFocusState private var isHeadingFocused: Bool
    
    init(step: String? = nil, mascot: WitlyMascotState? = nil, title: String, @ViewBuilder content: () -> Content, @ViewBuilder buttons: () -> Buttons, onEscape: (() -> Void)? = nil) {
        self.step = step
        self.mascot = mascot
        self.title = title
        self.content = content()
        self.buttons = buttons()
        self.onEscape = onEscape
    }
    
    var body: some View {
        WitlyFormScrollView {
            VStack(alignment: mascot == nil ? .leading : .center, spacing: 0) {
                if let mascot {
                    WitlyMascotView(mascot, size: 88, isAnimated: true)
                        .padding(.bottom, 14)
                }
                if let step {
                    Text(step)
                        .font(WitlyTokens.Fonts.heading)
                        .foregroundStyle(WitlyTokens.muted)
                        .padding(.bottom, 10)
                }
                Text(title)
                    .font(WitlyTokens.Fonts.message)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isHeadingFocused)
                    .padding(.bottom, 10) // 8 to be seen, as the lines have some room of their own.
                content
            }
            .font(WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.ink)
            .multilineTextAlignment(mascot == nil ? .leading : .center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: mascot == nil ? .leading : .center)
            .padding(.horizontal, 21)
            .padding(.vertical, 23)
            .witlySteadyButtons()
        }
        .defaultScrollAnchor(mascot == nil ? .top : .center, for: .alignment)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if Buttons.self != EmptyView.self {
                VStack(spacing: 4) { buttons }
                    // A swipe from the edge can start on them, and lift over them.
                    .witlySteadyButtons()
                    .witlyIsFoot()
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 4)
                    .background { WitlyTokens.paper.ignoresSafeArea(edges: .bottom) }
                    .overlay(alignment: .top) { WitlyTokens.edge.frame(height: 1) }
            }
        }
        .background { WitlyTokens.paper.ignoresSafeArea() }
        .accessibilityAction(.escape) { onEscape?() }
        .task {
            // VoiceOver finds the heading only once the page stands still.
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            isHeadingFocused = true
        }
    }
}

/// One of the things that go or stay.
struct WitlyStepPoint: View {
    let text: String
    
    /// How far the dot stands above the line that the text stands on.
    @ScaledMetric(relativeTo: .body) private var dotLift: CGFloat = 3
    
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 11) {
            Circle()
                .fill(WitlyTokens.muted)
                .frame(width: 6, height: 6)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] + dotLift }
                .accessibilityHidden(true)
            Text(text)
        }
        .padding(.vertical, 7)
    }
}

/// Why it didn't work, below the text.
struct WitlyStepProblem: View {
    let message: String
    var hasNoSignal = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if hasNoSignal {
                HStack(spacing: 9) {
                    WitlyMascotView(.off, size: 36)
                    Text(UntranslatedL10n.screenWitlyInboxNoSignal)
                        .font(WitlyTokens.Fonts.note.bold())
                        .foregroundStyle(WitlyTokens.ink)
                }
            }
            Text(message)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.notice))
        .padding(.top, 18)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Signing in again

/// The ways in which the account can sign in again, and how far that is.
struct WitlySignInChoice: Equatable {
    var methods = [WitlyReauthMethod]()
    var selectedMethod: WitlyReauthMethod?
    var isCodeSent = false
    var isWorking = false
}

/// The methods, if there are several, and the field for a password or a code.
struct WitlySignInMethods: View {
    let signIn: WitlySignInChoice
    @Binding var secret: String
    let onSelect: (WitlyReauthMethod) -> Void
    
    var body: some View {
        if signIn.methods.count > 1 {
            WitlyBoardGroup(hasIcons: false) {
                ForEach(signIn.methods, id: \.self) { method in
                    WitlyChoiceRow(title: method.title, isSelected: signIn.selectedMethod == method) { onSelect(method) }
                }
            }
            .padding(.top, 18)
        }
        if case .password? = signIn.selectedMethod {
            SecureField(UntranslatedL10n.screenWitlyAccountDeletionPassword, text: $secret, prompt: Text(verbatim: ""))
                .modifier(WitlySignInFieldLook(hint: UntranslatedL10n.screenWitlyAccountDeletionPassword, isEmpty: secret.isEmpty))
        } else if signIn.selectedMethod?.isCode == true, signIn.isCodeSent {
            TextField(UntranslatedL10n.screenWitlyAccountDeletionCode, text: $secret, prompt: Text(verbatim: ""))
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .modifier(WitlySignInFieldLook(hint: UntranslatedL10n.screenWitlyAccountDeletionCode, isEmpty: secret.isEmpty))
        }
    }
}

/// Nothing until one of several methods is chosen.
struct WitlySignInButton: View {
    let signIn: WitlySignInChoice
    let hasSecret: Bool
    let onSendCode: () -> Void
    let onSignIn: () -> Void
    
    @Environment(\.colorScheme) private var colorScheme
    
    var body: some View {
        if let method = signIn.selectedMethod {
            if case .apple = method {
                appleButton(method.title)
            } else if method.isOAuth {
                WitlyMainButton(title: method.title, action: onSignIn)
                    .disabled(signIn.isWorking)
            } else if method.isCode, !signIn.isCodeSent {
                WitlyMainButton(title: UntranslatedL10n.screenWitlyAccountDeletionSendCode, action: onSendCode)
                    .disabled(signIn.isWorking)
            } else {
                WitlyMainButton(title: UntranslatedL10n.screenWitlyAccountDeletionVerify, action: onSignIn)
                    .disabled(!hasSecret || signIn.isWorking)
            }
        }
    }
    
    /// Apple's own look: black on light, white on dark.
    private func appleButton(_ title: String) -> some View {
        WitlySteadyButton(action: onSignIn) {
            Text(title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(colorScheme == .dark ? .black : .white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(colorScheme == .dark ? Color.white : .black, in: .capsule)
        }
        .buttonStyle(.plain)
        .opacity(signIn.isWorking ? 0.5 : 1)
        .disabled(signIn.isWorking)
    }
}

/// The hint is a text of its own, as a field's own is too faint, and fainter still while the field is disabled.
private struct WitlySignInFieldLook: ViewModifier {
    let hint: String
    let isEmpty: Bool
    
    func body(content: Content) -> some View {
        content
            .foregroundStyle(WitlyTokens.ink)
            .accessibilityLabel(hint)
            .background(alignment: .leading) {
                if isEmpty {
                    Text(hint)
                        .foregroundStyle(WitlyTokens.muted)
                        .accessibilityHidden(true)
                }
            }
            .font(WitlyTokens.Fonts.body)
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .frame(minHeight: 52)
            .background(WitlyTokens.field, in: .rect(cornerRadius: WitlyTokens.Radius.textBox))
            .padding(.top, 18)
    }
}

// MARK: - From page to page

/// A swipe from the edge of the screen, which does what the Back button does. The system's own would leave all pages at once.
struct WitlyBackSwipe: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let isMirrored: Bool
    let action: () -> Void
    
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        .init()
    }
    
    func makeUIGestureRecognizer(context: Context) -> UIScreenEdgePanGestureRecognizer {
        let recognizer = UIScreenEdgePanGestureRecognizer()
        recognizer.delegate = context.coordinator
        update(recognizer)
        return recognizer
    }
    
    func updateUIGestureRecognizer(_ recognizer: UIScreenEdgePanGestureRecognizer, context: Context) {
        update(recognizer)
    }
    
    func handleUIGestureRecognizerAction(_ recognizer: UIScreenEdgePanGestureRecognizer, context: Context) {
        guard recognizer.state == .ended, let view = recognizer.view else { return }
        let way: CGFloat = isMirrored ? -1 : 1
        if Self.leadsBack(distance: recognizer.translation(in: view).x * way, speed: recognizer.velocity(in: view).x * way, width: view.bounds.width) {
            action()
        }
    }
    
    /// Far enough or fast enough. A finger that turns around at the end stays on the page.
    static func leadsBack(distance: CGFloat, speed: CGFloat, width: CGFloat) -> Bool {
        speed > -100 && (distance > width / 3 || (distance > 20 && speed > 500))
    }
    
    private func update(_ recognizer: UIScreenEdgePanGestureRecognizer) {
        recognizer.isEnabled = isEnabled
        recognizer.edges = isMirrored ? .right : .left
    }
    
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// The page scrolls only once it is certain that this is no way back.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}

/// The next page comes from the side as when a page is pushed, and goes back there. The pages are one screen for the system, as none of
/// them may be left on its own while the account is deleted or starts fresh. With Reduce Motion the system fades instead.
struct WitlyStepPageTransition: Transition {
    /// Asked at the moment that a page comes or goes, as the one that goes was made before the way was known.
    final class Direction {
        var isBack = false
    }
    
    let direction: Direction
    let isMirrored: Bool
    
    func body(content: Content, phase: TransitionPhase) -> some View {
        let side: CGFloat = switch phase {
        case .willAppear: direction.isBack ? -1 : 1
        case .identity: 0
        case .didDisappear: direction.isBack ? 1 : -1
        }
        let offset = isMirrored ? -side : side
        return content.visualEffect { view, geometry in
            view.offset(x: offset * geometry.size.width)
        }
    }
}
