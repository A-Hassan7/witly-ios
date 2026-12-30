//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

extension WitlyRedesign {
    /// What Witly knows in the new look. Off in the normal app. A debug build can be started with `WITLY_KNOWS=1`.
    static let showsKnows = isOn("WITLY_KNOWS")
}

extension EnvironmentValues {
    @Entry var witlyShowsNewKnows = WitlyRedesign.showsKnows
    /// Whether the lock's cover, which has a mascot that moves, is over the screen.
    @Entry var witlyKnowsIsCovered = false
    /// How wide the list of chats beside or over this page is on an iPad. 0 while it is closed, and where there is none.
    @Entry var witlyChatListWidth: CGFloat = 0
    
    var witlyKnowsLook: WitlyKnowsLook {
        .init(isNew: witlyShowsNewKnows, accent: witlyAccent)
    }
}

/// The colours and words of What Witly knows: today's, or those of the redesign. The screens do the same in both.
/// Today's go with the switch, once the redesign is in.
struct WitlyKnowsLook: Equatable {
    var isNew = false
    var accent = WitlyAccent.coral
    
    // MARK: - Colours
    
    var ink: Color {
        isNew ? WitlyTokens.ink : .compound.textPrimary
    }
    
    var muted: Color {
        isNew ? WitlyTokens.muted : .compound.textSecondary
    }
    
    var danger: Color {
        isNew ? WitlyTokens.danger : .compound.textCriticalPrimary
    }
    
    /// Text and icons in the accent.
    var accentText: Color {
        isNew ? accent.text : WitlyBrand.colorScheme.accentText
    }
    
    var tint: Color {
        isNew ? accent.tint : WitlyBrand.colorScheme.accentTint
    }
    
    var fill: Color {
        isNew ? accent.fill : WitlyBrand.colorScheme.accent
    }
    
    var onFill: Color {
        isNew ? accent.onFill : WitlyBrand.colorScheme.onAccent
    }
    
    /// A box on a page.
    var box: Color {
        isNew ? WitlyTokens.input : .compound.bgCanvasDefaultLevel1
    }
    
    /// Something grey in a box: the place of a picture, or a message that is quoted.
    var quiet: Color {
        isNew ? WitlyTokens.field : .compound.bgSubtlePrimary
    }
    
    /// The dots of what happened.
    var timeline: Color {
        isNew ? WitlyTokens.Knows.jade : .compound.iconSuccessPrimary
    }
    
    /// The line between those dots.
    var timelineLine: Color {
        isNew ? WitlyTokens.muted : .compound.borderInteractiveSecondary
    }
    
    // MARK: - Words
    
    var guess: String {
        isNew ? UntranslatedL10n.screenWitlyKnowsPageGuess : UntranslatedL10n.screenWitlyKnowsGuess
    }
    
    /// "Describe Priya". Without a name, or on the user's own page, both looks say the same.
    func describeTitle(for chat: WitlyKnowsChat?) -> String {
        guard let chat else { return UntranslatedL10n.screenWitlyKnowsDescribeYourself }
        return isNew && !chat.name.isEmpty ? UntranslatedL10n.screenWitlyKnowsDescribePerson(chat.name) : chat.describeTitle
    }
    
    func title(of kind: WitlyKnowsTopic.Kind, for chat: WitlyKnowsChat?) -> String {
        guard isNew else { return kind.title(for: chat) }
        return switch kind {
        case .people where chat != nil: UntranslatedL10n.screenWitlyKnowsPageTopicPeople
        case .happened: chat == nil ? UntranslatedL10n.screenWitlyKnowsPageTopicNow : UntranslatedL10n.screenWitlyKnowsPageTopicHappened
        default: kind.title(for: chat)
        }
    }
    
    /// "Close friend · WhatsApp". With large text each part has a line of its own, and there is no dot at the end of one.
    func subtitle(_ text: String, at size: DynamicTypeSize) -> String {
        isNew && size.isAccessibilitySize ? text.replacingOccurrences(of: " · ", with: "\n") : text
    }
    
    /// How many lines a preview gets. With large text it is never cut.
    func lineLimit(_ limit: Int, at size: DynamicTypeSize) -> Int? {
        isNew && size.isAccessibilitySize ? nil : limit
    }
    
    func text(of message: WitlyKnowsCardModel.Message) -> String {
        isNew && message == .saved ? UntranslatedL10n.screenWitlyKnowsPageSaved : message.text
    }
    
    /// Under the box for the user's own words, in the new look only: how much fits, and what the words are for.
    func footer(for editor: WitlyKnowsEditor) -> String {
        if editor.isOff {
            return UntranslatedL10n.screenWitlyKnowsPageFooterOff
        }
        return editor.note.kind == .aboutMe ? UntranslatedL10n.screenWitlyKnowsPageFooterYou : UntranslatedL10n.screenWitlyKnowsPageFooterChat
    }
    
    /// Why there is no draft, in the new look only. That Witly is off already stands under the box.
    func problemToShow(in editor: WitlyKnowsEditor) -> WitlyKnowsEditor.DraftProblem? {
        editor.draftProblem == .off ? nil : editor.draftProblem
    }
    
    // MARK: - Topics
    
    func style(of kind: WitlyKnowsTopic.Kind) -> WitlyKnowsTopicStyle {
        guard isNew else { return kind.style }
        return switch kind {
        case .relationship: .init(systemImage: "heart", color: WitlyTokens.Knows.rose, tintOpacity: 0.15)
        case .group: .init(systemImage: "info.circle", color: WitlyTokens.Knows.blue, tintOpacity: 0.15)
        case .people: .init(systemImage: "person.2", color: WitlyTokens.Knows.lilac, tintOpacity: 0.15)
        case .talk: .init(systemImage: "ellipsis.bubble", color: WitlyTokens.Knows.blue, tintOpacity: 0.15)
        case .jokes: .init(systemImage: "face.smiling", color: WitlyTokens.Knows.rust, tintOpacity: 0.15, icon: \.reaction)
        case .happened: .init(systemImage: "clock.arrow.circlepath", color: WitlyTokens.Knows.jade, tintOpacity: 0.15)
        case .me: .init(systemImage: "person", color: WitlyTokens.Knows.lilac, tintOpacity: 0.15)
        case .other: .init(systemImage: "ellipsis", color: WitlyTokens.muted, tintOpacity: 0.15)
        }
    }
}

// MARK: - Parts of a page

/// What a page and its groups are filled with.
enum WitlyKnowsSurface {
    /// White, with grey groups.
    case paper
    /// Grey, with white groups. The pages with boxes on them.
    case soft
    
    var page: Color {
        switch self {
        case .paper: WitlyTokens.paper
        case .soft: WitlyTokens.soft
        }
    }
    
    var group: Color {
        switch self {
        case .paper: WitlyTokens.soft
        case .soft: WitlyTokens.input
        }
    }
}

extension EnvironmentValues {
    @Entry var witlyKnowsSurface = WitlyKnowsSurface.paper
}

/// A page in the new look, that scrolls.
struct WitlyKnowsPage<Content: View>: View {
    let surface: WitlyKnowsSurface
    @ViewBuilder let content: Content
    
    var body: some View {
        ScrollView {
            VStack(spacing: 0) { content }
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity)
        }
        .witlyKnowsSurface(surface)
    }
}

extension View {
    func witlyKnowsSurface(_ surface: WitlyKnowsSurface) -> some View {
        environment(\.witlyKnowsSurface, surface)
            .scrollContentBackground(.hidden)
            .background(surface.page.ignoresSafeArea())
            .preference(key: CompoundBackgroundPreferenceKey.self, value: .color(surface.page))
    }
    
    /// For a page without a title in its bar. By itself iOS 27 blurs what scrolls under the bar only where there is one.
    /// - Parameter topSpace: How much empty room the page has above its content. The bar is clear until that has scrolled away.
    @ViewBuilder
    func witlyKnowsBlursUnderBar(topSpace: CGFloat) -> some View {
        if #available(iOS 26, *) {
            modifier(WitlyKnowsBarBlurModifier(topSpace: topSpace))
        } else {
            self
        }
    }
}

@available(iOS 26, *)
private struct WitlyKnowsBarBlurModifier: ViewModifier {
    let topSpace: CGFloat
    
    @State private var isUnderBar = false
    
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > topSpace
            } action: { _, isUnder in
                isUnderBar = isUnder
            }
            // The hard one is a light band with a line, also when nothing is under it.
            .scrollEdgeEffectStyle(isUnderBar ? .hard : .automatic, for: .top)
    }
}

/// Rows on a rounded fill, with lines between them.
struct WitlyKnowsGroup<Content: View>: View {
    var heading: String?
    var footer: String?
    /// Where the lines start.
    var lineInset: CGFloat = 50
    /// Whether the rows begin with the picture of a chat or a person.
    var hasPictures = false
    @ViewBuilder let content: Content
    
    @Environment(\.witlyKnowsSurface) private var surface
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let heading {
                WitlyKnowsGroupHeading(text: heading)
            }
            LazyVStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        row.overlay(alignment: .top) {
                            if row.id != rows.first?.id {
                                WitlyKnowsRowLine(inset: lineInset, hasPictures: hasPictures && !row.containerValues.witlyKnowsHasWordsOnly)
                            }
                        }
                    }
                }
            }
            .background(surface.group, in: .rect(cornerRadius: WitlyTokens.Radius.group))
            if let footer {
                WitlyKnowsGroupFooter(text: footer)
            }
        }
        .padding(.top, WitlyTokens.Space.betweenGroups)
    }
}

extension ContainerValues {
    /// For a row without a picture in a `WitlyKnowsGroup` that has them.
    @Entry var witlyKnowsHasWordsOnly = false
}

struct WitlyKnowsRowLine: View {
    let inset: CGFloat
    var hasPictures = false
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    /// With large text the words go under the icon, but stay beside a picture, as in `WitlyBoardGroup`.
    private var largeInset: CGFloat {
        WitlyTokens.Space.insideRowHorizontal + (hasPictures ? WitlyRowPicture.largeSize + WitlyRowPicture.largeSpacing : 0)
    }
    
    var body: some View {
        WitlyTokens.edge
            .frame(height: 1)
            .padding(.leading, dynamicTypeSize.isAccessibilitySize ? largeInset : inset)
            .padding(.trailing, WitlyTokens.Space.insideRowHorizontal)
    }
}

struct WitlyKnowsGroupHeading: View {
    let text: String
    
    var body: some View {
        Text(text)
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(WitlyTokens.muted)
            .padding(.horizontal, 12)
            .padding(.top, 7)
            .padding(.bottom, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

struct WitlyKnowsGroupFooter: View {
    let text: String
    /// Lines it up with what stands above.
    var inset: CGFloat = 12
    
    var body: some View {
        Text(text)
            .font(WitlyTokens.Fonts.note)
            .foregroundStyle(WitlyTokens.muted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, inset)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An icon or a picture, a title, a second line, and what stands at the end.
struct WitlyKnowsPageRow<Icon: View, Details: View>: View {
    let title: String
    var subtitle = ""
    var color = WitlyTokens.ink
    /// Whether the icon is the picture of a chat or a person, which with large text stays beside the name.
    var isPicture = false
    let action: () -> Void
    @ViewBuilder let icon: Icon
    @ViewBuilder let details: Details
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        Button(action: action) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    WitlyBoardRowLayout(isPicture: isPicture) { words } icon: { icon } end: { details }
                } else {
                    HStack(spacing: 11) {
                        icon
                        words
                        details
                    }
                    .modifier(WitlyRowFrame())
                }
            }
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }
    
    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(color)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension WitlyKnowsPageRow where Icon == WitlyKnowsRowIcon {
    init(title: String, subtitle: String = "", systemImage: String, color: Color = WitlyTokens.ink, iconColor: Color,
         action: @escaping () -> Void, @ViewBuilder details: () -> Details) {
        self.init(title: title, subtitle: subtitle, color: color, action: action,
                  icon: { WitlyKnowsRowIcon(systemImage: systemImage, color: iconColor) }, details: details)
    }
}

struct WitlyKnowsRowIcon: View {
    let systemImage: String
    let color: Color
    
    @ScaledMetric private var width = 24.0
    
    var body: some View {
        Image(systemName: systemImage)
            .font(WitlyTokens.Fonts.body)
            .foregroundStyle(color)
            .frame(width: width)
            .accessibilityHidden(true)
    }
}

struct WitlyKnowsChevron: View {
    var systemImage = "chevron.right"
    
    var body: some View {
        Image(systemName: systemImage)
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(WitlyTokens.muted)
            .accessibilityHidden(true)
    }
}

/// What leads to several things, at the accessibility text sizes: how many and the arrow at the top right, and the words below over the
/// whole width, as in `WitlyBoardRowLayout`.
struct WitlyKnowsLargeCountRow<Words: View, Icon: View>: View {
    let count: Int
    /// The words for VoiceOver, which says them before the number.
    let label: String
    @ViewBuilder let words: Words
    @ViewBuilder let icon: Icon
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                icon
                Spacer(minLength: 0)
                WitlyKnowsCount(count: count)
                WitlyKnowsChevron()
            }
            words
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([label, WitlyKnowsTrace.things(count)].joined(separator: ", "))
    }
}

/// One message in the middle of a page, with the mascot and at most one thing to do about it.
struct WitlyKnowsHero<Action: View>: View {
    let mascot: WitlyMascotState
    var size: CGFloat = 86
    let title: String
    var message: String?
    var spaceBelow: CGFloat = 14
    @ViewBuilder let action: Action
    
    @Environment(\.witlyKnowsIsCovered) private var isCovered
    
    var body: some View {
        VStack(spacing: 10) {
            WitlyMascotView(mascot, size: size, isAnimated: !isCovered)
            VStack(spacing: 10) {
                Text(title)
                    .font(WitlyTokens.Fonts.message)
                    .foregroundStyle(WitlyTokens.ink)
                if let message {
                    Text(message)
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            action
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 14)
        .padding(.top, 20)
        .padding(.bottom, spaceBelow)
    }
}

extension WitlyKnowsHero where Action == EmptyView {
    init(mascot: WitlyMascotState, size: CGFloat = 86, title: String, message: String? = nil) {
        self.init(mascot: mascot, size: size, title: title, message: message) { }
    }
}

/// A button that is only its words, in the accent.
struct WitlyKnowsTextButton: View {
    let title: String
    let action: () -> Void
    
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .multilineTextAlignment(.center)
                .foregroundStyle(isEnabled ? accent.text : WitlyTokens.muted)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// What a page shows until it has something: grey shapes, or why there is nothing.
struct WitlyKnowsPageStatus<Value>: View {
    let state: WitlyKnowsState<Value>
    let onRetry: () -> Void
    
    @Environment(\.witlyKnowsSurface) private var surface
    
    var body: some View {
        switch state {
        case .loading:
            VStack(spacing: WitlyTokens.Space.betweenTiles) {
                ForEach([[0.4, 0.7], [0.5, 0.9], [0.4, 0.6]] as [[CGFloat]], id: \.self) { widths in
                    WitlySkeletonLines(widths: widths)
                        .padding(16)
                        .background(surface.group, in: .rect(cornerRadius: WitlyTokens.Radius.group))
                }
            }
            .padding(.top, WitlyTokens.Space.betweenGroups)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.commonLoading)
        case .offline:
            WitlyKnowsHero(mascot: .off, title: UntranslatedL10n.screenWitlyKnowsOfflineTitle, message: UntranslatedL10n.screenWitlyKnowsOfflineMessage) {
                WitlyMainButton(title: L10n.actionTryAgain, action: onRetry)
            }
        case .failed:
            WitlyKnowsHero(mascot: .off, title: UntranslatedL10n.screenWitlyKnowsFailedTitle) {
                WitlyMainButton(title: L10n.actionTryAgain, action: onRetry)
            }
        case .loaded:
            EmptyView()
        }
    }
}
