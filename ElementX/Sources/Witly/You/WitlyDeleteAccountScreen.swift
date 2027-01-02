//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The pages before a deletion, and which of them shows. They only lead through the steps of `WitlyAccountDeletionScreenViewModel`, which
/// asks the server and decides what comes next: "Continue" and Back send nothing.
struct WitlyDeletionPages {
    nonisolated enum Page: Int, Comparable {
        case whatChanges
        case check
        case confirm
        
        static func < (first: Self, second: Self) -> Bool {
            first.rawValue < second.rawValue
        }
    }
    
    private var page = Page.whatChanges
    
    init(step: WitlyAccountDeletionStep, page: Page? = nil) {
        self.page = page ?? (step == .confirm ? .confirm : step == .reauthenticate ? .check : .whatChanges)
    }
    
    /// Never the last one before the user has proved who they are.
    func shown(at step: WitlyAccountDeletionStep) -> Page {
        step == .confirm ? page : min(page, .check)
    }
    
    /// From what changes to the check.
    mutating func goOn() {
        page = .check
    }
    
    /// One page back. From there the user has to prove again who they are.
    mutating func goBack(from shown: Page) {
        page = shown == .confirm ? .check : .whatChanges
    }
    
    /// The view model went on or started over.
    mutating func follow(_ step: WitlyAccountDeletionStep, hasFailed: Bool) {
        switch step {
        case .confirm:
            // Somebody who went back meanwhile stays there.
            if page == .check {
                page = .confirm
            }
        case .explain, .reauthenticate:
            // What went wrong shows with the check, which is where they start again.
            if page == .confirm {
                page = hasFailed || step == .reauthenticate ? .check : .whatChanges
            }
        case .checking, .deleting, .deleted, .unavailable, .outcomeUnknown, .deletionPending:
            break
        }
    }
}

/// Delete account, one step on each page. The steps, the words and what each button sends are those of `WitlyAccountDeletionScreen`.
struct WitlyDeleteAccountScreen: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection
    @Bindable var context: WitlyAccountDeletionScreenViewModelType.Context
    /// Without a page to go back to. The other steps have a button of their own.
    let hasCloseButton: Bool
    
    @State private var pages: WitlyDeletionPages
    @State private var direction = WitlyDeletionPageTransition.Direction()
    @AccessibilityFocusState private var focusedHeading: WitlyDeletionPages.Page?
    /// How far the dots stand above the line that the text stands on.
    @ScaledMetric(relativeTo: .body) private var dotLift: CGFloat = 3
    
    /// - Parameter page: where to start, for pictures.
    init(context: WitlyAccountDeletionScreenViewModelType.Context, hasCloseButton: Bool = false, page: WitlyDeletionPages.Page? = nil) {
        self.context = context
        self.hasCloseButton = hasCloseButton
        _pages = State(initialValue: .init(step: context.viewState.step, page: page))
    }
    
    private var step: WitlyAccountDeletionStep {
        context.viewState.step
    }
    
    /// Nil once there are no steps left to go through.
    private var page: WitlyDeletionPages.Page? {
        switch step {
        case .explain, .reauthenticate, .confirm: pages.shown(at: step)
        case .checking, .deleting, .deleted, .unavailable, .outcomeUnknown, .deletionPending: nil
        }
    }
    
    private var canGoBack: Bool {
        page.map { $0 > .whatChanges } ?? false
    }
    
    var body: some View {
        content
            .background { WitlyTokens.paper.ignoresSafeArea() }
            .navigationTitle(L10n.actionDeleteAccount)
            .navigationBarTitleDisplayMode(.inline)
            // Also stops the swipe, which would leave all pages at once.
            .navigationBarBackButtonHidden(context.viewState.mustStay || canGoBack)
            .toolbar {
                if canGoBack {
                    ToolbarItem(placement: .navigation) {
                        Button(action: goBack) { WitlyPageBackIcon() }
                            .accessibilityLabel(L10n.actionBack)
                    }
                } else if hasCloseButton, page != nil || step == .checking {
                    ToolbarItem(placement: .cancellationAction) {
                        ToolbarButton(role: .close) { context.send(viewAction: .close) }
                    }
                }
            }
            .interactiveDismissDisabled(context.viewState.mustStay)
            .onChange(of: step) {
                var next = pages
                next.follow(step, hasFailed: context.viewState.failure != nil)
                show(next)
            }
            .onChange(of: context.viewState.failure) { _, failure in
                guard page != nil, let message = failure?.message else { return }
                announce([failure == .networkUnavailable ? UntranslatedL10n.screenWitlyInboxNoSignal : nil, message])
            }
            .onChange(of: step == .deleting, initial: true) { _, isDeleting in
                guard isDeleting else { return }
                announce([UntranslatedL10n.screenWitlyAccountDeletionDeleting, UntranslatedL10n.screenWitlyAccountDeletionDeletingMessage])
            }
    }
    
    @ViewBuilder
    private var content: some View {
        if let page {
            // The swipe is around the pages, so that it is gone once the account is being deleted.
            ZStack {
                Group {
                    switch page {
                    case .whatChanges: whatChanges
                    case .check: check
                    case .confirm: confirm
                    }
                }
                .id(page)
                .transition(WitlyDeletionPageTransition(direction: direction, isMirrored: layoutDirection == .rightToLeft))
            }
            .gesture(WitlyBackSwipe(isEnabled: canGoBack, isMirrored: layoutDirection == .rightToLeft, action: goBack))
            // `WitlyPage`, below, has this itself.
            .witlyMakesRoomForConnectionNotice(on: WitlyTokens.paper)
        } else if step == .deleting {
            deleting
                .witlyMakesRoomForConnectionNotice(on: WitlyTokens.paper)
        } else {
            WitlyPage(title: L10n.actionDeleteAccount) { otherStep }
        }
    }
    
    @ViewBuilder
    private var otherStep: some View {
        switch step {
        case .checking:
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 200)
                .accessibilityLabel(L10n.commonLoading)
        case .deleted:
            WitlyPageHero(title: UntranslatedL10n.screenWitlyAccountDeletionDeletedTitle) {
                WitlyMascotView(.rest, size: 88)
            } action: {
                WitlyMainButton(title: UntranslatedL10n.screenWitlyAccountDeletionDeletedButton) { context.send(viewAction: .finish) }
            }
        case .unavailable:
            failure
            close
        case .outcomeUnknown:
            WitlyPageHero(title: UntranslatedL10n.screenWitlyAccountDeletionOutcomeUnknownTitle,
                          message: UntranslatedL10n.screenWitlyAccountDeletionOutcomeUnknownMessage) { WitlyPageHeroIcon(icon: \.info) }
            failure
            close
        case .deletionPending:
            WitlyPageHero(title: UntranslatedL10n.screenWitlyAccountDeletionPendingTitle,
                          message: UntranslatedL10n.screenWitlyAccountDeletionPendingMessage) { WitlyPageHeroIcon(icon: \.time) }
            failure
            close
        case .explain, .reauthenticate, .confirm, .deleting:
            EmptyView()
        }
    }
    
    private var close: some View {
        WitlyQuietButton(title: L10n.actionClose) { context.send(viewAction: .close) }
    }
    
    @ViewBuilder
    private var failure: some View {
        if let message = context.viewState.failure?.message {
            Text(message)
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.danger)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
        }
    }
    
    // MARK: - From page to page
    
    /// Nothing is deleted, and what was typed goes.
    private func goBack() {
        guard let page else { return }
        context.secret = ""
        context.confirmation = ""
        var next = pages
        next.goBack(from: page)
        show(next)
    }
    
    private func show(_ next: WitlyDeletionPages) {
        direction.isBack = next.shown(at: step) < pages.shown(at: step)
        WitlyTokens.Motion.play(.snappy(duration: 0.35)) { pages = next }
    }
    
    /// Each on a line of its own, for a pause between them. Said even while VoiceOver moves to another heading.
    private func announce(_ texts: [String?]) {
        var text = AttributedString(texts.compactMap(\.self).joined(separator: "\n"))
        text.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(text).post()
    }
    
    // MARK: - What changes
    
    private var whatChanges: some View {
        stepPage(.whatChanges) {
            heading(UntranslatedL10n.screenWitlyAccountDeletionWarningTitle, of: .whatChanges)
                .padding(.bottom, 6)
            ForEach([UntranslatedL10n.screenWitlyAccountDeletionWarningChats,
                     UntranslatedL10n.screenWitlyAccountDeletionWarningApps,
                     UntranslatedL10n.screenWitlyAccountDeletionWarningKnows,
                     UntranslatedL10n.screenWitlyAccountDeletionWarningCreations,
                     UntranslatedL10n.screenWitlyAccountDeletionWarningCredits], id: \.self) { point in
                HStack(alignment: .firstTextBaseline, spacing: 11) {
                    Circle()
                        .fill(WitlyTokens.muted)
                        .frame(width: 6, height: 6)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + dotLift }
                        .accessibilityHidden(true)
                    Text(point)
                }
                .padding(.vertical, 7)
            }
            WitlyTokens.edge
                .frame(height: 1)
                .padding(.vertical, 12)
            Text(UntranslatedL10n.screenWitlyAccountDeletionWarningAccounts)
                .fontWeight(.medium)
            Text(UntranslatedL10n.screenWitlyAccountDeletionWarningNote)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
                .padding(.top, 14)
        } button: {
            WitlyMainButton(title: L10n.actionContinue) {
                var next = pages
                next.goOn()
                show(next)
            }
        }
    }
    
    // MARK: - Step 1
    
    private var check: some View {
        stepPage(.check) {
            stepHeading(UntranslatedL10n.screenWitlyAccountDeletionStepOne, title: UntranslatedL10n.screenWitlyAccountDeletionVerifyHeader,
                        message: UntranslatedL10n.screenWitlyAccountDeletionVerifyMessage, of: .check)
            if step == .reauthenticate {
                methods
            }
            problem
        } button: {
            if step == .reauthenticate {
                methodButton
            } else {
                WitlyMainButton(title: UntranslatedL10n.screenWitlyAccountDeletionVerifyButton) { context.send(viewAction: .begin) }
                    .disabled(context.viewState.isWorking)
            }
        }
    }
    
    @ViewBuilder
    private var methods: some View {
        if context.viewState.methods.count > 1 {
            WitlyBoardGroup(hasIcons: false) {
                ForEach(context.viewState.methods, id: \.self) { method in
                    WitlyChoiceRow(title: method.title, isSelected: context.viewState.selectedMethod == method) {
                        context.send(viewAction: .selectMethod(method))
                    }
                }
            }
            .padding(.top, 18)
        }
        if case .password? = context.viewState.selectedMethod {
            SecureField(UntranslatedL10n.screenWitlyAccountDeletionPassword, text: $context.secret, prompt: Text(verbatim: ""))
                .modifier(FieldLook(hint: UntranslatedL10n.screenWitlyAccountDeletionPassword, isEmpty: context.secret.isEmpty))
        } else if context.viewState.selectedMethod?.isCode == true, context.viewState.isCodeSent {
            TextField(UntranslatedL10n.screenWitlyAccountDeletionCode, text: $context.secret, prompt: Text(verbatim: ""))
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .modifier(FieldLook(hint: UntranslatedL10n.screenWitlyAccountDeletionCode, isEmpty: context.secret.isEmpty))
        }
    }
    
    /// Nothing until one of several methods is chosen.
    @ViewBuilder
    private var methodButton: some View {
        if let method = context.viewState.selectedMethod {
            if case .apple = method {
                appleButton(method.title)
            } else if method.isOAuth {
                WitlyMainButton(title: method.title) { context.send(viewAction: .submitReauthentication) }
                    .disabled(context.viewState.isWorking)
            } else if method.isCode, !context.viewState.isCodeSent {
                WitlyMainButton(title: UntranslatedL10n.screenWitlyAccountDeletionSendCode) { context.send(viewAction: .sendCode) }
                    .disabled(context.viewState.isWorking)
            } else {
                WitlyMainButton(title: UntranslatedL10n.screenWitlyAccountDeletionVerify) { context.send(viewAction: .submitReauthentication) }
                    .disabled(context.secret.isEmpty || context.viewState.isWorking)
            }
        }
    }
    
    /// Apple's own look: black on light, white on dark.
    private func appleButton(_ title: String) -> some View {
        WitlySteadyButton { context.send(viewAction: .submitReauthentication) } label: {
            Text(title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(colorScheme == .dark ? .black : .white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(colorScheme == .dark ? Color.white : .black, in: .capsule)
        }
        .buttonStyle(.plain)
        .opacity(context.viewState.isWorking ? 0.5 : 1)
        .disabled(context.viewState.isWorking)
    }
    
    /// Why it didn't work, below the text.
    @ViewBuilder
    private var problem: some View {
        if let failure = context.viewState.failure, let message = failure.message {
            VStack(alignment: .leading, spacing: 8) {
                if failure == .networkUnavailable {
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
    
    // MARK: - Step 2
    
    private var confirm: some View {
        stepPage(.confirm) {
            stepHeading(UntranslatedL10n.screenWitlyAccountDeletionStepTwo, title: UntranslatedL10n.screenWitlyAccountDeletionConfirmHeader,
                        message: UntranslatedL10n.screenWitlyAccountDeletionConfirmMessage, of: .confirm)
            WitlyPageField(hint: UntranslatedL10n.screenWitlyAccountDeletionConfirmPlaceholder, text: $context.confirmation, minHeight: 52)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.confirmationField)
                .padding(.top, 18)
        } button: {
            WitlySteadyButton(UntranslatedL10n.screenWitlyAccountDeletionDeleteButton, role: .destructive) {
                context.send(viewAction: .submitDeletion)
            }
            .buttonStyle(WitlyMainButtonStyle(isDestructive: true))
            .disabled(!context.viewState.canSubmitDeletion)
            .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.deleteButton)
        }
    }
    
    // MARK: - Being deleted
    
    private var deleting: some View {
        ScrollView {
            VStack(spacing: 10) {
                ProgressView()
                    .controlSize(.large)
                    .accessibilityHidden(true)
                Text(UntranslatedL10n.screenWitlyAccountDeletionDeleting)
                    .font(WitlyTokens.Fonts.message)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(UntranslatedL10n.screenWitlyAccountDeletionDeletingMessage)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
            }
            .multilineTextAlignment(.center)
            .padding(21)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
    }
    
    // MARK: - Parts
    
    /// A page with its button and "Cancel" at the bottom, above the keyboard too.
    private func stepPage(_ page: WitlyDeletionPages.Page, @ViewBuilder content: () -> some View, @ViewBuilder button: () -> some View) -> some View {
        WitlyFormScrollView {
            VStack(alignment: .leading, spacing: 0, content: content)
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 21)
                .padding(.vertical, 23)
                .witlySteadyButtons()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 4) {
                button()
                WitlyTextButton(title: L10n.actionCancel) { context.send(viewAction: .close) }
            }
            // A swipe from the edge can start on them, and lift over them.
            .witlySteadyButtons()
            .witlyIsFoot()
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 4)
            .background { WitlyTokens.paper.ignoresSafeArea(edges: .bottom) }
            .overlay(alignment: .top) { WitlyTokens.edge.frame(height: 1) }
        }
        .background { WitlyTokens.paper.ignoresSafeArea() }
        .accessibilityAction(.escape) {
            if page > .whatChanges {
                goBack()
            } else {
                context.send(viewAction: .close)
            }
        }
        .task {
            // VoiceOver finds the heading only once the page stands still.
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            focusedHeading = page
        }
    }
    
    private func heading(_ title: String, of page: WitlyDeletionPages.Page) -> some View {
        Text(title)
            .font(WitlyTokens.Fonts.message)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($focusedHeading, equals: page)
    }
    
    @ViewBuilder
    private func stepHeading(_ step: String, title: String, message: String, of page: WitlyDeletionPages.Page) -> some View {
        Text(step)
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(WitlyTokens.muted)
            .padding(.bottom, 10)
        heading(title, of: page)
            .padding(.bottom, 13)
        Text(message)
    }
    
    /// The hint is a text of its own, as a field's own is too faint, and fainter still while the field is disabled.
    private struct FieldLook: ViewModifier {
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
}

/// A swipe from the edge of the screen, which does what the Back button does. The system's own would leave all pages at once.
private struct WitlyBackSwipe: UIGestureRecognizerRepresentable {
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
/// them may be left on its own while the account is deleted. With Reduce Motion the system fades instead.
private struct WitlyDeletionPageTransition: Transition {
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
