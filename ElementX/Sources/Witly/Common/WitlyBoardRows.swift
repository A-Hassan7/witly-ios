//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SFSafeSymbols
import SwiftUI

// The rows of the redesign, their groups and what stands in them. Every page uses these, so that all rows change together.

/// At the start of a row or a tile. Compound's where it has one that fits.
enum WitlyBoardIcon {
    case compound(KeyPath<CompoundIcons, Image>)
    case system(SFSymbol)
    /// Witly's own drawing.
    case asset(ImageAsset)
    case app(WitlyPlatformIdentity)
    /// The picture of a chat or a person, see `WitlyRowPicture`.
    case picture(AnyView)
    
    var isPicture: Bool {
        switch self {
        case .picture: true
        default: false
        }
    }
}

/// The space for an icon, which grows with the text, so that the titles of all rows begin at the same place. At the accessibility
/// sizes that is below the icon, see `WitlyBoardRowLayout`.
struct WitlyBoardIconWidth: DynamicProperty {
    @ScaledMetric(relativeTo: .body) private var scaled: CGFloat = 24
    
    var value: CGFloat {
        max(26, scaled)
    }
}

struct WitlyBoardIconView: View {
    @Environment(\.witlyAccent) private var accent
    @ScaledMetric(relativeTo: .body) private var systemSize: CGFloat = 20
    private var width = WitlyBoardIconWidth()
    
    let icon: WitlyBoardIcon
    let isDanger: Bool
    
    init(icon: WitlyBoardIcon, isDanger: Bool = false) {
        self.icon = icon
        self.isDanger = isDanger
    }
    
    var body: some View {
        Group {
            switch icon {
            case .compound(let icon): CompoundIcon(icon)
            case .system(let symbol): Image(systemSymbol: symbol).font(.system(size: systemSize))
            case .asset(let image): CompoundIcon(customImage: Image(asset: image))
            case .app(let platform): WitlyAppLogo(platform: platform, size: width.value + 1)
            case .picture(let picture): picture
            }
        }
        .foregroundStyle(isDanger ? WitlyTokens.danger : accent.text)
        .accessibilityHidden(true)
    }
}

/// Rows with lines between them that begin where the text does, mostly on one card.
struct WitlyBoardGroup<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var iconWidth = WitlyBoardIconWidth()
    
    private let title: String?
    private let foot: String?
    private let hasIcons: Bool
    private let hasPictures: Bool
    private let hasCard: Bool
    private let content: Content
    
    /// - Parameters:
    ///   - hasIcons: whether the text of the rows begins after an icon.
    ///   - hasPictures: whether these are pictures of chats or people, which the text always stands beside.
    ///   - hasCard: whether they are on a card. Not for lines that only say something, which would look like buttons on one.
    init(title: String? = nil, foot: String? = nil, hasIcons: Bool = true, hasPictures: Bool = false, hasCard: Bool = true,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.foot = foot
        self.hasIcons = hasIcons
        self.hasPictures = hasPictures
        self.hasCard = hasCard
        self.content = content()
    }
    
    private var lineInset: CGFloat {
        let start = WitlyTokens.Space.insideRowHorizontal
        if dynamicTypeSize.isAccessibilitySize {
            return start + (hasPictures ? WitlyRowPicture.largeSize + WitlyRowPicture.largeSpacing : 0)
        }
        return start + (hasIcons ? iconWidth.value + WitlyBoardRow.iconSpacing : 0)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                WitlyBoardHeading(title: title)
            }
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        row.overlay(alignment: .top) {
                            if row.id != rows.first?.id {
                                WitlyTokens.edge
                                    .frame(height: 1)
                                    .padding(.leading, lineInset)
                                    .padding(.trailing, WitlyTokens.Space.insideRowHorizontal)
                            }
                        }
                    }
                }
            }
            .background(hasCard ? WitlyTokens.soft : .clear, in: RoundedRectangle(cornerRadius: WitlyTokens.Radius.group))
            .clipShape(RoundedRectangle(cornerRadius: WitlyTokens.Radius.group))
            if let foot {
                WitlyBoardFoot(text: foot)
            }
        }
    }
}

/// Under a group, or alone at the top of a page.
struct WitlyBoardFoot: View {
    let text: String
    
    var body: some View {
        Text(text)
            .font(WitlyTokens.Fonts.note)
            .foregroundStyle(WitlyTokens.muted)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
    }
}

/// Above a group or the chips.
struct WitlyBoardHeading: View {
    let title: String
    
    var body: some View {
        Text(title)
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(WitlyTokens.muted)
            .padding(.horizontal, 12)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Where the parts of a row stand. At the accessibility text sizes the icon is above the text, with the arrow, switch or check mark
/// beside it, so that the text has the whole width and long words stay whole. Only the picture of a chat or a person stays at the
/// left, level with the name, as in Chats.
struct WitlyBoardRowLayout<Icon: View, Label: View, End: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var iconWidth = WitlyBoardIconWidth()
    
    private let isPicture: Bool
    private let icon: Icon
    private let label: Label
    private let end: End
    
    /// - Parameter isPicture: whether the icon is a `WitlyRowPicture`.
    init(isPicture: Bool = false, @ViewBuilder label: () -> Label, @ViewBuilder icon: () -> Icon, @ViewBuilder end: () -> End) {
        self.isPicture = isPicture
        self.label = label()
        self.icon = icon()
        self.end = end()
    }
    
    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize, isPicture {
                HStack(spacing: WitlyBoardRow.iconSpacing) {
                    HStack(alignment: .top, spacing: WitlyRowPicture.largeSpacing) {
                        icon
                        label
                    }
                    end
                }
            } else if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: WitlyBoardRow.iconSpacing) {
                        icon
                            .frame(width: iconWidth.value, alignment: .leading)
                        Spacer(minLength: 0)
                        end
                    }
                    label
                }
            } else {
                HStack(spacing: WitlyBoardRow.iconSpacing) {
                    icon
                        .frame(width: iconWidth.value)
                    label
                    end
                }
            }
        }
        .modifier(WitlyRowFrame())
    }
}

/// The picture of a chat in a row. At the accessibility text sizes it is as large as in Chats, and has the logo of the app as there.
struct WitlyRowPicture: View {
    static let largeSize: CGFloat = 54
    static let largeSpacing: CGFloat = 14
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let avatar: RoomAvatar
    /// At the other text sizes.
    let size: CGFloat
    /// Whether it grows with the text at those, as an icon does.
    var grows = false
    /// Without one there is no logo.
    var platform = WitlyPlatformIdentity.unknown
    let mediaProvider: MediaProviderProtocol?
    
    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        RoomAvatarImage(avatar: avatar, avatarSize: .custom(isLarge ? Self.largeSize : size), mediaProvider: mediaProvider)
            .overlay(alignment: .bottomTrailing) {
                if platform != .unknown {
                    WitlyAppLogo(platform: platform, size: isLarge ? 20 : 14)
                        .padding(2)
                        .background(WitlyTokens.paper, in: .circle)
                        .offset(x: 3, y: 2)
                }
            }
            // Leaves the room to the names.
            .dynamicTypeSize(grows && !isLarge ? dynamicTypeSize : .large)
            .accessibilityHidden(true)
    }
}

extension EnvironmentValues {
    /// The least height of the rows of a page.
    @Entry var witlyRowHeight = WitlyTokens.rowHeight
}

/// The space in a row, all of which can be tapped.
struct WitlyRowFrame: ViewModifier {
    @Environment(\.witlyRowHeight) private var height
    
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
            .padding(.vertical, WitlyTokens.Space.insideRowVertical)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
            .contentShape(.rect)
    }
}

/// An icon, a title, and what is set at the end. That goes under the title where it would break beside it, and with the largest text
/// sizes.
struct WitlyBoardRow: View {
    /// Between an icon and the text beside it.
    static let iconSpacing: CGFloat = 10
    
    let icon: WitlyBoardIcon
    let title: String
    /// What VoiceOver says in place of the title, for a row with an action.
    var spokenTitle: String?
    var note: String?
    var value: String?
    /// It deletes something, or leaves.
    var isDanger = false
    /// The value stands out, as there is something to do or it says what a tap does.
    var needsYou = false
    /// The action opens another page.
    var leads = true
    /// What it does has begun. It can't be tapped again until that is done.
    var isBusy = false
    /// Nil for a row that only tells something.
    var action: (() -> Void)?
    
    init(icon: WitlyBoardIcon, title: String, spokenTitle: String? = nil, note: String? = nil, value: String? = nil, isDanger: Bool = false,
         needsYou: Bool = false, leads: Bool = true, isBusy: Bool = false, action: (() -> Void)? = nil) {
        self.icon = icon
        self.title = title
        self.spokenTitle = spokenTitle
        self.note = note
        self.value = value
        self.isDanger = isDanger
        self.needsYou = needsYou
        self.leads = leads
        self.isBusy = isBusy
        self.action = action
    }
    
    var body: some View {
        if let action, let spokenTitle {
            // An element of its own in place of the button's: that one kept the words that are seen, whether the label was on it or on them.
            button(action)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel([spokenTitle, note, value].compactMap(\.self).joined(separator: ", "))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default) {
                    if !isBusy {
                        action()
                    }
                }
        } else if let action {
            button(action)
        } else {
            content.accessibilityElement(children: .combine)
        }
    }
    
    private func button(_ action: @escaping () -> Void) -> some View {
        // precheck:ignore red-button-rest: the page that has the row sets it.
        WitlySteadyButton(role: isDanger ? .destructive : nil, action: action) { content }
            .buttonStyle(WitlyBoardPressedStyle())
            .disabled(isBusy)
            .accessibilityValue(Text(L10n.commonLoading), isEnabled: isBusy)
    }
    
    private var content: some View {
        WitlyBoardRowLayout(isPicture: icon.isPicture) {
            WitlyBoardRowText(title: title, note: note, value: value, isDanger: isDanger, needsYou: needsYou)
        } icon: {
            WitlyBoardIconView(icon: icon, isDanger: isDanger)
        } end: {
            if isBusy {
                ProgressView()
                    .accessibilityHidden(true)
            } else if action != nil, leads {
                WitlyBoardChevron()
            }
        }
    }
}

/// The words of a row: a title with a note below it, and a value at the end or, if it would break there and with the largest text
/// sizes, below both.
struct WitlyBoardRowText: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let title: String
    var note: String?
    var value: String?
    var isDanger = false
    var needsYou = false
    /// Its action can't be used now.
    var isMuted = false
    
    private var titleColor: Color {
        guard !isMuted else { return WitlyTokens.muted }
        return isDanger ? WitlyTokens.danger : WitlyTokens.ink
    }
    
    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(WitlyRowTextLayout())
        layout {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(titleColor)
                    .witlyTitleOfButton()
                if let note {
                    Text(note)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let value {
                Text(WitlyContactText.breakable(value))
                    .accessibilityLabel(value)
                    .font(needsYou ? WitlyTokens.Fonts.heading : WitlyTokens.Fonts.preview)
                    .foregroundStyle(needsYou ? accent.text : WitlyTokens.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
    }
}

/// The words of a row, and its value if it has one. The value stands at the end as long as it stays on one line there. Otherwise it
/// has a line of its own below the words, as wide as they are, and only breaks if it is longer than that.
nonisolated struct WitlyRowTextLayout: Layout {
    static let beside: CGFloat = 8
    static let below: CGFloat = 2
    
    /// A stack would offer the value only half of the row, however short the title is. Here it gets all that the title leaves. A long
    /// title still goes on to a second line beside a value that takes less than half.
    /// - Parameters:
    ///   - title: how wide the title is on one line, or its note if that is wider.
    ///   - value: how wide the value is on one line.
    static func fitsBeside(title: CGFloat, value: CGFloat, in width: CGFloat) -> Bool {
        let room = width - beside
        return value <= max(room / 2, room - title)
    }
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let words = subviews.first else { return .zero }
        guard subviews.count > 1 else { return words.sizeThatFits(proposal) }
        let value = subviews[1].sizeThatFits(.unspecified)
        let ideal = words.sizeThatFits(.unspecified).width + Self.beside + value.width
        let width = proposal.width.map { $0.isFinite ? $0 : ideal } ?? ideal
        if isBeside(subviews, in: width) {
            let height = words.sizeThatFits(.init(width: width - Self.beside - value.width, height: nil)).height
            return .init(width: width, height: max(height, value.height))
        }
        let line = ProposedViewSize(width: width, height: nil)
        return .init(width: width, height: words.sizeThatFits(line).height + Self.below + subviews[1].sizeThatFits(line).height)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let words = subviews.first else { return }
        guard subviews.count > 1 else { return words.place(at: bounds.origin, proposal: proposal) }
        if isBeside(subviews, in: bounds.width) {
            let value = subviews[1].sizeThatFits(.unspecified).width
            words.place(at: .init(x: bounds.minX, y: bounds.midY), anchor: .leading,
                        proposal: .init(width: bounds.width - Self.beside - value, height: nil))
            subviews[1].place(at: .init(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
        } else {
            let line = ProposedViewSize(width: bounds.width, height: nil)
            words.place(at: bounds.origin, proposal: line)
            subviews[1].place(at: .init(x: bounds.minX, y: bounds.minY + words.sizeThatFits(line).height + Self.below), proposal: line)
        }
    }
    
    private func isBeside(_ subviews: Subviews, in width: CGFloat) -> Bool {
        Self.fitsBeside(title: subviews[0].sizeThatFits(.unspecified).width, value: subviews[1].sizeThatFits(.unspecified).width, in: width)
    }
}

/// The arrow of a row that opens another page. Grey everywhere.
struct WitlyBoardChevron: View {
    var body: some View {
        CompoundIcon(\.chevronRight, size: .small, relativeTo: WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.muted)
            .accessibilityHidden(true)
    }
}

/// For what has a fill of its own, which a plain button wouldn't change while it is held.
struct WitlyBoardPressedStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.witlyPressed(configuration.isPressed, opacity: 0.6)
    }
}

/// The switch itself, which keeps its size with large text.
struct WitlySwitchMark: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    
    let isOn: Bool
    
    var body: some View {
        Circle()
            .fill(.white)
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
            .padding(2)
            .frame(width: 48, height: 29, alignment: isOn ? .trailing : .leading)
            .background(isOn ? accent.text : WitlyTokens.switchOff, in: .capsule)
            .animation(reduceMotion ? nil : WitlyTokens.Motion.toggle, value: isOn)
            .opacity(isEnabled ? 1 : 0.4)
    }
}

/// A row with a switch. A tap anywhere on it counts.
struct WitlyToggleRow: View {
    let icon: WitlyBoardIcon
    let title: String
    var note: String?
    @Binding var isOn: Bool
    
    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title)
            if let note {
                Text(note)
            }
        }
        .toggleStyle(WitlyToggleRowStyle(icon: icon, title: title, note: note))
    }
}

private struct WitlyToggleRowStyle: ToggleStyle {
    let icon: WitlyBoardIcon
    let title: String
    let note: String?
    
    func makeBody(configuration: Configuration) -> some View {
        WitlySteadyButton { configuration.isOn.toggle() } label: {
            WitlyBoardRowLayout {
                WitlyBoardRowText(title: title, note: note)
            } icon: {
                WitlyBoardIconView(icon: icon)
            } end: {
                WitlySwitchMark(isOn: configuration.isOn)
                    .padding(.leading, 4)
            }
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

/// One of several to choose from. In a group without icons.
struct WitlyChoiceRow: View {
    @Environment(\.witlyAccent) private var accent
    
    let title: String
    let emoji: String?
    let isSelected: Bool
    let action: () -> Void
    
    /// - Parameter emoji: where other rows have their icon.
    init(title: String, emoji: String? = nil, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.emoji = emoji
        self.isSelected = isSelected
        self.action = action
    }
    
    var body: some View {
        WitlySteadyButton(action: action) {
            Group {
                if let emoji {
                    WitlyBoardRowLayout {
                        text
                    } icon: {
                        Text(emoji)
                            .font(WitlyTokens.Fonts.body)
                            .fixedSize()
                            .accessibilityHidden(true)
                    } end: {
                        check
                    }
                } else {
                    HStack(spacing: WitlyBoardRow.iconSpacing) {
                        text
                        check
                    }
                    .modifier(WitlyRowFrame())
                }
            }
            .foregroundStyle(isSelected ? accent.text : WitlyTokens.ink)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
    
    private var text: some View {
        Text(title)
            .font(WitlyTokens.Fonts.body)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    @ViewBuilder
    private var check: some View {
        if isSelected {
            CompoundIcon(\.check, size: .medium, relativeTo: WitlyTokens.Fonts.body)
                // The row says itself that it is selected.
                .accessibilityHidden(true)
        }
    }
}
