//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The finger that opened a menu by holding something, until it lifts: it can slide to a row and choose it there. `WitlyFinger.follow(_:)`
/// tells it of the finger, and `WitlyMenuCard` shows the row and does what was chosen.
///
/// Only this finger chooses by lifting. One that comes down on the open menu presses its buttons, which a slow drag never does.
@Observable
final class WitlyMenuSlide {
    /// The row under the finger.
    private(set) var highlighted: AnyHashable?
    
    /// Where the rows are on the screen.
    @ObservationIgnored let places = WitlyMenuPlaces()
    @ObservationIgnored var onChoose: ((AnyHashable) -> Void)?
    
    @ObservationIgnored private let rowAt: ((CGPoint) -> AnyHashable?)?
    @ObservationIgnored private var start: CGPoint?
    /// A finger that only held may shake a little, and the menu can open right under it.
    @ObservationIgnored private var hasMoved = false
    
    /// - Parameter rowAt: for tests. Without it the rows are where `places` has them.
    init(rowAt: ((CGPoint) -> AnyHashable?)? = nil) {
        self.rowAt = rowAt
    }
    
    func began(at point: CGPoint) {
        start = point
        hasMoved = false
    }
    
    func moved(to point: CGPoint) {
        guard let start else { return }
        if !hasMoved {
            guard max(abs(point.x - start.x), abs(point.y - start.y)) > WitlyFinger.slack else { return }
            hasMoved = true
        }
        if let rowAt {
            show(rowAt(point))
        } else {
            show(places.row(at: point))
        }
    }
    
    /// Chooses the row under the finger. Beside the rows, and where it held, the menu stays open.
    func ended() {
        let chosen = highlighted
        cancelled()
        if let chosen {
            onChoose?(chosen)
        }
    }
    
    /// Something else took the finger. That chooses nothing.
    func cancelled() {
        start = nil
        show(nil)
    }
    
    /// By itself only for pictures.
    func show(_ row: AnyHashable?) {
        if highlighted != row {
            highlighted = row
        }
    }
}

/// Where views are on the screen, asked only when it matters: rows of a menu, and the chats of the inbox.
final class WitlyMenuPlaces {
    private let views = NSHashTable<WitlyMenuPlace.PlaceView>.weakObjects()
    
    /// In the coordinates of the window.
    func frame(of id: AnyHashable) -> CGRect? {
        view(of: id).map { $0.convert($0.bounds, to: nil) }
    }
    
    /// Not one that is scrolled out of sight, or a red one whose words can't be read.
    func row(at point: CGPoint) -> AnyHashable? {
        views.allObjects.first { view in
            guard view.window != nil, view.convert(view.bounds, to: nil).contains(point), view.title?.canBeRead != false else { return false }
            guard let list = sequence(first: view as UIView, next: \.superview).first(where: { $0 is UIScrollView }) else { return true }
            return list.convert(list.bounds, to: nil).contains(point)
        }?.id
    }
    
    /// What the window shows now, for the back of a menu. It stays on this iPhone, and goes with the menu.
    func picture(around id: AnyHashable) -> UIImage? {
        guard let window = view(of: id)?.window else { return nil }
        let format = UIGraphicsImageRendererFormat()
        // It is blurred anyway.
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
    }
    
    func window(of id: AnyHashable) -> UIWindow? {
        view(of: id)?.window
    }
    
    /// The end of what is in a cell of a list, without what lies over the list.
    func pictureOfEnd(of id: AnyHashable, maxHeight: CGFloat) -> UIImage? {
        guard let view = view(of: id), let host = sequence(first: view as UIView, next: \.superview).first(where: { $0.superview is UITableViewCell }) else { return nil }
        let frame = view.convert(view.bounds, to: host)
        let size = CGSize(width: frame.width, height: min(frame.height, maxHeight))
        guard size.width > 0, size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat(for: view.traitCollection)
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            host.drawHierarchy(in: .init(x: -frame.minX, y: size.height - frame.maxY, width: host.bounds.width, height: host.bounds.height),
                               afterScreenUpdates: false)
        }
    }
    
    fileprivate func add(_ view: WitlyMenuPlace.PlaceView) {
        views.add(view)
    }
    
    private func view(of id: AnyHashable) -> WitlyMenuPlace.PlaceView? {
        views.allObjects.first { $0.id == id && $0.window != nil }
    }
}

/// In the background of a view that `WitlyMenuPlaces` is to find.
struct WitlyMenuPlace: UIViewRepresentable {
    let id: AnyHashable
    let places: WitlyMenuPlaces
    
    func makeUIView(context: Context) -> PlaceView {
        let view = PlaceView()
        view.isUserInteractionEnabled = false
        return view
    }
    
    func updateUIView(_ view: PlaceView, context: Context) {
        view.id = id
        view.title = context.environment.witlyButtonTitle
        places.add(view)
    }
    
    final class PlaceView: UIView {
        var id: AnyHashable?
        /// Only of a red row.
        var title: WitlyButtonTitle?
    }
}
