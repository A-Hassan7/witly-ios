//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// How much room the phone has for the Make sheet. It comes from the window alone, so the sheet can't change it.
nonisolated struct WitlyMakeRoom: Equatable, Sendable {
    var width: CGFloat = 390
    var height: CGFloat = 844
    /// iOS adds it to the height that a sheet asks for.
    var bottomInset: CGFloat = 34
    
    /// Then the sheet takes all of the height, with smaller pictures.
    var isShort: Bool {
        height < 716
    }
    
    var isNarrow: Bool {
        width < 351
    }
    
    /// All of a page scrolls then, with its title and what is below the form.
    static func scrollsWhole(_ dynamicTypeSize: DynamicTypeSize, _ verticalSizeClass: UserInterfaceSizeClass?) -> Bool {
        dynamicTypeSize.isAccessibilitySize || verticalSizeClass == .compact
    }
    
    @MainActor static var current: WitlyMakeRoom {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let window = scene?.keyWindow ?? scene?.windows.first else { return .init() }
        return .init(width: window.bounds.width, height: window.bounds.height, bottomInset: window.safeAreaInsets.bottom)
    }
}

extension EnvironmentValues {
    @Entry var witlyMakeRoom = WitlyMakeRoom()
}

/// A page of the Make sheet: its title and what is below the form stay where they are, and only what is between them scrolls. With the
/// largest text, and on an iPhone on its side, nothing would be left between them, so there all of it scrolls.
struct WitlyMakeFrame<Head: View, Content: View, Foot: View>: View {
    /// The keyboard is there. The foot stands on it.
    var isEditing = false
    /// It was on the screen until now. With a hardware keyboard there is none, and nothing that could jump.
    var hasKeyboard = false
    /// What a tap takes out of the content. Once one goes the rest moves up, and for a moment nothing there takes a tap (`witlyRestsWhenRowsGo`).
    var removable: [String] = []
    /// How high the sheet has to be for all of it, or no end of it for a large sheet.
    let onHeight: (CGFloat) -> Void
    @ViewBuilder let head: Head
    @ViewBuilder let content: Content
    @ViewBuilder let foot: Foot
    
    @State private var headHeight: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    @State private var footHeight: CGFloat = 0
    @State private var turns = WitlyMakeTurns()
    @Environment(\.witlyMakeRoom) private var room
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.accessibilitySwitchControlEnabled) private var isSwitchControlOn
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    
    private var scrollsWhole: Bool {
        WitlyMakeRoom.scrollsWhole(dynamicTypeSize, verticalSizeClass)
    }
    
    /// Not where the sheet has all of the height: it doesn't move there, and the page stays where one had scrolled to. Nor with VoiceOver,
    /// Switch Control or a hardware keyboard, which would lose their place on the page: Tab goes from a field to the next button.
    private var isNewAfterTyping: Bool {
        hasKeyboard && !room.isShort && !scrollsWhole && !isVoiceOverOn && !isSwitchControlOn
    }
    
    /// The keyboard takes the place of the home indicator, so then iOS adds nothing.
    private var height: CGFloat {
        guard !room.isShort, !scrollsWhole else { return .infinity }
        return headHeight + contentHeight + footHeight - (isEditing ? 0 : room.bottomInset)
    }
    
    var body: some View {
        VStack(spacing: 0) {
            if !scrollsWhole {
                head.witlySteadyButtons().witlyTakesPulls().onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }
            }
            WitlyFormScrollView {
                VStack(spacing: 0) {
                    if scrollsWhole {
                        head
                    }
                    content
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, WitlyTokens.Make.edge)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                    if scrollsWhole {
                        paddedFoot
                    }
                }
                .witlySteadyButtons()
            }
            .witlyRestsWhenRowsGo(removable)
            if !scrollsWhole {
                // Make costs credits, so a finger that pulls here must not press it.
                paddedFoot.witlySteadyButtons().witlyTakesPulls().onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footHeight = $0 }
            }
        }
        // What is at the very bottom counts the room of the home indicator itself. Not that of the keyboard.
        .ignoresSafeArea(.container, edges: .bottom)
        // All that the user filled in is kept outside of the page.
        .id(turns.count(isEditing: isEditing, isNewAfterTyping: isNewAfterTyping))
        // The old one must not fade out over it.
        .transition(.identity)
        .onChange(of: height, initial: true) { onHeight(height) }
    }
    
    private var paddedFoot: some View {
        foot
            .witlyIsFoot(!scrollsWhole)
            .padding(.horizontal, WitlyTokens.Make.edge)
            .padding(.top, 8)
            .padding(.bottom, isEditing ? 10 : room.isShort ? 12 : 24)
    }
}

/// Makes the page a new one each time the typing ends. The sheet gets its lower height at once then, and a page that was there with the keyboard
/// is laid out in that less all of the keyboard, whose room goes only bit by bit. Hardly any height was left, and the foot stood over the title.
/// A new page has its right places from the first picture on. Never new when the typing begins, as the field would lose the focus.
///
/// Not observed: it is asked while the page is drawn.
final class WitlyMakeTurns {
    private var wasEditing = false
    private var turns = 0
    
    func count(isEditing: Bool, isNewAfterTyping: Bool) -> Int {
        if wasEditing, !isEditing, isNewAfterTyping {
            turns += 1
        }
        wasEditing = isEditing
        return turns
    }
}

/// The top of a page of the Make sheet: its title, and the way out at the right.
struct WitlyMakeHead<Title: View>: View {
    /// What VoiceOver says for the ×.
    var closeTitle = L10n.actionClose
    /// Puts the keyboard away, in place of the ×. Nil while nobody types.
    var onDone: (() -> Void)?
    let onClose: () -> Void
    @ViewBuilder let title: Title
    
    var body: some View {
        HStack(spacing: 8) {
            title
                .frame(maxWidth: .infinity, alignment: .leading)
            WitlyMakeWayOut(closeTitle: closeTitle, onDone: onDone, onClose: onClose)
        }
        .modifier(WitlyMakeHeadPlace())
    }
}

/// The top of the first page: what to make, and the way out at the right. Where the largest text leaves no room for the kinds beside each
/// other, they stand below each other under the way out.
struct WitlyMakeKindHead: View {
    let kinds: [WitlyMakeKind]
    let selection: WitlyCreationKind
    /// Only the kinds are off then. The way out never is.
    var isLocked = false
    var onDone: (() -> Void)?
    let onClose: () -> Void
    let onChoose: (WitlyCreationKind) -> Void
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                ViewThatFits(in: .horizontal) {
                    row
                    VStack(spacing: 0) {
                        wayOut
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        WitlyMakeKindList(kinds: kinds, selection: selection, onChoose: onChoose)
                            .disabled(isLocked)
                            // As far from the edge as all that is below it.
                            .padding(.trailing, WitlyTokens.Make.edge - WitlyMakeHeadPlace.trailing)
                    }
                }
            } else {
                row
            }
        }
        .modifier(WitlyMakeHeadPlace())
    }
    
    private var row: some View {
        HStack(spacing: 12) {
            WitlyMakeKindSlider(kinds: kinds, selection: selection, onChoose: onChoose)
                .disabled(isLocked)
            wayOut
        }
    }
    
    private var wayOut: some View {
        // At the accessibility sizes "Done" always has its room, or the kinds could change places as the typing begins.
        WitlyMakeWayOut(keepsRoomForDone: dynamicTypeSize.isAccessibilitySize, onDone: onDone, onClose: onClose)
    }
}

private struct WitlyMakeHeadPlace: ViewModifier {
    static let trailing: CGFloat = 12
    
    @Environment(\.witlyMakeRoom) private var room
    
    func body(content: Content) -> some View {
        content
            .frame(minHeight: 48)
            .padding(.leading, WitlyTokens.Make.edge)
            .padding(.trailing, Self.trailing)
            .padding(.top, room.isShort ? 6 : 14)
    }
}

/// The ×, and "Done" in its place while somebody types.
private struct WitlyMakeWayOut: View {
    var closeTitle = L10n.actionClose
    var keepsRoomForDone = false
    let onDone: (() -> Void)?
    let onClose: () -> Void
    
    var body: some View {
        ZStack(alignment: .trailing) {
            if keepsRoomForDone {
                doneTitle.hidden()
            }
            if let onDone {
                WitlySteadyButton(action: onDone) { doneTitle }
                    .buttonStyle(.plain)
            } else {
                WitlySteadyButton(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(WitlyTokens.ink)
                        .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(closeTitle)
                .accessibilityIdentifier("witly-make-close")
            }
        }
    }
    
    private var doneTitle: some View {
        Text(L10n.actionDone)
            .font(WitlyTokens.Fonts.bodyStrong)
            .foregroundStyle(WitlyTokens.Make.quiet)
            .fixedSize()
            .padding(.horizontal, 8)
            .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
            .contentShape(.rect)
    }
}

/// The title of a page that has nothing to choose in it.
struct WitlyMakeTitle: View {
    let text: String
    
    var body: some View {
        Text(text)
            .font(WitlyTokens.Fonts.message)
            .foregroundStyle(WitlyTokens.ink)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The kinds beside each other in one track, the chosen one on a filled part. That slides to the one that is tapped, and goes along with a finger
/// that is drawn sideways.
struct WitlyMakeKindSlider: View {
    let kinds: [WitlyMakeKind]
    let selection: WitlyCreationKind
    let onChoose: (WitlyCreationKind) -> Void
    
    private static let slide = Animation.easeInOut(duration: 0.25)
    
    /// How far the finger has drawn the filled part. Nil while it doesn't.
    @State private var drawn: CGFloat?
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    
    private var names: [String] {
        kinds.map(\.name)
    }
    
    private var chosen: Int {
        kinds.firstIndex { $0.id == selection } ?? 0
    }
    
    var body: some View {
        GeometryReader { geometry in
            let size = WitlyMakeKindWords.size(of: names, in: geometry.size.width, upTo: dynamicTypeSize)
            let track = WitlyMakeKindTrack(widths: WitlyMakeKindWords.widths(of: names, in: geometry.size.width, at: size))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(accent.tint)
                    .opacity(isEnabled ? 1 : 0.5)
                    .padding(3)
                    .frame(width: track.width(of: chosen))
                    .offset(x: track.start(of: chosen, drawnBy: drawn ?? 0))
                    .animation(reduceMotion ? nil : Self.slide, value: selection)
                HStack(spacing: 0) {
                    ForEach(Array(kinds.enumerated()), id: \.element.id) { index, kind in
                        button(for: kind)
                            .frame(width: track.width(of: index))
                    }
                }
                .dynamicTypeSize(size)
            }
            .contentShape(.rect)
            .gesture(WitlyDrawSideways { draw($0, on: track) })
        }
        // What all of the words need, which is what `ViewThatFits` goes by.
        .frame(idealWidth: WitlyMakeKindWords.width(of: names, at: dynamicTypeSize), maxWidth: .infinity)
        .frame(height: WitlyMakeKindWords.height(at: dynamicTypeSize))
        .background(WitlyTokens.Make.note, in: .capsule)
        // Another finger can tap Make during a drag, and the first one may never move again.
        .onChange(of: isEnabled) { letGo() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyCreateKind)
        .accessibilityIdentifier("witly-make-kind")
    }
    
    private func button(for kind: WitlyMakeKind) -> some View {
        let isChosen = kind.id == selection
        return WitlySteadyButton { onChoose(kind.id) } label: {
            Text(kind.name)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(isChosen ? accent.text : WitlyTokens.ink)
                .lineLimit(1)
                // Only for what rounding takes.
                .minimumScaleFactor(0.9)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
    
    private func draw(_ recognizer: UIPanGestureRecognizer, on track: WitlyMakeKindTrack) {
        guard isEnabled else {
            drawn = nil
            return
        }
        let distance = recognizer.translation(in: nil).x * (layoutDirection == .rightToLeft ? -1 : 1)
        switch recognizer.state {
        case .began, .changed:
            drawn = distance
        case .ended:
            let index = track.index(from: chosen, drawnBy: distance)
            letGo()
            if kinds.indices.contains(index), index != chosen {
                onChoose(kinds[index].id)
            }
        default:
            letGo()
        }
    }
    
    private func letGo() {
        withAnimation(reduceMotion ? nil : Self.slide) { drawn = nil }
    }
}

/// Where the kinds are on the slider, from its leading edge.
struct WitlyMakeKindTrack {
    let widths: [CGFloat]
    
    func width(of index: Int) -> CGFloat {
        widths.indices.contains(index) ? widths[index] : 0
    }
    
    /// Of the filled part, which never leaves the track.
    func start(of index: Int, drawnBy distance: CGFloat = 0) -> CGFloat {
        let start = widths.prefix(index).reduce(0, +) + distance
        return max(0, min(start, widths.reduce(0, +) - width(of: index)))
    }
    
    /// The kind that the middle of the filled part is on.
    func index(from index: Int, drawnBy distance: CGFloat) -> Int {
        let middle = start(of: index, drawnBy: distance) + width(of: index) / 2
        return widths.indices.last { start(of: $0) <= middle } ?? index
    }
}

/// A finger that is drawn sideways. One of UIKit's, as a `DragGesture` keeps what is around it from scrolling. What scrolls and the sheet wait for
/// it, and get every other direction.
private struct WitlyDrawSideways: UIGestureRecognizerRepresentable {
    let onChange: (UIPanGestureRecognizer) -> Void
    
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        .init()
    }
    
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = WitlySidewaysPan()
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = context.coordinator
        return recognizer
    }
    
    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        onChange(recognizer)
    }
    
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let recognizer = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = recognizer.velocity(in: nil)
            return abs(velocity.x) > abs(velocity.y)
        }
        
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}

/// How much room the names of the kinds need beside each other.
enum WitlyMakeKindWords {
    /// At each side of a name.
    static let edge: CGFloat = 10
    
    /// As `WitlyTokens.Fonts.bodyStrong`, which can't be measured.
    static func font(at size: DynamicTypeSize) -> UIFont {
        let traits = UITraitCollection(preferredContentSizeCategory: .init(size))
        return UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 17, weight: .semibold), compatibleWith: traits)
    }
    
    static func height(at size: DynamicTypeSize) -> CGFloat {
        max(WitlyTokens.tapSize, font(at: size).lineHeight.rounded(.up) + 12)
    }
    
    /// Of all of them, each only as wide as its name.
    static func width(of names: [String], at size: DynamicTypeSize) -> CGFloat {
        widths(of: names, at: size).reduce(0, +)
    }
    
    /// Equally wide if all have room so. If not, a longer name takes some from the others.
    static func widths(of names: [String], in width: CGFloat, at size: DynamicTypeSize) -> [CGFloat] {
        WitlyMakeChoicesLayout.widths(needed: widths(of: names, at: size), in: width, spacing: 0)
    }
    
    /// The largest text size with room for all of the names, and never a larger one than the user's.
    static func size(of names: [String], in width: CGFloat, upTo size: DynamicTypeSize) -> DynamicTypeSize {
        DynamicTypeSize.allCases.last { $0 <= size && self.width(of: names, at: $0) <= width } ?? .xSmall
    }
    
    private static func widths(of names: [String], at size: DynamicTypeSize) -> [CGFloat] {
        let font = font(at: size)
        return names.map { ($0 as NSString).size(withAttributes: [.font: font]).width.rounded(.up) + 2 * edge }
    }
}

/// The kinds below each other, for the largest text.
struct WitlyMakeKindList: View {
    let kinds: [WitlyMakeKind]
    let selection: WitlyCreationKind
    let onChoose: (WitlyCreationKind) -> Void
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        VStack(spacing: 0) {
            ForEach(kinds) { row($0) }
        }
        .background(WitlyTokens.Make.note, in: .rect(cornerRadius: 24))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyCreateKind)
        .accessibilityIdentifier("witly-make-kind")
    }
    
    private func row(_ kind: WitlyMakeKind) -> some View {
        let isSelected = kind.id == selection
        return WitlySteadyButton { onChoose(kind.id) } label: {
            Text(kind.name)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(isSelected ? accent.text : WitlyTokens.ink)
                .padding(.vertical, 6)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
                .background(isSelected ? accent.tint : .clear, in: .rect(cornerRadius: 24))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Gives up as soon as the finger goes up or down, before anything else takes it for a pull. Otherwise a fast pull could begin for what scrolls and
/// for the sheet while they still wait for this one.
final class WitlySidewaysPan: UIPanGestureRecognizer {
    /// Less than the 10 points after which iOS takes a finger for a pull.
    static let slack: CGFloat = 4
    
    private var start: CGPoint?
    
    static func isUpOrDown(from start: CGPoint, to point: CGPoint) -> Bool {
        let (x, y) = (abs(point.x - start.x), abs(point.y - start.y))
        return y > slack && y > x
    }
    
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        start = start ?? touches.first?.location(in: nil)
    }
    
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .possible, let start, let point = touches.first?.location(in: nil), Self.isUpOrDown(from: start, to: point) {
            state = .failed
        } else {
            super.touchesMoved(touches, with: event)
        }
    }
    
    override func reset() {
        super.reset()
        start = nil
    }
}

#if DEBUG
/// The kinds at the usual text size, with large text while somebody types, and with the largest text.
struct WitlyMakeKindHead_Previews: PreviewProvider {
    static var previews: some View {
        ForEach([DynamicTypeSize.large, .xxxLarge, .accessibility5], id: \.self) { size in
            VStack(spacing: 16) {
                ForEach(WitlyCreationKind.allCases, id: \.self) { kind in
                    WitlyMakeKindHead(kinds: WitlyMadeUp.kinds, selection: kind, onDone: size == .xxxLarge ? { } : nil, onClose: { }, onChoose: { _ in })
                }
                WitlyMakeKindHead(kinds: WitlyMadeUp.kinds, selection: .meme, isLocked: true, onClose: { }, onChoose: { _ in })
            }
            .dynamicTypeSize(size)
            .previewDisplayName("\(size)")
        }
    }
}
#endif
