//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Element's message about the connection while a page, a sheet or a photo lies over an open chat with the new top bar. It stands just
/// below the top bar there, so that it never covers a title, a name or a date, and says "No signal" as the chat does.
///
/// On any other page that opens from below it stands inside that page, in line with the X, or below the bar if that has a title or no room.
/// Element's place is at the page's upper edge. On a page from the right that makes room for it, such as Account, it stands below the bar too.
/// Anywhere else, and during a call, it is as Element has it.
enum WitlyConnectionNotice {
    /// "Offline", "Server unreachable" and "Syncing", as `UserSessionFlowCoordinator` names them.
    static let ids: Set = ["io.element.elementx.reachability.notification", syncingID]
    fileprivate static let syncingID = "StaleDataIndicator"
    /// How far below the safe area it ends on a page with a usual bar. It is about 40 high.
    static let usualEnd = Spot.usualBarHeight + Spot.gap + 40
    /// Where it stands now in a place of ours. It only informs, so a tap there is for the page below it (`PassthroughWindow`).
    static var standing: CGRect? {
        let room = WitlyNoticeRoom.shared
        return room.isShown && room.isInOurPlace ? room.sign : nil
    }
    
    /// The window with the app's pages. The message is in another one, over it.
    static var appWindow: UIWindow? {
        UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    }
    
    static func offlineTitle(in chats: WitlyInboxesOnScreen = WitlyNoSignal.chats) -> String {
        chats.coverOverChat == nil ? L10n.commonOffline : UntranslatedL10n.screenWitlyInboxNoSignal
    }
    
    /// The message with the word for where it stands now. It may have started somewhere else.
    static func worded(_ indicator: UserIndicator, isOverChat: Bool) -> UserIndicator {
        let titles = [L10n.commonOffline, UntranslatedL10n.screenWitlyInboxNoSignal]
        guard ids.contains(indicator.id), titles.contains(indicator.title) else { return indicator }
        var indicator = indicator
        indicator.title = isOverChat ? titles[1] : titles[0]
        return indicator
    }
    
    /// What the place in a page that opens from below goes by, beside the page itself. **Nothing here may depend on where the message stands or
    /// how it is drawn there**, or the place and what it goes by change each other without end, which stopped the app. So the sizes are those of
    /// copies that nobody sees.
    struct Sign: Equatable {
        /// In line with the X, with words up to the largest size there. As at the usual text size until it is measured.
        var size = CGSize(width: 80, height: 40)
        /// In a low bar.
        var lowSize = CGSize(width: 80, height: 28)
        /// How far down in the window Element has it. Nil until it is measured: below the safe area.
        var usualTop: CGFloat?
        /// How high it is where Element has it.
        var usualHeight: CGFloat = 40
        /// Whether the user has one of the accessibility text sizes.
        var isTextVeryLarge = false
    }
    
    /// Where it stands, from where Element has it: below the safe area, in the middle of the window.
    struct Spot: Equatable {
        static let gap: CGFloat = 8
        /// Below the bar of an iPhone on its side, with very large text.
        private static let lowGap: CGFloat = 4
        /// For a page without any bar, and for a photo that hides its bar.
        static let usualBarHeight: CGFloat = 54
        
        let down: CGFloat
        let sideways: CGFloat
        let isOverChat: Bool
        /// In a bar that is too low for it as it is, such as on an iPhone on its side before iOS 26 (32 high). It has less room around its
        /// words there. Below the bar it would lie on the title of the page. Also below the bar where the page is low (`isPageLow`).
        var isLow = false
        /// Not in line with the X: what comes first on the page is there.
        var isBelowBar = true
        
        /// How much a message this high takes below the bar.
        func room(for height: CGFloat) -> CGFloat {
            isBelowBar ? (isLow ? Self.lowGap : Self.gap) + height : 0
        }
        
        /// Nil if nothing lies over an open chat, no page that opened from below is where Element has it, and none makes room for it.
        init?(in chats: WitlyInboxesOnScreen = WitlyNoSignal.chats, sign: Sign = .init(), appWindow: UIWindow? = WitlyConnectionNotice.appWindow) {
            let spot: Self? = if let cover = chats.coverOverChat {
                Self.below(cover)
            } else {
                Self.inPage(of: appWindow, sign)
            }
            guard let spot else { return nil }
            self = spot
        }
        
        private init(down: CGFloat, sideways: CGFloat, isOverChat: Bool, isLow: Bool = false, isBelowBar: Bool = true) {
            self.down = down
            self.sideways = sideways
            self.isOverChat = isOverChat
            self.isLow = isLow
            self.isBelowBar = isBelowBar
        }
        
        private static func below(_ cover: UIView) -> Self? {
            guard let window = cover.window else { return nil }
            let page = cover.convert(cover.bounds, to: window)
            let top = max(page.minY, window.safeAreaInsets.top)
            // One that is only hidden may have moved out of the page. The bar at the bottom isn't meant.
            let bars = Self.bars(in: cover).map { $0.convert($0.bounds, to: window) }.filter { $0.maxY > top && $0.minY < top + 100 }
            let down = max(0, (bars.map(\.maxY).max() ?? top + Self.usualBarHeight) + Self.gap - window.safeAreaInsets.top)
            return .init(down: down, sideways: page.midX - window.bounds.midX, isOverChat: true)
        }
        
        private static func inPage(of window: UIWindow?, _ sign: Sign) -> Self? {
            guard let window, !WitlyNoSignal.isUnderCall() else { return nil }
            let usualTop = sign.usualTop ?? window.safeAreaInsets.top
            let usualEnd = usualTop + sign.usualHeight
            guard let view = WitlyInboxPlace.sheet(in: window, startingAbove: usualEnd) else {
                return inStack(of: window, usualTop: usualTop, usualEnd: usualEnd)
            }
            let page = view.convert(view.bounds, to: window)
            let bars = Self.bars(in: view).map { (view: $0, frame: $0.convert($0.bounds, to: window)) }
                .filter { $0.frame.maxY > page.minY && $0.frame.minY < page.minY + 100 }
            let lowest = bars.max { $0.frame.maxY < $1.frame.maxY }
            let sideways = page.midX - window.bounds.midX
            if let bar = lowest?.view as? UINavigationBar, let line = Self.line(for: sign, in: bar, page: page, window: window) {
                return .init(down: line.middle - line.size.height / 2 - usualTop, sideways: sideways, isOverChat: false,
                             isLow: line.isLow, isBelowBar: false)
            }
            let isLow = isPageLow(in: window, sign)
            let top = (lowest?.frame.maxY ?? page.minY + Self.usualBarHeight) + (isLow ? lowGap : gap)
            return .init(down: top - usualTop, sideways: sideways, isOverChat: false, isLow: isLow)
        }
        
        /// On an iPhone on its side less than one line of very large text was left between the message and the keyboard, and the tops of its letters
        /// were cut. So the message takes as little as it can there.
        private static func isPageLow(in window: UIWindow, _ sign: Sign) -> Bool {
            sign.isTextVeryLarge && window.bounds.width > window.bounds.height && window.bounds.height < 500
        }
        
        /// A page from the right has its name in the bar, where Element has the message.
        private static func inStack(of window: UIWindow, usualTop: CGFloat, usualEnd: CGFloat) -> Self? {
            let stack = WitlyNoticeRoomMark.MarkView.all.allObjects.lazy
                .compactMap { WitlyInboxPlace.stack(showing: $0, in: window, startingAbove: usualEnd) }.first
            guard let bar = stack?.navigationBar, !bar.isHidden, bar.window === window else { return nil }
            let frame = bar.convert(bar.bounds, to: window)
            return .init(down: frame.maxY + gap - usualTop, sideways: frame.midX - window.bounds.midX, isOverChat: false)
        }
        
        private struct Line {
            let middle: CGFloat
            let isLow: Bool
            /// Of the message in it.
            let size: CGSize
        }
        
        /// Goes through the middle of the buttons. Nil if the bar has a title, or the message would touch a button.
        private static func line(for sign: Sign, in bar: UINavigationBar, page: CGRect, window: UIWindow) -> Line? {
            // A page that says its name itself can have an empty one in the bar, and a title only for the next page's Back.
            let hasTitle = bar.topItem?.titleView.map { $0.bounds.width >= 10 } ?? (bar.topItem?.title?.isEmpty == false)
            guard !hasTitle else { return nil }
            let frame = bar.convert(bar.bounds, to: window)
            let parts = Self.parts(in: bar).map { $0.convert($0.bounds, to: window) }
                // What is as wide as the bar is only its background.
                .filter { $0.width >= 10 && $0.height >= 10 && $0.width <= frame.width / 2 }
            let middle = parts.min { $0.minX < $1.minX }?.midY ?? frame.midY
            // That is half the room away from the page's edge.
            let isLow = (middle - page.minY) * 2 < 55
            let size = isLow ? sign.lowSize : sign.size
            let room = CGRect(x: page.midX - size.width / 2 - gap, y: frame.minY, width: size.width + 2 * gap, height: frame.height)
            return parts.contains { $0.intersects(room) } ? nil : .init(middle: middle, isLow: isLow, size: size)
        }
        
        /// The buttons of a bar, and whatever else can be seen in it.
        private static func parts(in view: UIView) -> [UIView] {
            view.subviews.filter { !$0.isHidden && $0.alpha > 0.01 }.flatMap { part in
                let inner = part is UIControl ? [] : parts(in: part)
                return inner.isEmpty ? [part] : inner
            }
        }
        
        private static func bars(in view: UIView) -> [UIView] {
            guard !view.isHidden, view.alpha > 0.01 else { return [] }
            if view is UINavigationBar || view is WitlyTopBarMark.MarkView {
                return [view]
            }
            // What scrolls isn't a bar, and can have very many views.
            return view is UIScrollView ? [] : view.subviews.flatMap { bars(in: $0) }
        }
    }
}

/// Where the message is, for the page below it.
@Observable
final class WitlyNoticeRoom {
    static let shared = WitlyNoticeRoom()
    
    /// Whether the active message is about the connection. One that only fades still looks for its place, and that no longer counts.
    var isShown = false
    /// Its frame, and whether that is a place of ours. Only for the finger: no view may be built again when it moves.
    @ObservationIgnored var sign: CGRect?
    @ObservationIgnored var isInOurPlace = false
    /// Where Element has it, from the top of the window. Measured on what the message stands in, so the message can't change it.
    var usualTop: CGFloat?
    /// How much it takes below the bar. 0 while it is in the bar or where Element has it.
    var belowBar: CGFloat = 0
    
    /// How many pages on the screen make room, and how much of it there is. They take turns with the message, so that the two never lie on each
    /// other: it shows once there is room, and the page goes back once it is gone. **Only how it looks may depend on this, never its place.**
    fileprivate(set) var pages = 0
    fileprivate(set) var made: CGFloat = 0
    /// How long one waits for the other, a little longer than `elementDefault` can be seen.
    @ObservationIgnored var turn: Duration = ProcessInfo.isRunningTests ? .zero : .milliseconds(500)
    
    /// Whether it is "Syncing", which is often over after a moment. No page moves for that: it only makes room if the message stays for longer.
    @ObservationIgnored var mayBeShort = false
    @ObservationIgnored var patience: Duration = .milliseconds(1500)
    
    /// How much room the page has to make.
    var height: CGFloat {
        isShown ? belowBar : 0
    }
    
    /// Whether a message that needs this much isn't to be seen yet.
    func isWaiting(for height: CGFloat) -> Bool {
        pages > 0 && made < height - 0.5
    }
}

/// The page under it is the same one all the time, so a field in it keeps its text, its cursor and the keyboard.
private struct WitlyNoticeRoomModifier: ViewModifier {
    let background: Color
    let space: CGFloat
    let isPaused: Bool
    let room: WitlyNoticeRoom
    let taps: WitlyLateTaps
    
    /// Nil until the page is there. What it needs then moves nothing.
    @State private var made: CGFloat?
    /// In the window, below the bar.
    @State private var frame = CGRect.zero
    @State private var place = WitlyNoticeRoomMark.Place()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    func body(content: Content) -> some View {
        content
            .environment(\.witlyNoticeRoomHeight, height)
            .safeAreaInset(edge: .top, spacing: 0) {
                background
                    .frame(height: height)
                    .accessibilityHidden(true)
            }
            .background { WitlyNoticeRoomMark(place: place) }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .onAppear { room.pages += 1 }
            .onDisappear { room.pages -= 1 }
            .task(id: room.height) { await make(room.height) }
    }
    
    private var height: CGFloat {
        guard let made, made > 0 else { return 0 }
        return made + space
    }
    
    private func make(_ new: CGFloat) async {
        guard let old = made, old != new else {
            made = new
            room.made = new
            return
        }
        let turn = reduceMotion ? .zero : room.turn
        if new < old {
            // The message fades out first.
            try? await Task.sleep(for: turn)
            guard !Task.isCancelled else { return }
        }
        if old == 0, room.mayBeShort {
            try? await Task.sleep(for: room.patience)
            guard !Task.isCancelled else { return }
        }
        // It moves about as far as from one button to the next: a tap meant for "Cancel" would save. What lies over the page doesn't move.
        if !isPaused, !place.isUnderAnother {
            taps.stop(at: frame, for: WitlyRestTime.question)
        }
        withAnimation(reduceMotion ? nil : .elementDefault) { made = new }
        if new > old {
            try? await Task.sleep(for: turn)
            guard !Task.isCancelled else { return }
        }
        room.made = new
    }
}

extension View {
    /// For what all short messages stand in. Taps are for the page only while the one about the connection shows. It fades for a moment after
    /// that, and another one can be there already.
    func witlyForgetsConnectionNotice(unless indicator: UserIndicator?) -> some View {
        onChange(of: indicator?.id, initial: true) { _, id in
            WitlyNoticeRoom.shared.mayBeShort = id == WitlyConnectionNotice.syncingID
            WitlyNoticeRoom.shared.isShown = id.map(WitlyConnectionNotice.ids.contains) ?? false
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { WitlyNoticeRoom.shared.usualTop = $0 }
    }
    
    /// Moves the page down while the message about the connection stands below its bar, for one on which a field comes first. As it moves it
    /// takes no tap for a moment (`WitlyLateTaps`). On a page from the right the message only stands below the bar if the page does this.
    /// - Parameters:
    ///   - background: of the page. What scrolls goes behind it, and never behind the message.
    ///   - space: below the message, beside what the page has above its first part anyway.
    ///   - isPaused: while something lies over the page that doesn't move with it, such as a question. Taps count there.
    func witlyMakesRoomForConnectionNotice(on background: Color, space: CGFloat = 0, isPaused: Bool = false,
                                           room: WitlyNoticeRoom = .shared, taps: WitlyLateTaps = .shared) -> some View {
        modifier(WitlyNoticeRoomModifier(background: background, space: space, isPaused: isPaused, room: room, taps: taps))
    }
    
    /// Says that this is the top bar of its page, for one that has its own in place of the system's.
    func witlyIsTopBar() -> some View {
        background { WitlyTopBarMark() }
    }
}

extension EnvironmentValues {
    /// Whether Element's short message has 4 above and below its words instead of 10.
    @Entry var witlyIsLowNotice = false
    /// Whether Element's short message only fades. Sliding, it would lie on what is above or below its place.
    @Entry var witlyOnlyFadesNotice = false
    /// How much room the page around a view makes for the message about the connection now.
    @Entry var witlyNoticeRoomHeight: CGFloat = 0
}

/// Says where a page is that makes room for the message.
struct WitlyNoticeRoomMark: UIViewRepresentable {
    final class MarkView: UIView {
        static let all = NSHashTable<MarkView>.weakObjects()
    }
    
    final class Place {
        fileprivate weak var view: UIView?
        
        /// Whether a sheet, an alert or another page was presented over the page, and isn't on its way out.
        var isUnderAnother: Bool {
            guard let view else { return false }
            let page = sequence(first: view as UIResponder, next: \.next).lazy.compactMap { $0 as? UIViewController }.first
            // Also one that something around the page presents.
            return page?.presentedViewController.map { !$0.isBeingDismissed } ?? false
        }
    }
    
    let place: Place
    
    func makeUIView(context: Context) -> MarkView {
        let view = MarkView()
        view.isUserInteractionEnabled = false
        MarkView.all.add(view)
        place.view = view
        return view
    }
    
    func updateUIView(_ uiView: MarkView, context: Context) { }
}

struct WitlyTopBarMark: UIViewRepresentable {
    final class MarkView: UIView { }
    
    func makeUIView(context: Context) -> MarkView {
        let view = MarkView()
        view.isUserInteractionEnabled = false
        return view
    }
    
    func updateUIView(_ uiView: MarkView, context: Context) { }
}

/// Any short message of Element's. One about the connection gets its word and its place here, and both change when a page, a sheet or a
/// call opens or closes. Every other message is as Element has it.
struct WitlyConnectionNoticeView<Toast: View>: View {
    private let indicator: UserIndicator
    private let chats: WitlyInboxesOnScreen
    private let appWindow: () -> UIWindow?
    private let toast: (UserIndicator) -> Toast
    /// SwiftUI keeps it when another message takes the place of this one.
    @State private var spot: WitlyConnectionNotice.Spot?
    /// Of the copies, see `WitlyConnectionNotice.Sign`.
    @State private var size: CGSize?
    @State private var lowSize: CGSize?
    /// As it is drawn. Only for the page, which makes room for it.
    @State private var height: CGFloat = 0
    /// A line of the message, which has 10 above and below it.
    @ScaledMetric(relativeTo: .subheadline) private var line = 20
    /// The user's own, as what is smaller in its place is only set inside.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    init(indicator: UserIndicator,
         in chats: WitlyInboxesOnScreen = WitlyNoSignal.chats,
         appWindow: @escaping () -> UIWindow? = { WitlyConnectionNotice.appWindow },
         @ViewBuilder toast: @escaping (UserIndicator) -> Toast) {
        self.indicator = indicator
        self.chats = chats
        self.appWindow = appWindow
        self.toast = toast
        _spot = State(initialValue: WitlyConnectionNotice.ids.contains(indicator.id) ? .init(in: chats, appWindow: appWindow()) : nil)
    }
    
    private var isAboutConnection: Bool {
        WitlyConnectionNotice.ids.contains(indicator.id)
    }
    
    private func room(in place: WitlyConnectionNotice.Spot?) -> CGFloat {
        place?.room(for: height) ?? 0
    }
    
    private static func largestText(in place: WitlyConnectionNotice.Spot?) -> DynamicTypeSize {
        guard let place, !place.isOverChat else { return .accessibility5 }
        return largestText(isLow: place.isLow)
    }
    
    private static func largestText(isLow: Bool) -> DynamicTypeSize {
        isLow ? .xLarge : .xxxLarge
    }
    
    private var sign: WitlyConnectionNotice.Sign {
        var sign = WitlyConnectionNotice.Sign(usualTop: WitlyNoticeRoom.shared.usualTop, usualHeight: line + 20,
                                              isTextVeryLarge: dynamicTypeSize.isAccessibilitySize)
        sign.size = size ?? sign.size
        sign.lowSize = lowSize ?? sign.lowSize
        return sign
    }
    
    /// As large as its words, whatever room there is. It goes where the text size is still the user's own.
    private func copy(isLow: Bool, onSize: @escaping (CGSize) -> Void) -> some View {
        UserIndicatorToastView(indicator: WitlyConnectionNotice.worded(indicator, isOverChat: false))
            .dynamicTypeSize(...Self.largestText(isLow: isLow))
            .environment(\.witlyIsLowNotice, isLow)
            .fixedSize()
            .onGeometryChange(for: CGSize.self) { $0.size } action: { onSize($0) }
            .hidden()
    }
    
    private var newSpot: WitlyConnectionNotice.Spot? {
        .init(in: chats, sign: sign, appWindow: appWindow())
    }
    
    var body: some View {
        let place = isAboutConnection ? spot : nil
        let isWaiting = WitlyNoticeRoom.shared.isWaiting(for: room(in: place))
        toast(WitlyConnectionNotice.worded(indicator, isOverChat: place?.isOverChat == true))
            // In line with the X it has as much room as the bar, whose own words don't grow on either.
            .dynamicTypeSize(...Self.largestText(in: place))
            .environment(\.witlyIsLowNotice, place?.isLow == true)
            .environment(\.witlyOnlyFadesNotice, place != nil)
            .overlay {
                if ProcessInfo.isRunningUITests, isAboutConnection {
                    // VoiceOver hears of the connection in another way, so a test couldn't find the message.
                    Color.clear.accessibilityElement().accessibilityIdentifier("witly-connection-notice")
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            // It goes at once, as its new place has no room yet.
            .opacity(isWaiting ? 0 : 1)
            .animation(isWaiting ? nil : .elementDefault, value: isWaiting)
            .background {
                if isAboutConnection {
                    copy(isLow: false) { size = $0 }
                    copy(isLow: true) { lowSize = $0 }
                }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { WitlyNoticeRoom.shared.sign = $0 }
            // Only drawn there: nothing that is measured above moves with it, except for the finger.
            .offset(x: place?.sideways ?? 0, y: place?.down ?? 0)
            .onChange(of: isAboutConnection) {
                if isAboutConnection {
                    spot = newSpot
                }
            }
            .onChange(of: sign) {
                // Only now is it known how large it is. Over a chat that makes no difference. What is set here changes nothing in `sign`.
                if isAboutConnection, spot?.isOverChat == false, let newSpot {
                    spot = newSpot
                }
            }
            // From the start, as the last one may have left something else.
            .onChange(of: place != nil, initial: true) { WitlyNoticeRoom.shared.isInOurPlace = $1 }
            .onChange(of: room(in: place), initial: true) { WitlyNoticeRoom.shared.belowBar = $1 }
            // Nothing tells when another page or sheet opens, or a sheet is pulled up.
            .task(id: isAboutConnection ? sign : nil) {
                while isAboutConnection, !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(200))
                    let new = newSpot
                    // Once the name can be seen again the message is on its way out, and stays where it is until then.
                    guard new != spot, new != nil || !chats.isShown.value else { continue }
                    withAnimation(.elementDefault) { spot = new }
                }
            }
    }
}
