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
        Button(action: action) {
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
    /// Covers a screen with its title while the lock isn't open, also in the app switcher. Every screen behind the lock has this.
    func witlyKnowsPrivacy(_ lock: WitlyKnowsLock) -> some View {
        modifier(WitlyKnowsPrivacyModifier(lock: lock))
    }
}

private struct WitlyKnowsPrivacyModifier: ViewModifier {
    let lock: WitlyKnowsLock
    
    func body(content: Content) -> some View {
        content
            .accessibilityHidden(lock.isCovered)
            .overlay {
                if lock.isCovered {
                    CompoundIcon(\.lock, size: .custom(40), relativeTo: .compound.headingLG)
                        .foregroundStyle(.compound.iconTertiary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.compound.bgSubtleSecondaryLevel0)
                        .ignoresSafeArea()
                        .accessibilityHidden(true)
                }
            }
            .toolbarVisibility(lock.isCovered ? .hidden : .automatic, for: .navigationBar)
            .onAppear(perform: lock.screenAppeared)
            .onDisappear(perform: lock.screenDisappeared)
    }
}

/// Shown when there is neither an iPhone passcode nor a Witly PIN to check.
struct WitlyKnowsSetPINScreen: View {
    let onSet: () -> Void
    let onCancel: () -> Void
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                CompoundIcon(\.lock, size: .custom(40), relativeTo: .compound.headingLG)
                    .foregroundStyle(WitlyBrand.colorScheme.accentText)
                    .accessibilityHidden(true)
                VStack(spacing: 8) {
                    Text(UntranslatedL10n.screenWitlyKnowsSetPinTitle)
                        .font(.compound.headingMDBold)
                        .foregroundStyle(.compound.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(UntranslatedL10n.screenWitlyKnowsSetPinMessage)
                        .font(.compound.bodyLG)
                        .foregroundStyle(.compound.textSecondary)
                }
                .multilineTextAlignment(.center)
                VStack(spacing: 16) {
                    WitlyPrimaryButton(title: UntranslatedL10n.screenWitlyKnowsSetPinAction, action: onSet)
                    Button(L10n.actionNotNow, action: onCancel)
                        .font(.compound.bodyLGSemibold)
                        .foregroundStyle(WitlyBrand.colorScheme.accentText)
                }
            }
            .padding(24)
            .padding(.top, 24)
        }
        .background(Color.compound.bgCanvasDefault)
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
    /// Grows with the text, as the pictures of chats do.
    @ScaledMetric private var size: CGFloat
    
    init(size: CGFloat = 40) {
        _size = ScaledMetric(wrappedValue: size)
    }
    
    var body: some View {
        Text(L10n.commonYou)
            .font(.system(size: size * 0.35, weight: .bold))
            .foregroundStyle(WitlyBrand.colorScheme.onAccent)
            .frame(width: size, height: size)
            .background(WitlyBrand.colorScheme.accent, in: Circle())
            .accessibilityHidden(true)
    }
}

/// Someone with a card, or a group. A tap opens it.
struct WitlyKnowsSubjectRow<Avatar: View>: View {
    let title: String
    let subtitle: String
    var subtitleLineLimit: Int? = 2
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
                            .lineLimit(subtitleLineLimit)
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
                             subtitle: entry.chat.isGroup ? UntranslatedL10n.screenWitlyKnowsGroupOf(entry.chat.peopleCount) : entry.firstLine,
                             action: action) {
            RoomAvatarImage(avatar: entry.chat.avatar, avatarSize: .custom(40), mediaProvider: mediaProvider)
                .accessibilityHidden(true)
        }
    }
}

/// One line of a card, with a mark when Witly only guessed it and when it is new.
struct WitlyKnowsLineRow<Details: View>: View {
    let line: WitlyKnowsLine
    var isNew = false
    /// Nil when there is nothing to do with it.
    var onTap: (() -> Void)?
    /// Shown under the line.
    @ViewBuilder let details: Details
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        ListRow(kind: .custom {
            VStack(alignment: .leading, spacing: 8) {
                if let onTap {
                    Button(action: onTap) { content }
                        .buttonStyle(.plain)
                } else {
                    content
                }
                details
            }
            .padding(ListRowPadding.insets)
            .witlyKnowsNewTint(isNew)
        })
    }
    
    private var content: some View {
        layout {
            Text(line.text)
                .font(.compound.bodyLG)
                .foregroundStyle(.compound.textPrimary)
                .multilineTextAlignment(.leading)
            if line.isGuess {
                guessMark
            }
            if isNew {
                WitlyKnowsNewMark()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle().inset(by: -8))
        .accessibilityElement(children: .combine)
    }
    
    /// With large text the mark goes under the line.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
    }
    
    private var guessMark: some View {
        Text(UntranslatedL10n.screenWitlyKnowsGuess)
            .font(.compound.bodySMSemibold)
            .foregroundStyle(WitlyBrand.colorScheme.accentText)
            .padding(.horizontal, 8)
            .padding(.vertical, 1)
            .overlay { Capsule().strokeBorder(WitlyBrand.colorScheme.accentText, style: .init(lineWidth: 1.5, dash: [4, 3])) }
            .fixedSize()
    }
}

/// "See all 41", "Show all 23" and "Show fewer".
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
