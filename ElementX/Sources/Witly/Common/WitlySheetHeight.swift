//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// For a sheet that is as high as its content, in place of `presentationDetents`. If the content doesn't fit on the screen the sheet
    /// is a usual large one, so what is in it has to scroll.
    ///
    /// What is in it always bounces, also if it fits, which is how iOS does it by itself. **Never `.scrollBounceBehavior(.basedOnSize)` in a
    /// sheet**, however high: on an iPhone SE with iOS 27.3 one slow pull up stopped the app for good. As the pulled sheet went back, its scroll view
    /// got an inset at the top and lost it again, without end. iOS 27.0 doesn't do that. SwiftLint refuses it (`witly_sheet_bounce`).
    ///
    /// An iPhone on its side makes a page of every sheet, without a grabber, and nothing shows how to close it. With this it stays a sheet
    /// at the lower edge, with a strip of what is behind it above.
    /// - Parameters:
    ///   - height: that of all the content, with what stands above and below the scroll view. Nil if only `others` count.
    ///   - others: more heights, or those of a sheet that isn't as high as its content.
    ///   - standsLowOnItsSide: false for one that needs all of the height there and has a way out that shows without scrolling.
    ///   - isPopover: for what is in a `popover`, which has to stay a sheet on an iPhone.
    ///   - isChecked: gives the sheet its height through UIKit where SwiftUI didn't (`WitlySheetHeightCheck`). For a sheet with no `others`.
    func witlySheetHeight(_ height: CGFloat?, or others: Set<PresentationDetent> = [], selection: Binding<PresentationDetent>? = nil,
                          standsLowOnItsSide: Bool = true, isPopover: Bool = false, isChecked: Bool = false) -> some View {
        modifier(WitlySheetHeightModifier(height: height, others: others, selection: selection, standsLowOnItsSide: standsLowOnItsSide,
                                          isPopover: isPopover, isChecked: isChecked))
    }
}

extension View {
    /// The height of the navigation bar of a sheet, for one that is as high as its content. **Never take `safeAreaInsets.top` for it as it is:**
    /// a pull can lift a high sheet over the status bar, and then that is more than the bar. Taken into the height of the sheet it changes
    /// the sheet while the sheet is being pulled. A page that did that stopped the app on an iPhone SE with iOS 27.3.
    func witlyReadsSheetBar(_ height: Binding<CGFloat>) -> some View {
        modifier(WitlySheetBarModifier(height: height))
    }
    
    /// How much room the window has for this sheet, also after the iPhone was turned. Until it is known it is nil, and `WitlySheetRoom.current` is used.
    func witlyReadsSheetRoom(_ room: Binding<WitlySheetRoom?>) -> some View {
        background {
            WitlySheetRoomReader(used: room.wrappedValue ?? .current) { room.wrappedValue = $0 }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// The height of a navigation bar, from what the bar and all else keep free at the top.
nonisolated struct WitlySheetBar: Equatable {
    struct Reading: Equatable {
        var height: CGFloat
        /// The bar is lower there.
        var isOnItsSide = false
    }
    
    private var kept: Reading?
    
    var height: CGFloat {
        kept?.height ?? 0
    }
    
    /// The bar is the least that was ever kept free. All else only comes on top.
    mutating func read(_ new: Reading) {
        guard new.height > 0 else { return }
        if let kept, kept.isOnItsSide == new.isOnItsSide, kept.height <= new.height { return }
        kept = new
    }
}

private struct WitlySheetBarModifier: ViewModifier {
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Binding var height: CGFloat
    
    @State private var keeper = Keeper()
    
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: WitlySheetBar.Reading.self) { [verticalSizeClass] geometry in
                .init(height: geometry.safeAreaInsets.top, isOnItsSide: verticalSizeClass == .compact)
            } action: { reading in
                keeper.bar.read(reading)
                // Even the same height again would lay out the sheet once more.
                if height != keeper.bar.height {
                    height = keeper.bar.height
                }
            }
    }
    
    private final class Keeper {
        var bar = WitlySheetBar()
    }
}

/// Whether a sheet is a large one, so that it can't be low and large in turn without end. A low sheet on iOS 26 or newer is a little narrower
/// than a large one. So near the limit the same words can need one line more in the low one, which makes it large, where they fit again.
nonisolated struct WitlySheetLimit: Equatable {
    /// How much of the room the content of a large sheet may need for the sheet to be low again. Another width never changes a height that much, so
    /// only other content does, such as a page with less in it.
    static let share: CGFloat = 0.75
    
    /// The room in which the sheet is large. When the iPhone is turned it starts anew.
    private var largeIn: WitlySheetRoom?
    
    /// - Returns: what the sheet asks for: the height, or no end of it for a large one.
    mutating func settled(_ height: CGFloat, in room: WitlySheetRoom) -> CGFloat {
        let highest = largeIn == room ? room.highest * Self.share : room.highest
        largeIn = height.rounded(.up) > highest ? room : nil
        return largeIn == nil ? height : .infinity
    }
}

/// The room for a sheet. It comes from the window alone, so no sheet can change it.
nonisolated struct WitlySheetRoom: Equatable {
    /// A sheet less than this below the status bar is a large one. More than iOS needs, as it doesn't say how high a sheet can be at most.
    static let spare: CGFloat = 40
    /// What shows of the page behind above a sheet on an iPhone on its side.
    static let strip: CGFloat = 44
    
    var windowHeight: CGFloat
    var topInset: CGFloat = 0
    /// iOS adds it to the height that a sheet asks for.
    var bottomInset: CGFloat = 0
    /// An iPhone. An iPad has room for a sheet either way.
    var isOnItsSide = false
    
    /// How high a sheet can be without being a large one.
    var highest: CGFloat {
        windowHeight - topInset - bottomInset - Self.spare
    }
    
    func fits(_ height: CGFloat) -> Bool {
        height <= highest
    }
    
    /// Whether an iPhone on its side can't show all of a sheet at once. Its buttons then come after the last sentence and scroll with the text, as
    /// above fixed ones there is room for little of it. Never so upright and on an iPad.
    /// - Parameters:
    ///   - height: what the content needs, with its buttons.
    ///   - isPage: for a sheet that takes the whole screen there, without the strip above.
    func cutsOnItsSide(_ height: CGFloat, isPage: Bool = false) -> Bool {
        isOnItsSide && height.rounded(.up) > (isPage ? max(0, windowHeight - topInset - bottomInset) : highestOnItsSide)
    }
    
    /// - Parameter height: what the content needs, or nil if it doesn't matter.
    func detents(for height: CGFloat?, or others: Set<PresentationDetent>, standsLowOnItsSide: Bool) -> Set<PresentationDetent> {
        if isOnItsSide, standsLowOnItsSide {
            return [.height(min(height?.rounded(.up) ?? .infinity, highestOnItsSide))]
        }
        guard let height = height?.rounded(.up) else { return others.isEmpty ? [.large] : others }
        // The others are left out too: each would be lower than what is in it.
        return fits(height) ? others.union([.height(height)]) : [.large]
    }
    
    private var highestOnItsSide: CGFloat {
        max(0, windowHeight - bottomInset - Self.strip)
    }
}

extension WitlySheetRoom {
    init(_ window: UIWindow) {
        self.init(windowHeight: window.bounds.height, topInset: window.safeAreaInsets.top, bottomInset: window.safeAreaInsets.bottom,
                  isOnItsSide: window.traitCollection.verticalSizeClass == .compact)
    }
    
    /// The same for a sheet that UIKit presents. It also needs `prefersEdgeAttachedInCompactHeight`.
    func detent(for height: CGFloat) -> UISheetPresentationController.Detent {
        let height = height.rounded(.up)
        if isOnItsSide {
            let low = min(height, highestOnItsSide)
            return .custom { _ in low }
        }
        return fits(height) ? .custom { _ in height } : .large()
    }
    
    /// That of the window in use, until the sheet is in one.
    static var current: WitlySheetRoom {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let window = scene?.keyWindow ?? scene?.windows.first else { return .init(windowHeight: .infinity) }
        return .init(window)
    }
}

private struct WitlySheetHeightModifier: ViewModifier {
    let height: CGFloat?
    let others: Set<PresentationDetent>
    let selection: Binding<PresentationDetent>?
    let standsLowOnItsSide: Bool
    let isPopover: Bool
    let isChecked: Bool
    
    @State private var keeper = Keeper()
    /// Nil until the sheet is in a window.
    @State private var room: WitlySheetRoom?
    
    func body(content: Content) -> some View {
        let room = room ?? .current
        let height = height.map { keeper.limit.settled($0, in: room) }
        let detents = room.detents(for: height, or: others, standsLowOnItsSide: standsLowOnItsSide)
        sheet(content, detents: detents)
            // Said here too, as a sheet takes over what the page behind it has.
            .scrollBounceBehavior(.automatic)
            .presentationCompactAdaptation(adaptation)
            .background {
                WitlySheetRoomReader(used: room) { self.room = $0 }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .background {
                if isChecked, let height {
                    WitlySheetHeightCheck(height: height)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
    
    private var adaptation: PresentationAdaptation {
        guard standsLowOnItsSide else { return .automatic }
        // With none, a popover would be one on an iPhone too.
        return isPopover ? .sheet : .none
    }
    
    /// A sheet has a selection or none for as long as it is there.
    @ViewBuilder
    private func sheet(_ content: Content, detents: Set<PresentationDetent>) -> some View {
        if let selection {
            content.presentationDetents(detents, selection: .init {
                detents.contains(selection.wrappedValue) ? selection.wrappedValue : detents.first ?? .large
            } set: {
                // Not the one of an iPhone on its side, so that it is as before when the iPhone stands again.
                if others.contains($0) {
                    selection.wrappedValue = $0
                }
            })
        } else {
            content.presentationDetents(detents)
        }
    }
    
    /// Not observed: what it remembers comes from laying out the sheet, and must not lay it out once more.
    private final class Keeper {
        var limit = WitlySheetLimit()
    }
}

/// Tells how much room the window has when it isn't what the sheet was laid out for, such as after the iPhone was turned.
private struct WitlySheetRoomReader: UIViewRepresentable {
    /// What the sheet was laid out for.
    let used: WitlySheetRoom
    let onChange: (WitlySheetRoom) -> Void
    
    func makeUIView(context: Context) -> Reader {
        Reader()
    }
    
    func updateUIView(_ reader: Reader, context: Context) {
        reader.used = used
        reader.onChange = onChange
        reader.read()
    }
    
    final class Reader: UIView {
        var used: WitlySheetRoom?
        var onChange: ((WitlySheetRoom) -> Void)?
        
        override init(frame: CGRect) {
            super.init(frame: frame)
            // While the iPhone turns, the size of the window and its size class don't change at the same time.
            registerForTraitChanges([UITraitVerticalSizeClass.self]) { (reader: Reader, _) in
                reader.read()
            }
        }
        
        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
        
        override func didMoveToWindow() {
            super.didMoveToWindow()
            read()
        }
        
        override func layoutSubviews() {
            super.layoutSubviews()
            read()
        }
        
        func read() {
            guard let window, WitlySheetRoom(window) != used else { return }
            // SwiftUI may be laying out just now, and the window may still be turning.
            Task { [weak self] in
                guard let self, let window = self.window else { return }
                let room = WitlySheetRoom(window)
                if room != used {
                    onChange?(room)
                }
            }
        }
    }
}

/// Compares how high the sheet is with what it asked for, once iOS has brought it up and after each change, and sets it if SwiftUI didn't. From
/// Ask Witly SwiftUI kept the height that the sheet started with, whatever was asked for later.
private struct WitlySheetHeightCheck: UIViewControllerRepresentable {
    /// No end of it for a large sheet.
    let height: CGFloat
    
    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }
    
    func updateUIViewController(_ controller: Controller, context: Context) {
        guard controller.height != height else { return }
        controller.height = height
        controller.checkSoon()
    }
    
    final class Controller: UIViewController {
        var height: CGFloat?
        private var checking: Task<Void, Never>?
        
        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
        }
        
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            checkSoon()
        }
        
        /// SwiftUI may be laying out just now, and passes the height on only after that.
        func checkSoon() {
            checking?.cancel()
            checking = Task { [weak self] in
                await Task.yield()
                guard !Task.isCancelled else { return }
                self?.check()
            }
        }
        
        private func check() {
            // Nothing is presented but the outermost one, so only that surely has the right sheet.
            let outermost: UIViewController = sequence(first: self as UIViewController, next: \.parent).reduce(self) { $1 }
            // A page says a height below 0 until its parts are measured.
            guard let height, height > 0, let window = view.window, let sheet = outermost.sheetPresentationController else { return }
            let page = sheet.presentedViewController
            // What changes on the way up is lost.
            if let coordinator = page.transitionCoordinator {
                coordinator.animate(alongsideTransition: nil) { [weak self] _ in self?.checkSoon() }
                return
            }
            // Then `viewDidAppear` is still to come.
            guard !page.isBeingPresented, !page.isBeingDismissed else { return }
            let room = WitlySheetRoom(window)
            // There a sheet that is checked is a large one, which it is from the start.
            guard !room.isOnItsSide else { return }
            // iOS adds the room of the home indicator, but not with the keyboard.
            let (full, inner) = (page.view.bounds.height, page.view.bounds.height - page.view.safeAreaInsets.bottom)
            let wanted = height.rounded(.up)
            let isRight = room.fits(wanted) ? abs(inner - wanted) <= 1 || abs(full - wanted) <= 1 : inner > room.highest
            guard !isRight else { return }
            WitlyLog.info("sheet: \(inner) high in place of \(wanted)")
            sheet.animateChanges {
                sheet.detents = [room.detent(for: height)]
            }
        }
    }
}
