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
    /// The menu can open with a row right under the finger. That one counts only once the finger was somewhere else.
    @ObservationIgnored private var hasLeftStart = false
    
    /// - Parameter rowAt: for tests. Without it the rows are where `places` has them.
    init(rowAt: ((CGPoint) -> AnyHashable?)? = nil) {
        self.rowAt = rowAt
    }
    
    func began(at point: CGPoint) {
        start = point
        hasMoved = false
        hasLeftStart = false
    }
    
    func moved(to point: CGPoint) {
        guard let start else { return }
        if !hasMoved {
            guard max(abs(point.x - start.x), abs(point.y - start.y)) > WitlyFinger.slack else { return }
            hasMoved = true
        }
        let row = row(at: point)
        if !hasLeftStart {
            guard row != self.row(at: start) else { return }
            hasLeftStart = true
        }
        show(row)
    }
    
    private func row(at point: CGPoint) -> AnyHashable? {
        if let rowAt {
            rowAt(point)
        } else {
            places.row(at: point)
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
    
    /// What is behind the cell of a list that has the view, for a picture in which that cell is missing. Nil if nothing of the cell shows.
    /// - Returns: also where it is in the window.
    func pictureBehindCell(of id: AnyHashable) -> (picture: UIImage, frame: CGRect)? {
        guard let view = view(of: id), let window = view.window, let host = cellContent(around: view) else { return nil }
        var frame = host.convert(host.bounds, to: nil).intersection(window.bounds)
        if let list = sequence(first: host as UIView, next: \.superview).first(where: { $0 is UITableView }) as? UITableView {
            // Not below the bars, which would be missing.
            frame = frame.intersection(list.convert(list.bounds.inset(by: list.adjustedContentInset), to: nil))
        }
        guard !frame.isNull, frame.width > 0, frame.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        // It is blurred anyway.
        format.scale = 1
        format.opaque = true
        // It is back before the screen is drawn again, so it never blinks. `drawHierarchy` would only see it gone after that.
        let alpha = host.alpha
        host.alpha = 0
        defer { host.alpha = alpha }
        let picture = UIGraphicsImageRenderer(bounds: frame, format: format).image { renderer in
            UIColor(WitlyTokens.Chat.wall).resolvedColor(with: view.traitCollection).setFill()
            renderer.fill(frame)
            window.layer.render(in: renderer.cgContext)
        }
        return (picture, frame)
    }
    
    /// The end of what is in a cell of a list, without what lies over the list.
    func pictureOfEnd(of id: AnyHashable, maxHeight: CGFloat) -> UIImage? {
        guard let view = view(of: id), let host = cellContent(around: view) else { return nil }
        let frame = view.convert(view.bounds, to: host)
        let size = CGSize(width: frame.width, height: min(frame.height, maxHeight))
        guard size.width > 0, size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat(for: view.traitCollection)
        format.opaque = false
        let origin = CGPoint(x: -frame.minX, y: size.height - frame.maxY)
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            if host.bounds.height * format.scale > Self.highestDrawn {
                renderer.cgContext.translateBy(x: origin.x, y: origin.y)
                host.layer.render(in: renderer.cgContext)
            } else {
                host.drawHierarchy(in: .init(origin: origin, size: host.bounds.size), afterScreenUpdates: false)
            }
        }
    }
    
    /// In pixels. `drawHierarchy` draws nothing at all of a higher view, such as a very long message with larger text. Its layer still draws.
    private static let highestDrawn: CGFloat = 8192
    
    fileprivate func add(_ view: WitlyMenuPlace.PlaceView) {
        views.add(view)
    }
    
    private func cellContent(around view: UIView) -> UIView? {
        sequence(first: view, next: \.superview).first { $0.superview is UITableViewCell }
    }
    
    private func view(of id: AnyHashable) -> WitlyMenuPlace.PlaceView? {
        // A list keeps rows that were scrolled away, hidden and with the message they had. That message can be in another row by now.
        let found = views.allObjects.filter { view in
            view.id == id && view.window != nil && !sequence(first: view as UIView, next: \.superview).contains(where: \.isHidden)
        }
        return found.first(where: isInList) ?? found.first
    }
    
    /// Not in a row that is just fading out.
    private func isInList(_ view: UIView) -> Bool {
        let parents = sequence(first: view, next: \.superview)
        guard let cell = parents.first(where: { $0 is UITableViewCell }) as? UITableViewCell,
              let list = parents.first(where: { $0 is UITableView }) as? UITableView else { return false }
        return list.indexPath(for: cell) != nil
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
