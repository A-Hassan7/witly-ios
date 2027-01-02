//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import ObjectiveC
import SwiftUI

/// A screen shown on made-up data, without a server or an account. Start a debug build in the simulator with
/// `UI_TESTS_SCREEN=witlyMadeUp WITLY_SCREEN=<name>`, see `AGENTS.md` §13.
///
/// For a new screen, add a file with a subclass to `Screens/`. It is found by itself, so there is no list to add it to.
class WitlyMadeUpScreen {
    struct Context {
        let navigationRootCoordinator: NavigationRootCoordinator
        let windowManager: SecureWindowManagerProtocol
        let appSettings: AppSettings
        let analytics: AnalyticsServiceProtocol
        let userIndicatorController: UserIndicatorControllerProtocol
    }
    
    /// For `WITLY_SCREEN`. No two screens may have the same.
    class var name: String {
        fatalError("\(self) has no name")
    }
    
    /// What Witly's services answer, by method and path. Merge with those of `super` to add some or to change them.
    var answers: [String: WitlyMadeUpAnswer] {
        WitlyMadeUp.answers
    }
    
    /// The screen. Not used by one that overrides `start`.
    var view: AnyView {
        AnyView(EmptyView())
    }
    
    required init() { }
    
    /// Nil if the screen has put itself into the navigation, as the whole app does.
    func start(in context: Context) -> CoordinatorProtocol? {
        WitlyMadeUpCoordinator(view: view)
    }
    
    /// Every subclass, by name.
    static let all: [WitlyMadeUpScreen.Type] = {
        // Only those of the app: some of the system's classes can't be looked at.
        var count: UInt32 = 0
        guard let image = class_getImageName(WitlyMadeUpScreen.self), let names = objc_copyClassNamesForImage(image, &count) else { return [] }
        defer { free(names) }
        return (0..<Int(count)).compactMap { objc_lookUpClass(names[$0]) }
            .filter { isScreen($0) }
            .compactMap { $0 as? WitlyMadeUpScreen.Type }
            .sorted { $0.name < $1.name }
    }()
    
    /// Shows the one that `WITLY_SCREEN` asks for, or the whole app.
    static func startRequested(in context: Context) -> CoordinatorProtocol? {
        WitlyCompoundHook().configure()
        // `WITLY_LATE_ANSWERS=1` leaves it out, to see what a late tap does without it.
        if ProcessInfo.witlySetting("WITLY_LATE_ANSWERS") != "1" {
            WitlySystemQuestions.takeNoLateTaps()
        }
        // Element's UI test mode turns them off.
        UIView.setAnimationsEnabled(true)
        
        let name = ProcessInfo.witlySetting("WITLY_SCREEN") ?? WitlyMadeUpAppScreen.name
        guard let screen = all.first(where: { $0.name == name })?.init() else {
            return WitlyMadeUpCoordinator(view: AnyView(Text("There is no screen \(name). There are: \(all.map(\.name).joined(separator: ", "))").padding()))
        }
        let answers = screen.answers
        WitlyMadeUpServer.answers.withLock { $0 = answers }
        showConnectionNoticeIfAsked(with: context.userIndicatorController)
        return screen.start(in: context)
    }
    
    /// With `WITLY_NOTICE=1` Element's "Offline" shows all the time, on any screen. With `WITLY_NOTICE=comesAndGoes` it is there for 10
    /// seconds and away for 10, from the 10th on, so that a test sees what moves.
    private static func showConnectionNoticeIfAsked(with controller: UserIndicatorControllerProtocol) {
        guard let setting = ProcessInfo.witlySetting("WITLY_NOTICE"), setting != "0" else { return }
        let notice = UserIndicator(id: "io.element.elementx.reachability.notification", title: L10n.commonOffline, persistent: true)
        Task {
            while true {
                if setting == "comesAndGoes" {
                    try? await Task.sleep(for: .seconds(10))
                }
                controller.submitIndicator(notice, delay: nil)
                guard setting == "comesAndGoes" else { return }
                try? await Task.sleep(for: .seconds(10))
                controller.retractIndicatorWithId(notice.id)
            }
        }
    }
    
    /// Gives them the user's colour, for buttons that are only text. The app has it before it makes its windows, but here they
    /// are made first. With `WITLY_DARK=1` they are dark and with `WITLY_DARK=0` light, whatever the simulator is set to.
    /// `WITLY_LARGEST=1` gives them the largest text, for pictures from where the simulator's own can't be set.
    static func prepare(_ windows: [UIWindow]) {
        guard ProcessInfo.showsWitlyMadeUp else { return }
        WitlyCompoundHook().configure()
        let isDark = ProcessInfo.witlySetting("WITLY_DARK").map { $0 == "1" }
        for window in windows {
            window.tintColor = .compound.textActionPrimary
            if WitlyRedesign.isOn("WITLY_LARGEST") {
                window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
            }
            if let isDark {
                window.overrideUserInterfaceStyle = isDark ? .dark : .light
            }
        }
    }
    
    private static func isScreen(_ candidate: AnyClass) -> Bool {
        var next: AnyClass? = class_getSuperclass(candidate)
        while let current = next {
            if current == WitlyMadeUpScreen.self {
                return true
            }
            next = class_getSuperclass(current)
        }
        return false
    }
}

private final class WitlyMadeUpCoordinator: CoordinatorProtocol {
    private let view: AnyView
    
    init(view: AnyView) {
        self.view = view
    }
    
    func toPresentable() -> AnyView {
        view
    }
}

extension View {
    /// With `WITLY_SHEET=1` this page is in a sheet, as the app also shows it. Only there a slow drag presses a button that isn't steady.
    func witlyMadeUpSheetIfAsked() -> AnyView {
        ProcessInfo.witlySetting("WITLY_SHEET") == "1" ? AnyView(WitlyMadeUpSheet { _ in self }) : AnyView(self)
    }
}

/// A sheet by itself, which a button in it closes, so that a test sees when one was pressed.
struct WitlyMadeUpSheet<Content: View>: View {
    var background = WitlyTokens.paper
    /// Gets what closes it.
    @ViewBuilder let content: (@escaping () -> Void) -> Content
    
    @State private var isOpen = true
    
    var body: some View {
        background.ignoresSafeArea()
            .sheet(isPresented: $isOpen) {
                content { isOpen = false }
            }
    }
}
#endif
