//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

// MARK: - Ways in

enum WitlyKnowsA11yIdentifiers {
    static let settingsRow = "witly-settings-knows"
    static let chatInfoRow = "witly-chat_info-knows"
    static let infoButton = "witly-knows-info"
    static let unlock = "witly-knows-unlock"
    static let list = "witly-knows-list"
    static let offListRow = "witly-knows-off_row"
    static let listTryAgain = "witly-knows-list_try_again"
    static let forgetChat = "witly-knows-forget_chat"
    static let turnOff = "witly-knows-turn_off"
    static let turnOn = "witly-knows-turn_on"
    static let panelSwitch = "witly-panel-witly_switch"
    static let chatInfoSwitch = "witly-chat_info-witly_switch"
    static let offNote = "witly-chat-off_note"
    static let turnOnTryAgain = "witly-turn_on-try_again"
    static let turnOnClose = "witly-turn_on-close"
}

/// The row in Settings and in a chat's info. It shows nothing from behind the lock.
struct WitlyKnowsRow: View {
    /// Whether to show the dot. Asked every time the row appears, so that it goes once the user has looked.
    var hasNews: (() async -> Bool)?
    let action: () -> Void
    
    @State private var isNew = false
    
    var body: some View {
        ListRow(label: .default(title: UntranslatedL10n.screenWitlyKnowsTitle, systemIcon: .sparkles),
                details: .icon(HStack(spacing: 10) {
                    if isNew {
                        WitlyKnowsNewDot()
                    }
                    CompoundIcon(\.lock, size: .small, relativeTo: .compound.bodyLG)
                        .foregroundStyle(.compound.iconTertiary)
                        .accessibilityHidden(true)
                }),
                kind: .navigationLink(action: action))
            .task { isNew = await hasNews?() ?? false }
    }
}

/// The quiet way in beside Witly's replies and answers.
struct WitlyKnowsInfoButton: View {
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(action: action) {
            CompoundIcon(\.info)
                .foregroundStyle(.compound.iconSecondary)
                .contentShape(Rectangle().inset(by: -10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyKnowsWhyTheseReplies)
        .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.infoButton)
    }
}

// MARK: - Privacy

extension View {
    /// Puts the cover in place of a screen while the lock isn't open, also in the app switcher. Every screen behind the lock has this.
    ///
    /// Everything it is applied to is taken away then, and not only hidden: the rows of a `List` or a `Form` stay in the accessibility
    /// tree under `accessibilityHidden`. So it goes right after what the screen shows. After it goes what has to stay: the buttons of
    /// the bar, sheets, questions, tasks, and the state of the screen in the view around it. What a sheet shows needs this too, and a
    /// question must close with the lock.
    ///
    /// The navigation bar stays above the cover, with its Back or ×. So give the title here and not in a `navigationTitle`, to be hidden
    /// with the rest. Nothing else in the bar may say what is behind the lock.
    /// - Parameters:
    ///   - title: The same for every person and chat. Holding Back lists the titles of the pages below, and those of pages that aren't on
    ///     the screen may stay when the lock closes. On an iPad the app switcher shows one too.
    ///   - privateTitle: Shown in the bar in place of `title`, for one that is about somebody. Nothing but the open page ever has it.
    ///   - isFirstPage: Whether it is the first page of a sheet, with nothing to go back to.
    ///   - onClose: For a sheet without a navigation bar, to have a × above the cover too.
    func witlyKnowsPrivacy(_ lock: WitlyKnowsLock, title: String? = nil, privateTitle: String? = nil, isFirstPage: Bool = false,
                           onClose: (() -> Void)? = nil) -> some View {
        modifier(WitlyKnowsPrivacyModifier(lock: lock, title: title, privateTitle: privateTitle, isFirstPage: isFirstPage, onClose: onClose))
    }
}

private struct WitlyKnowsPrivacyModifier: ViewModifier {
    let lock: WitlyKnowsLock
    let title: String?
    let privateTitle: String?
    let isFirstPage: Bool
    let onClose: (() -> Void)?
    
    /// Stays a moment longer than the lock is closed, for the padlock to open.
    @State private var isLockShown: Bool
    /// The window of this screen, while another one of the app may be in front. Only changes count: a preview has no window.
    @State private var isWindowInactive = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    init(lock: WitlyKnowsLock, title: String?, privateTitle: String?, isFirstPage: Bool, onClose: (() -> Void)?) {
        self.lock = lock
        self.title = title
        self.privateTitle = privateTitle
        self.isFirstPage = isFirstPage
        self.onClose = onClose
        _isLockShown = State(initialValue: !lock.isOpen)
    }
    
    /// Nothing behind the lock may show.
    private var isClosed: Bool {
        lock.isCovered || isWindowInactive
    }
    
    /// Goes up at once, whatever the animation is doing: the app switcher takes its picture right away.
    private var isCovered: Bool {
        isClosed || isLockShown
    }
    
    private var pose: WitlyKnowsPadlock.Pose {
        if lock.isOpen {
            isLockShown ? .open : .resting
        } else {
            lock.isChecking ? .looking : .resting
        }
    }
    
    func body(content: Content) -> some View {
        ZStack {
            if isCovered {
                WitlyKnowsLockCover(pose: pose, canUnlock: lock.canAskAgain, onUnlock: { Task { await lock.askAgain() } }, onClose: onClose)
                    .transition(.asymmetric(insertion: .identity, removal: .opacity))
                    // It fades over the page, which is there at once.
                    .zIndex(1)
            } else {
                content
                    .transition(.identity)
            }
        }
        .modifier(WitlyKnowsTitle(title: title, privateTitle: privateTitle, isFirstPage: isFirstPage, isClosed: isClosed, isCovered: isCovered))
        .task(id: lock.isOpen) {
            guard lock.isOpen else {
                isLockShown = true
                return
            }
            guard isLockShown else { return }
            if !reduceMotion {
                try? await Task.sleep(for: .milliseconds(600))
            }
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { isLockShown = false }
        }
        .onChange(of: scenePhase) { _, phase in
            isWindowInactive = phase != .active
            if phase == .background {
                lock.windowEnteredBackground()
            }
        }
        .onAppear(perform: lock.screenAppeared)
        .onDisappear {
            lock.screenDisappeared()
            // Another page came over it while the padlock was opening, which stopped the task. It doesn't open again on the way back.
            if lock.isOpen {
                isLockShown = false
            }
        }
    }
}

private struct WitlyKnowsTitle: ViewModifier {
    let title: String?
    let privateTitle: String?
    let isFirstPage: Bool
    let isClosed: Bool
    /// Also while the padlock opens, once the lock is open.
    let isCovered: Bool
    
    func body(content: Content) -> some View {
        if let title {
            content
                // There as soon as the lock is open, and not only once the cover is gone: a page that another one comes over before that
                // would stay without a title in the list that holding Back shows.
                .navigationTitle(isClosed ? "" : title)
                // Before iOS 26 the back button says the title of the page before, which can be a name if it isn't behind the lock.
                // On the first page of a sheet this role brings a Back of its own, which stays after "Unlock".
                .toolbarRole(isCovered && !isFirstPage ? .editor : .automatic)
                .toolbar {
                    if isCovered, !isClosed {
                        // The bar shows the title only with the page.
                        ToolbarItem(placement: .principal) {
                            Text(verbatim: "")
                                .accessibilityHidden(true)
                        }
                    } else if let privateTitle, !isCovered {
                        ToolbarItem(placement: .principal) {
                            Text(privateTitle)
                                // As the system draws a title, and the bar doesn't grow with the text.
                                .font(.compound.bodyLGSemibold)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .dynamicTypeSize(.large)
                                .accessibilityAddTraits(.isHeader)
                        }
                    }
                }
        } else {
            content
        }
    }
}

/// Shown when there is neither an iPhone passcode nor a Witly PIN to check.
struct WitlyKnowsSetPINScreen: View {
    let onSet: () -> Void
    let onCancel: () -> Void
    
    @Environment(\.witlyKnowsLook) private var look
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                if look.isNew {
                    WitlyMascotView(.lock, size: 98, isAnimated: true)
                } else {
                    WitlyKnowsPadlock(pose: .resting, size: 96)
                }
                VStack(spacing: 8) {
                    Text(UntranslatedL10n.screenWitlyKnowsSetPinTitle)
                        .font(.compound.headingMDBold)
                        .foregroundStyle(look.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(UntranslatedL10n.screenWitlyKnowsSetPinMessage)
                        .font(.compound.bodyLG)
                        .foregroundStyle(look.muted)
                }
                .multilineTextAlignment(.center)
                VStack(spacing: 16) {
                    if look.isNew {
                        WitlyMainButton(title: UntranslatedL10n.screenWitlyKnowsSetPinAction, action: onSet)
                        WitlyTextButton(title: L10n.actionNotNow, action: onCancel)
                    } else {
                        WitlyPrimaryButton(title: UntranslatedL10n.screenWitlyKnowsSetPinAction, action: onSet)
                        WitlySteadyButton(L10n.actionNotNow, action: onCancel)
                            .font(.compound.bodyLGSemibold)
                            .foregroundStyle(look.accentText)
                    }
                }
            }
            .padding(24)
            .padding(.top, 24)
            .witlySteadyButtons()
        }
        .background(look.isNew ? WitlyTokens.paper : .compound.bgCanvasDefault)
        .toolbarVisibility(.hidden, for: .navigationBar)
    }
}

// MARK: - States

/// What a screen shows until it has something: grey shapes, or why there is nothing.
struct WitlyKnowsStatusSection<Value>: View {
    let state: WitlyKnowsState<Value>
    var hasAvatars = false
    let onRetry: () -> Void
    
    var body: some View {
        switch state {
        case .loading:
            Section {
                ForEach(0..<3, id: \.self) { index in
                    ListRow(kind: .custom {
                        HStack(spacing: 12) {
                            if hasAvatars {
                                Circle()
                                    .fill(Color.compound.borderInteractiveSecondary)
                                    .frame(width: 40, height: 40)
                            }
                            WitlySkeletonLines(widths: hasAvatars ? [0.4, 0.7] : [[0.7, 0.9, 0.55][index]])
                        }
                        .padding(ListRowPadding.insets)
                    })
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.commonLoading)
        case .offline:
            WitlyKnowsNotice(title: UntranslatedL10n.screenWitlyKnowsOfflineTitle, message: UntranslatedL10n.screenWitlyKnowsOfflineMessage,
                             actionTitle: L10n.actionTryAgain, action: onRetry)
        case .failed:
            WitlyKnowsNotice(title: UntranslatedL10n.screenWitlyKnowsFailedTitle, actionTitle: L10n.actionTryAgain, action: onRetry)
        case .loaded:
            EmptyView()
        }
    }
}

/// A centred card with one message.
struct WitlyKnowsNotice: View {
    let title: String
    var message: String?
    var actionTitle: String?
    var action: (() -> Void)?
    
    var body: some View {
        Section {
            ListRow(kind: .custom {
                VStack(spacing: 12) {
                    VStack(spacing: 4) {
                        Text(title)
                            .font(.compound.bodyLGSemibold)
                            .foregroundStyle(.compound.textPrimary)
                        if let message {
                            Text(message)
                                .font(.compound.bodyMD)
                                .foregroundStyle(.compound.textSecondary)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    
                    if let actionTitle, let action {
                        WitlyPillButton(title: actionTitle, action: action)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, ListRowPadding.horizontal)
                .padding(.vertical, 20)
            })
        }
    }
}

// MARK: - Rows

struct WitlyKnowsYouAvatar: View {
    @Environment(\.witlyKnowsLook) private var look
    /// Grows with the text, as the pictures of chats do.
    @ScaledMetric private var size: CGFloat
    
    init(size: CGFloat = 40) {
        _size = ScaledMetric(wrappedValue: size)
    }
    
    var body: some View {
        Text(L10n.commonYou)
            .font(.system(size: size * 0.35, weight: .bold))
            .foregroundStyle(look.onFill)
            .frame(width: size, height: size)
            .background(look.fill, in: Circle())
            .accessibilityHidden(true)
    }
}

/// Someone with a page, or a group. A tap opens it.
struct WitlyKnowsSubjectRow<Avatar: View>: View {
    let title: String
    let subtitle: String
    let action: () -> Void
    @ViewBuilder let avatar: () -> Avatar
    
    var body: some View {
        ListRow(kind: .custom {
            Button(action: action) {
                HStack(spacing: 12) {
                    avatar()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.compound.bodyLG)
                            .foregroundStyle(.compound.textPrimary)
                        Text(subtitle)
                            .font(.compound.bodyMD)
                            .foregroundStyle(.compound.textSecondary)
                            .lineLimit(2)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ListRowAccessory.navigationLink
                }
                .padding(.horizontal, ListRowPadding.horizontal)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
        })
    }
}

struct WitlyKnowsEntryRow: View {
    let entry: WitlyKnowsEntry
    let mediaProvider: MediaProviderProtocol?
    let action: () -> Void
    
    var body: some View {
        WitlyKnowsSubjectRow(title: entry.chat.name,
                             subtitle: entry.chat.isGroup && !entry.isFailed ? UntranslatedL10n.screenWitlyKnowsGroupOf(entry.chat.peopleCount) : entry.firstLine,
                             action: action) {
            RoomAvatarImage(avatar: entry.chat.avatar, avatarSize: .custom(40), mediaProvider: mediaProvider)
                .accessibilityHidden(true)
        }
    }
}

/// One line of a topic, with a mark when Witly only guessed it and when it is new.
struct WitlyKnowsLineRow<Details: View>: View {
    let line: WitlyKnowsLine
    var isNew = false
    /// Whether the details show.
    var isOpen = false
    /// Nil when there is nothing to do with it.
    var onTap: (() -> Void)?
    /// Shown under the line.
    @ViewBuilder let details: Details
    
    @Environment(\.witlyKnowsLook) private var look
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        if look.isNew {
            row
                .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
                .padding(.vertical, ListRowPadding.vertical)
                .witlyKnowsNewTint(isNew)
        } else {
            ListRow(kind: .custom {
                row
                    .padding(ListRowPadding.insets)
                    .witlyKnowsNewTint(isNew)
            })
        }
    }
    
    private var row: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let onTap {
                Button(action: onTap) { content }
                    .buttonStyle(.plain)
            } else {
                content
            }
            details
        }
    }
    
    private var content: some View {
        Group {
            if look.isNew, dynamicTypeSize.isAccessibilitySize {
                // As in `WitlyBoardRowLayout`.
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 11) {
                        icon
                        Spacer(minLength: 0)
                        arrow
                    }
                    words
                }
            } else {
                HStack(spacing: 11) {
                    icon
                    words
                    arrow
                }
            }
        }
        .contentShape(Rectangle().inset(by: -8))
    }
    
    private var words: some View {
        WitlyKnowsLineText(line: line, isNew: isNew)
    }
    
    @ViewBuilder
    private var icon: some View {
        if look.isNew {
            WitlyKnowsRowIcon(systemImage: "ellipsis.bubble", color: look.accentText)
        }
    }
    
    @ViewBuilder
    private var arrow: some View {
        if look.isNew, onTap != nil {
            // Down, as it opens in place and leads to no other page.
            WitlyKnowsChevron(systemImage: "chevron.down")
                .rotationEffect(.degrees(isOpen ? 180 : 0))
        }
    }
}

/// The title of a line with its marks, and the line below it. Lines from before there were titles stand on their own.
struct WitlyKnowsLineText: View {
    let line: WitlyKnowsLine
    var isNew = false
    
    @Environment(\.witlyKnowsLook) private var look
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let date = line.date {
                Text(date.witlyKnowsDay)
                    .font(.compound.bodySM)
                    .foregroundStyle(look.muted)
            }
            layout {
                Text(line.headline)
                    .font(line.title == nil ? .compound.bodyLG : .compound.bodyLGSemibold)
                    .foregroundStyle(look.ink)
                    // The list otherwise cuts off a long title when the text is large.
                    .fixedSize(horizontal: false, vertical: look.isNew)
                if line.isGuess {
                    WitlyKnowsGuessMark()
                }
                if isNew {
                    WitlyKnowsNewMark()
                }
            }
            if line.title != nil {
                Text(line.text)
                    .font(.compound.bodyMD)
                    .foregroundStyle(look.muted)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
    
    /// With large text the marks go under the title.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
    }
}

/// On something that Witly worked out, and nobody said.
struct WitlyKnowsGuessMark: View {
    @Environment(\.witlyKnowsLook) private var look
    
    var body: some View {
        Text(look.guess)
            .font(look.isNew ? .compound.bodyXSSemibold : .compound.bodySMSemibold)
            .foregroundStyle(look.accentText)
            .padding(.horizontal, 8)
            .padding(.vertical, 1)
            .overlay { Capsule().strokeBorder(look.accentText, style: .init(lineWidth: look.isNew ? 1 : 1.5, dash: [4, 3])) }
            .fixedSize()
    }
}

/// "See all 41"
struct WitlyKnowsMoreRow: View {
    let title: String
    let action: () -> Void
    
    var body: some View {
        ListRow(kind: .custom {
            Button(action: action) {
                Text(title)
                    .font(.compound.bodyLGSemibold)
                    .foregroundStyle(WitlyBrand.colorScheme.accentText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(ListRowPadding.insets)
                    .contentShape(Rectangle())
            }
        })
    }
}
