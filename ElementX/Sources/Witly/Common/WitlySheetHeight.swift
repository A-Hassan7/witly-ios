//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// For a sheet that is as high as its content, in place of `presentationDetents`. If the content doesn't fit on the screen the sheet
    /// is a usual large one, so what is in it has to scroll.
    ///
    /// On iOS 27.3 the app stopped answering for good when a finger moved in a sheet that asked for more height than a small iPhone has, and
    /// so scrolled. A large one that scrolls has no such fault, and neither has one that is high enough for its content. iOS 27.0 has it in none.
    ///
    /// An iPhone on its side makes a page of every sheet, without a grabber, and nothing shows how to close it. With this it stays a sheet
    /// at the lower edge, with a strip of what is behind it above.
    /// - Parameters:
    ///   - height: that of all the content, with what stands above and below the scroll view. Nil if only `others` count.
    ///   - others: more heights, or those of a sheet that isn't as high as its content.
    ///   - standsLowOnItsSide: false for one that needs all of the height there and has a way out that shows without scrolling.
    ///   - isPopover: for what is in a `popover`, which has to stay a sheet on an iPhone.
    func witlySheetHeight(_ height: CGFloat?, or others: Set<PresentationDetent> = [], selection: Binding<PresentationDetent>? = nil,
                          standsLowOnItsSide: Bool = true, isPopover: Bool = false) -> some View {
        modifier(WitlySheetHeightModifier(height: height, others: others, selection: selection, standsLowOnItsSide: standsLowOnItsSide,
                                          isPopover: isPopover))
    }
}

/// The height a sheet takes from its content.
///
/// A sheet on iOS 26 or newer is narrower while it is low than when it is high. So its height decides its width, the width where the
/// lines break, and the lines its height: two heights could take turns, each the reason for the other. This stops that. Whether it is part
/// of the fault above isn't known.
nonisolated struct WitlySheetHeight: Equatable {
    /// How long a height counts as one it has just had.
    static let memory: Duration = .milliseconds(500)
    
    private struct Earlier: Equatable {
        let height: CGFloat
        var time: ContinuousClock.Instant
    }
    
    private(set) var value: CGFloat?
    private var earlier = [Earlier]()
    
    /// Whole points, so that a rounding doesn't count as a change. It doesn't go back down to a height it has just had, as that is how two take turns:
    /// the higher one stays, where nothing is cut.
    mutating func want(_ height: CGFloat, at time: ContinuousClock.Instant) {
        let wanted = height.rounded(.up)
        guard let value else {
            value = wanted
            return
        }
        earlier.removeAll { time - $0.time > Self.memory }
        guard wanted > value || value - wanted > 1 else { return }
        if wanted < value, let index = earlier.firstIndex(where: { abs($0.height - wanted) <= 1 }) {
            earlier[index].time = time
            return
        }
        earlier.append(.init(height: value, time: time))
        self.value = wanted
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
    
    func fits(_ height: CGFloat) -> Bool {
        height <= windowHeight - topInset - bottomInset - Self.spare
    }
    
    /// - Parameter height: what the content needs, or nil if it doesn't matter.
    func detents(for height: CGFloat?, or others: Set<PresentationDetent>, standsLowOnItsSide: Bool) -> Set<PresentationDetent> {
        if isOnItsSide, standsLowOnItsSide {
            return [.height(min(height ?? .infinity, highestOnItsSide))]
        }
        guard let height else { return others.isEmpty ? [.large] : others }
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
    
    @State private var keeper = Keeper()
    /// Nil until the sheet is in a window.
    @State private var room: WitlySheetRoom?
    
    func body(content: Content) -> some View {
        let room = room ?? .current
        let detents = room.detents(for: keeper.settled(height), or: others, standsLowOnItsSide: standsLowOnItsSide)
        let _ = WitlyTrial.log("wanted \(height ?? -1) room \(room) detents \(detents)")
        sheet(content, detents: detents)
            .presentationCompactAdaptation(adaptation)
            .background {
                WitlySheetRoomReader { new in
                    if new != self.room ?? .current {
                        self.room = new
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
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
    
    /// Not observed: a new height is known while the sheet is laid out, and must not lay it out once more.
    private final class Keeper {
        private var height = WitlySheetHeight()
        
        func settled(_ wanted: CGFloat?) -> CGFloat? {
            guard let wanted else { return nil }
            height.want(wanted, at: .now)
            return height.value
        }
    }
}

/// Tells how much room the window has, also after the iPhone was turned.
private struct WitlySheetRoomReader: UIViewRepresentable {
    let onChange: (WitlySheetRoom) -> Void
    
    func makeUIView(context: Context) -> Reader {
        Reader()
    }
    
    func updateUIView(_ reader: Reader, context: Context) {
        reader.onChange = onChange
    }
    
    final class Reader: UIView {
        var onChange: ((WitlySheetRoom) -> Void)?
        private var last: WitlySheetRoom?
        
        override func didMoveToWindow() {
            super.didMoveToWindow()
            read()
        }
        
        override func layoutSubviews() {
            super.layoutSubviews()
            read()
        }
        
        private func read() {
            guard let window else { return }
            let room = WitlySheetRoom(window)
            guard room != last else { return }
            last = room
            // SwiftUI may be laying out just now.
            Task { onChange?(room) }
        }
    }
}

// TRIAL ONLY, never to be merged.
enum WitlyTrial {
    static let names = Set((ProcessInfo.processInfo.environment["WITLY_TRIAL"] ?? "").split(separator: ",").map(String.init))
    static var lines = 0
    
    static func log(_ text: @autoclosure () -> String) {
        guard names.contains("log"), lines < 400 else { return }
        lines += 1
        NSLog("%@", "TRIAL \(lines) \(text())")
    }
}

extension View {
    /// Leaves the change out if WITLY_TRIAL names it.
    @ViewBuilder
    func trial(_ name: String, _ change: (Self) -> some View) -> some View {
        if WitlyTrial.names.contains(name) { self } else { change(self) }
    }
    
    /// Makes the change only if WITLY_TRIAL names it.
    @ViewBuilder
    func trialOnly(_ name: String, _ change: (Self) -> some View) -> some View {
        if WitlyTrial.names.contains(name) { change(self) } else { self }
    }
    
    func trialLog() -> some View {
        trialOnly("log") {
            $0.onScrollGeometryChange(for: String.self) {
                "offset \($0.contentOffset.y) content \($0.contentSize.height) container \($0.containerSize.height) insets \($0.contentInsets.top)/\($0.contentInsets.bottom)"
            } action: { WitlyTrial.log("scroll \($1)") }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { WitlyTrial.log("frame \($0)") }
        }
    }
}
