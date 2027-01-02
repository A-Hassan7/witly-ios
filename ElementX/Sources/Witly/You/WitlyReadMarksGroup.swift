//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// "What others see" on Privacy and lock: one switch, and what it means right now.
struct WitlyReadMarksGroup: View {
    let readMarks: WitlyReadMarksModel
    let apps: WitlyBoardModel.Apps
    var bridgeIDs: [WitlyPlatform: String] = [:]
    
    private var line: WitlyReadMarksModel.Line? {
        readMarks.line(for: apps)
    }
    
    /// Keeps the room of the line while there is none, so that the groups below don't jump.
    private var roomText: String {
        WitlyReadMarksModel.Line(isOn: readMarks.isOn ?? true).text
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WitlyBoardGroup(title: UntranslatedL10n.screenWitlyPrivacyOthersTitle, hasIcons: false) {
                row
            }
            WitlyBoardFoot(text: line?.text ?? roomText)
                .witlyKeepsPlace(when: line == nil)
        }
        .onChange(of: apps, initial: true) { readMarks.takeApps(apps, bridgeIDs: bridgeIDs) }
        .onChange(of: bridgeIDs) { readMarks.takeApps(apps, bridgeIDs: bridgeIDs) }
        .onChange(of: line) { _, line in
            if let line, [.sending(on: true), .sending(on: false), .offline, .failed].contains(line) {
                AccessibilityNotification.Announcement(line.text).post()
            }
        }
    }
    
    @ViewBuilder
    private var row: some View {
        if let isOn = readMarks.isOn {
            Toggle(isOn: Binding { isOn } set: { readMarks.set($0) }) {
                WitlyBoardRowText(title: WitlySetting.reads.title, isMuted: !readMarks.canChange)
            }
            .toggleStyle(WitlySwitchStyle())
            .disabled(!readMarks.canChange)
            .accessibilityIdentifier(WitlyBoardA11yIdentifiers.setting(.reads))
        } else {
            HStack(spacing: 11) {
                WitlyBoardRowText(title: WitlySetting.reads.title)
                ProgressView()
                    .accessibilityHidden(true)
            }
            .modifier(WitlyRowFrame())
            .accessibilityElement(children: .combine)
            .accessibilityValue(L10n.commonLoading)
        }
    }
}

private extension WitlyReadMarksModel.Line {
    init(isOn: Bool) {
        self = isOn ? .on(withInstagram: false) : .off(withInstagram: false)
    }
}

// MARK: - Previews

#if DEBUG
/// Answers the same every time.
private nonisolated struct PreviewReadMarksService: WitlyReadMarksService {
    let answer: Result<WitlyReadMarks, AGChatAPIError>
    
    func readMarks() async throws -> WitlyReadMarks {
        try answer.get()
    }
    
    func setReadMarks(_ isOn: Bool) async throws -> WitlyReadMarks {
        try answer.get()
    }
}

/// Without snapshots, as each asks its stand-in server first.
struct WitlyReadMarksGroup_Previews: PreviewProvider {
    private static let apps = WitlyBoardModel.Apps.known([.whatsapp: .connected, .instagram: .connected, .slack: .notConfigured])
    
    static var previews: some View {
        group(.success(.init(reads: true, typing: true, waiting: []))).previewDisplayName("On")
        group(.success(.init(reads: false, typing: false, waiting: []))).previewDisplayName("Off")
        group(.success(.init(reads: false, typing: false, waiting: ["whatsapp", "instagram"]))).previewDisplayName("Still switching off")
        group(.failure(.init(status: -1, detail: ""))).previewDisplayName("Never known")
        group(.success(.init(reads: false, typing: false, waiting: []))).dynamicTypeSize(.accessibility5).previewDisplayName("Largest text")
    }
    
    private static func group(_ answer: Result<WitlyReadMarks, AGChatAPIError>) -> some View {
        let model = WitlyReadMarksModel(userID: "@sam:example.com", service: PreviewReadMarksService(answer: answer), defaults: nil)
        return WitlyPage(title: WitlySetting.privacy.title) { WitlyReadMarksGroup(readMarks: model, apps: apps) }
            .task { await model.keepCurrent() }
    }
}
#endif
