//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// Everything that can be tapped, and what came through while `WitlyLateTaps` stops taps. For `WitlyLateTapsUITests`. `WITLY_PLACE` is `page`,
/// `sheet`, `cover`, `leaving` or `asking`, and `WITLY_TIME` is for how many milliseconds.
final class WitlyMadeUpLateTapsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "lateTaps"
    }
    
    override var view: AnyView {
        switch ProcessInfo.witlySetting("WITLY_PLACE") {
        case "sheet": AnyView(WitlyMadeUpSheet { _ in LateTapsPage() })
        case "cover": AnyView(Cover())
        case "leaving": AnyView(Leaving())
        default: AnyView(LateTapsPage())
        }
    }
    
    private struct Cover: View {
        @State private var isOpen = true
        
        var body: some View {
            Color.gray.fullScreenCover(isPresented: $isOpen) { LateTapsPage() }
        }
    }
}

/// A page that goes while the card of its question fades. What came through stands here only once it has gone.
private struct Leaving: View {
    @State private var count = 0
    @State private var isHere = true
    
    var body: some View {
        if isHere {
            Page { count += 1 } onLeave: { isHere = false }
        } else {
            VStack(spacing: 24) {
                Text("through \(count)")
                    .accessibilityIdentifier("late-state")
                Button("Beside") { count += 1 }
                    .accessibilityIdentifier("late-beside")
            }
        }
    }
    
    private struct Page: View {
        let onCount: () -> Void
        let onLeave: () -> Void
        
        @State private var question: WitlyQuestion?
        
        var body: some View {
            Button("Ask") {
                question = .init(id: "late", title: "Count this?", message: "The page goes meanwhile.",
                                 answers: [.init(title: "Count", action: onCount)], wayOut: .init(title: "Cancel"))
            }
            .accessibilityIdentifier("late-ask")
            .onChange(of: question == nil) { _, isAnswered in
                guard isAnswered else { return }
                Task {
                    try? await Task.sleep(for: WitlyQuestionFade.time / 3)
                    onLeave()
                }
            }
            .witlyQuestion($question)
        }
    }
}

private struct LateTapsPage: View {
    private enum Kind: String, CaseIterable {
        case button, gesture, uikit, toggle, menu
    }
    
    /// How many taps came through.
    @State private var count = 0
    /// How often a button looked pressed.
    @State private var pressedCount = 0
    @State private var isOn = false
    @State private var question: WitlyQuestion?
    @State private var hasAskedAgain = false
    @State private var offset: CGFloat = 0
    /// Of the rows, in the window.
    @State private var place = CGRect.zero
    /// When each finger went down, by its own time.
    @State private var downs: [TimeInterval] = []
    
    private var time: Duration {
        ProcessInfo.witlySetting("WITLY_TIME").flatMap { Int($0) }.map { .milliseconds($0) } ?? WitlyRestTime.question
    }
    
    var body: some View {
        ElementNavigationStack {
            VStack(spacing: 0) {
                Text("through \(count) pressed \(pressedCount) offset \(Int(offset.rounded()))")
                    .font(.footnote.monospacedDigit())
                    .accessibilityIdentifier("late-state")
                DownTimes(downs: downs)
                HStack(spacing: 8) {
                    Button("Stop rows") { WitlyLateTaps.shared.stop(at: place, for: time) }
                        .accessibilityIdentifier("late-rows")
                    Button("Stop all") { WitlyLateTaps.shared.stop(for: time) }
                        .accessibilityIdentifier("late-all")
                    Button("Beside") { count += 1 }
                        .accessibilityIdentifier("late-beside")
                    Button("Ask") { ask() }
                        .accessibilityIdentifier("late-ask")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .padding(8)
                rows
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Bar") { count += 1 }
                        .accessibilityIdentifier("late-bar")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Bar menu") { Button("Opened") { count += 1 } }
                        .accessibilityIdentifier("late-bar-menu")
                }
            }
        }
        .background {
            DownWatch { down in
                // It can be asked twice about one finger.
                if downs.last != down {
                    downs = downs.suffix(7) + [down]
                }
            }
        }
        .onChange(of: question == nil) { _, isAnswered in
            guard isAnswered, !hasAskedAgain, ProcessInfo.witlySetting("WITLY_PLACE") == "asking" else { return }
            hasAskedAgain = true
            Task {
                // While the first card fades.
                try? await Task.sleep(for: WitlyQuestionFade.time / 3)
                question = .init(id: "late", title: "Count ten more?", message: "It came while the first card faded.",
                                 answers: [.init(title: "Count ten") { count += 10 }], wayOut: .init(title: "Cancel"))
            }
        }
        .witlyQuestion($question)
    }
    
    private var rows: some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(0..<6, id: \.self) { group in
                    ForEach(Kind.allCases, id: \.self) { kind in
                        row(kind, id: "late-\(kind.rawValue)-\(group)")
                            .frame(maxWidth: .infinity, minHeight: 56)
                    }
                }
            }
            .padding(.horizontal, 16)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("late")).minY } action: { offset = -$0 }
        }
        .coordinateSpace(name: "late")
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0 }
    }
    
    @ViewBuilder
    private func row(_ kind: Kind, id: String) -> some View {
        switch kind {
        case .button:
            // Two beside each other, for two fingers.
            HStack(spacing: 8) {
                ForEach(["left", "right"], id: \.self) { side in
                    Button { count += 1 } label: {
                        Text("\(kind.rawValue) \(side)").frame(maxWidth: .infinity, minHeight: 56)
                    }
                    .buttonStyle(CountedStyle { pressedCount += 1 })
                    .accessibilityIdentifier("\(id)-\(side)")
                }
            }
            .contextMenu { Button("Held") { count += 1 } }
        case .gesture:
            Text(kind.rawValue)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(.yellow.opacity(0.3))
                .contentShape(.rect)
                .onTapGesture { count += 1 }
                .onLongPressGesture { count += 1 }
                .accessibilityIdentifier(id)
        case .uikit:
            UIKitButton(id: id) { count += 1 }
        case .toggle:
            // Counted where it is set, as all of them show the same value.
            Toggle(kind.rawValue, isOn: .init { isOn } set: {
                isOn = $0
                count += 1
            })
            .accessibilityIdentifier(id)
        case .menu:
            Menu(kind.rawValue) { Button("Opened") { count += 1 } }
                .accessibilityIdentifier(id)
        }
    }
    
    private func ask() {
        question = .init(id: "late", title: "Count this?", message: "It counts what was chosen.",
                         answers: [.init(title: "Count") { count += 1 }], wayOut: .init(title: "Cancel"))
    }
    
    private struct CountedStyle: ButtonStyle {
        let onPressed: () -> Void
        
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background(configuration.isPressed ? Color.red : .blue.opacity(0.2))
                .contentShape(.rect)
                .onChange(of: configuration.isPressed) { _, isPressed in
                    if isPressed {
                        onPressed()
                    }
                }
        }
    }
    
    private struct UIKitButton: UIViewRepresentable {
        let id: String
        let action: () -> Void
        
        func makeUIView(context: Context) -> UIButton {
            let button = UIButton(type: .system)
            button.setTitle("uikit", for: .normal)
            button.accessibilityIdentifier = id
            button.addAction(.init { _ in action() }, for: .touchUpInside)
            return button
        }
        
        func updateUIView(_ uiView: UIButton, context: Context) { }
    }
}

extension View {
    /// Says at the top of the page when each finger went down, as `lateTaps` does. Only with `WITLY_DOWNS=1`.
    @ViewBuilder
    func witlyMadeUpDowns() -> some View {
        if ProcessInfo.witlySetting("WITLY_DOWNS") == "1" {
            modifier(Downs())
        } else {
            self
        }
    }
}

private struct Downs: ViewModifier {
    @State private var downs: [TimeInterval] = []
    
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) { DownTimes(downs: downs).allowsHitTesting(false) }
            .background {
                DownWatch { down in
                    // It can be asked twice about one finger.
                    if downs.last != down {
                        downs.append(down)
                    }
                }
            }
    }
}

/// In milliseconds after the first one.
private struct DownTimes: View {
    let downs: [TimeInterval]
    
    var body: some View {
        // Words also before the first finger, or there is nothing to find.
        Text(downs.isEmpty ? "none" : downs.map { String(Int((($0 - downs[0]) * 1000).rounded())) }.joined(separator: " "))
            .font(.caption2.monospacedDigit())
            .lineLimit(1)
            .frame(height: 14)
            .accessibilityIdentifier("late-downs")
    }
}

/// Hears of every finger in the window and takes part in nothing: its gesture refuses each of them.
private struct DownWatch: UIViewRepresentable {
    let onDown: (TimeInterval) -> Void
    
    func makeUIView(context: Context) -> WatchView {
        WatchView()
    }
    
    func updateUIView(_ view: WatchView, context: Context) {
        view.onDown = onDown
    }
    
    final class WatchView: UIView, UIGestureRecognizerDelegate {
        var onDown: ((TimeInterval) -> Void)?
        private let recognizer = UITapGestureRecognizer()
        
        override func didMoveToWindow() {
            super.didMoveToWindow()
            isUserInteractionEnabled = false
            recognizer.delegate = self
            recognizer.view?.removeGestureRecognizer(recognizer)
            window?.addGestureRecognizer(recognizer)
        }
        
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            let down = touch.timestamp
            // Not while the window still looks for who gets the finger.
            Task { onDown?(down) }
            return false
        }
    }
}
#endif
