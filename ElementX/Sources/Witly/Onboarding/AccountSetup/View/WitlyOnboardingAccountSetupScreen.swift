//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// I2-2: the account-setup waiting screen. A line that changes stands over an indeterminate bar, under a stable "Setting up your Witly…".
/// No technical terminology, no percentage/timers, no CTA — this should feel alive, not frozen, for however long the wait takes. Only while
/// the server doesn't answer it stops, and says that the set-up is paused.
struct WitlyOnboardingAccountSetupScreen: View {
    private static let remarks = [
        "Getting your chats a comfy little home…",
        "Warming up the wit…",
        "Making room for the group chat chaos…",
        "Teaching the servers some manners…",
        "Sharpening the comebacks…",
        "Preparing for messages you definitely won't overthink…",
        "Making you look suspiciously quick-witted…",
        "Almost ready for the chaos…"
    ]
    
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    let connection: WitlySetupConnection
    
    @State private var index = 0
    
    var body: some View {
        Group {
            if connection.isPaused {
                WitlyWayInCoralPage(mascot: .off, title: UntranslatedL10n.screenWitlySetupPausedTitle,
                                    message: UntranslatedL10n.screenWitlySetupPausedMessage) {
                    EmptyView()
                } buttons: {
                    EmptyView()
                }
            } else {
                settingUp
            }
        }
        .task { await connection.watch() }
        .onChange(of: connection.isPaused) { _, isPaused in
            let paused = "\(UntranslatedL10n.screenWitlySetupPausedTitle). \(UntranslatedL10n.screenWitlySetupPausedMessage)"
            AccessibilityNotification.Announcement(isPaused ? paused : UntranslatedL10n.screenWitlySetupTitle).post()
        }
        .interactiveDismissDisabled()
    }
    
    private var settingUp: some View {
        WitlyWayInCoralPage(mascot: .think, title: UntranslatedL10n.screenWitlySetupTitle, aboveContent: 10) {
            VStack(spacing: 16) {
                remark
                WitlyIndeterminateBar(color: WitlyAccent.coral.onFill, track: WitlyAccent.coral.onFill.opacity(0.17), height: 4)
                    .frame(width: 216)
            }
        } buttons: {
            EmptyView()
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                withAnimation(reduceMotion ? nil : .elementDefault) {
                    index += 1
                }
            }
        }
    }
    
    /// As high as the longest one, so that nothing moves when they change.
    private var remark: some View {
        ZStack(alignment: .top) {
            ForEach(Self.remarks, id: \.self) { remark in
                Text(remark)
                    .hidden()
            }
            Text(Self.remarks[index % Self.remarks.count])
                .id(index)
                .transition(.opacity)
        }
        .font(WitlyTokens.Fonts.body)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct WitlyOnboardingAccountSetupScreen_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        WitlyOnboardingAccountSetupScreen(connection: .init { true })
    }
}
