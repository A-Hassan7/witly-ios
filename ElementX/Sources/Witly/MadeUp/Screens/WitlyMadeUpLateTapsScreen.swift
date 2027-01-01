//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// Rows of every kind below something that stops late taps (`WitlyLateTaps`), and what came through. `WITLY_PLACE` is `page`, `sheet` or
/// `cover`, `WITLY_WAY` is how the taps are stopped, and `WITLY_TIME` for how many milliseconds.
final class WitlyMadeUpLateTapsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "lateTaps"
    }
    
    override var view: AnyView {
        WitlyLateTaps.shared.way = ProcessInfo.witlySetting("WITLY_WAY").flatMap { .init(rawValue: $0) } ?? .atOnce
        return switch ProcessInfo.witlySetting("WITLY_PLACE") {
        case "sheet": AnyView(WitlyMadeUpSheet { _ in LateTapsPage() })
        case "cover": AnyView(Cover())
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

private struct LateTapsPage: View {
    private enum Kind: String, CaseIterable {
        case button, gesture, uikit, toggle, menu
    }
    
    @State private var counts: [String: Int] = [:]
    @State private var isOn = false
    @State private var isAsked = false
    @State private var offset: CGFloat = 0
    /// Of the rows, in the window.
    @State private var place = CGRect.zero
    /// The rows have a colour while a finger is on them, which must not show for a tap that is stopped.
    @State private var pressedCount = 0
    
    private var time: Duration {
        .milliseconds(ProcessInfo.witlySetting("WITLY_TIME").flatMap { Int($0) } ?? 700)
    }
    
    var body: some View {
        VStack(spacing: 0) {
            TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                let taps = WitlyLateTaps.shared
                Text("through \(counts.values.reduce(0, +)) pressed \(pressedCount) stopped \(taps.counts.taps) scrolls \(taps.counts.scrolls) windows \(taps.windowCount) offset \(Int(offset.rounded()))")
                    .font(.footnote.monospacedDigit())
                    .accessibilityIdentifier("late-state")
            }
            HStack(spacing: 8) {
                // Starts it as an answer does, so the finger is still on the screen or has just lifted.
                Button("Stop rows") { WitlyLateTaps.shared.stop(at: place, for: time, in: scene) }
                    .accessibilityIdentifier("late-rows")
                Button("Stop all") { WitlyLateTaps.shared.stop(for: time, in: scene) }
                    .accessibilityIdentifier("late-all")
                Button("Beside") { count("beside") }
                    .accessibilityIdentifier("late-beside")
                Button("Ask") { ask(true) }
                    .accessibilityIdentifier("late-ask")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .padding(8)
            .fullScreenCover(isPresented: $isAsked) {
                // As our question card: it comes and goes at once, and the page can be seen through it.
                Button("Answer") {
                    WitlyLateTaps.shared.stop(for: time, in: scene)
                    ask(false)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("late-answer")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .presentationBackground(.clear)
            }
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
            .accessibilityIdentifier("late-list")
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0 }
        }
    }
    
    private var scene: UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    }
    
    @ViewBuilder
    private func row(_ kind: Kind, id: String) -> some View {
        switch kind {
        case .button:
            // Two beside each other, for two fingers.
            HStack(spacing: 8) {
                ForEach(["left", "right"], id: \.self) { side in
                    Button { count(id) } label: {
                        Text("\(kind.rawValue) \(side)").frame(maxWidth: .infinity, minHeight: 56)
                    }
                    .buttonStyle(CountedStyle { pressedCount += 1 })
                    .accessibilityIdentifier("\(id)-\(side)")
                }
            }
            .contextMenu { Button("Held") { count(id) } }
        case .gesture:
            Text(kind.rawValue)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(.yellow.opacity(0.3))
                .contentShape(.rect)
                .onTapGesture { count(id) }
                .onLongPressGesture { count(id) }
                .accessibilityIdentifier(id)
        case .uikit:
            UIKitButton(id: id) { count(id) }
        case .toggle:
            Toggle(kind.rawValue, isOn: $isOn)
                .onChange(of: isOn) { count(id) }
                .accessibilityIdentifier(id)
        case .menu:
            Menu(kind.rawValue) { Button("Opened") { count(id) } }
                .accessibilityIdentifier(id)
        }
    }
    
    private func ask(_ isAsked: Bool) {
        withTransaction(\.disablesAnimations, true) { self.isAsked = isAsked }
    }
    
    private func count(_ id: String) {
        counts[id, default: 0] += 1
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
#endif
