//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Compound
import SwiftUI

/// What Witly's bottom bar adds to a tab of Element's `NavigationTabCoordinator`, which only knows Compound's icons.
struct WitlyTab {
    enum Icon {
        /// The tab's own from Compound.
        case compound
        /// A still outline of Dub, filled when selected.
        case dub
        case picture(WitlyTabPicture)
    }
    
    var icon = Icon.compound
    /// From iOS 26 the bar shrinks while the user scrolls down. Not where something stands right above it.
    var shrinksBar = true
    /// Whether the page needs a gap below the bar of an upright iPad, which its own buttons would touch.
    var hasGapBelowBar = false
    /// Whether the tab shows more than its first page. The bar is only there on that one.
    var hasPushedPages: () -> Bool = { false }
    /// The user tapped the tab in the bar, maybe while it was selected already.
    var onTap: (() -> Void)?
}

extension NavigationTabCoordinator.TabDetails {
    @ViewBuilder
    func witlyIcon(isSelected: Bool) -> some View {
        switch witly?.icon {
        case .dub: Image(asset: isSelected ? Asset.witlyDubSolid : Asset.witlyDub)
        case .picture(let picture): WitlyTabPictureView(picture: picture)
        case .compound, nil: CompoundIcon(isSelected ? selectedIcon : icon)
        }
    }
}

extension View {
    /// Colours the selected tab like the rest of the app. The system hands this colour on to plain links on the pages.
    func witlyBarTint(isOn: Bool) -> some View {
        modifier(WitlyBarTint(isOn: isOn))
    }
}

extension View {
    /// Element's `backportTabBarMinimizeBehaviorOnScrollDown`, which a tab can turn off.
    @ViewBuilder
    func witlyBarShrinks(_ shrinks: Bool) -> some View {
        if #available(iOS 26, *) {
            tabBarMinimizeBehavior(shrinks ? .onScrollDown : .never)
        } else {
            self
        }
    }
}

private struct WitlyBarTint: ViewModifier {
    let isOn: Bool
    
    func body(content: Content) -> some View {
        content.tint(isOn ? WitlyBrand.colorScheme.accentText : nil)
    }
}

extension View {
    /// Moves the page down a little on an upright iPad, where Apple's bar reaches over the list of chats.
    @ViewBuilder
    func witlyGapBelowBar(isOn: Bool) -> some View {
        if isOn {
            modifier(WitlyGapBelowBar())
        } else {
            self
        }
    }
}

private struct WitlyGapBelowBar: ViewModifier {
    @Environment(\.tabViewHorizontalSizeClass) private var horizontalSizeClass
    @State private var isUpright = false
    
    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.top, horizontalSizeClass == .regular && isUpright ? 8 : 0)
            .onGeometryChange(for: Bool.self) { geometry in
                // With what the keyboard takes, which would otherwise make an upright iPad look as if it lay on its side.
                geometry.size.width < geometry.size.height + geometry.safeAreaInsets.top + geometry.safeAreaInsets.bottom
            } action: { isUpright = $0 }
    }
}

extension EnvironmentValues {
    /// The page is the first one of a tab, so there is nothing to close.
    @Entry var witlyIsInTab = false
}

/// Shows a coordinator as a tab of the bottom bar.
final class WitlyTabCoordinator: CoordinatorProtocol {
    let content: CoordinatorProtocol
    
    init(_ content: CoordinatorProtocol) {
        self.content = content
    }
    
    func start() {
        content.start()
    }
    
    func stop() {
        content.stop()
    }
    
    func toPresentable() -> AnyView {
        AnyView(content.toPresentable().environment(\.witlyIsInTab, true))
    }
}

// MARK: - The user's picture

/// The user's picture, round and in its own colours. A tab bar only takes finished images, so it is drawn here.
@Observable
final class WitlyTabPicture {
    static let side: CGFloat = 26
    
    private(set) var light = UIImage()
    private(set) var dark = UIImage()
    
    @ObservationIgnored private let mediaProvider: MediaProviderProtocol?
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var cancellable: AnyCancellable?
    
    init(profile: CurrentValuePublisher<UserProfile, Never>, mediaProvider: MediaProviderProtocol?) {
        self.mediaProvider = mediaProvider
        show(profile.value)
        cancellable = profile
            .removeDuplicates { $0.avatarURL == $1.avatarURL && $0.displayName == $1.displayName }
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.show($0) }
    }
    
    isolated deinit {
        loading?.cancel()
    }
    
    private func show(_ profile: UserProfile) {
        loading?.cancel()
        let initial = PlaceholderAvatarImage(name: profile.displayName, contentID: profile.id)
        guard let url = profile.avatarURL, let mediaProvider, let source = try? MediaSourceProxy(url: url, mimeType: nil) else {
            return draw(initial)
        }
        // The old picture stays until the new one is here.
        if light.size == .zero {
            draw(initial)
        }
        loading = Task { [weak self] in
            let size = CGSize(width: Self.side * 3, height: Self.side * 3)
            guard let image = try? await mediaProvider.loadImageRetryingOnReconnection(source, size: size).value, !Task.isCancelled else { return }
            self?.draw(Image(uiImage: image).resizable().scaledToFill())
        }
    }
    
    private func draw(_ picture: some View) {
        light = image(of: picture, in: .light)
        dark = image(of: picture, in: .dark)
    }
    
    private func image(of picture: some View, in colorScheme: ColorScheme) -> UIImage {
        let renderer = ImageRenderer(content: picture
            .frame(width: Self.side, height: Self.side)
            .clipShape(.circle)
            .environment(\.colorScheme, colorScheme))
        renderer.scale = 3
        return renderer.uiImage?.withRenderingMode(.alwaysOriginal) ?? UIImage()
    }
}

private struct WitlyTabPictureView: View {
    @Environment(\.colorScheme) private var colorScheme
    let picture: WitlyTabPicture
    
    var body: some View {
        Image(uiImage: colorScheme == .dark ? picture.dark : picture.light)
            .renderingMode(.original)
    }
}
