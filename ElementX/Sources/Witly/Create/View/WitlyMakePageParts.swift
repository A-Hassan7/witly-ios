//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

// What the page Make is made of.

/// One for each creation, in the order in which they were asked for. Two beside each other, and with large text one.
struct WitlyMakeTabs: View {
    let creations: [WitlyCreation]
    let assistant: WitlyAssistant
    @Binding var selectedID: WitlyCreation.ID
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    private var rows: [[WitlyCreation]] {
        let count = dynamicTypeSize.isAccessibilitySize ? 1 : 2
        return stride(from: 0, to: creations.count, by: count).map { Array(creations[$0..<min($0 + count, creations.count)]) }
    }
    
    var body: some View {
        VStack(spacing: 8) {
            ForEach(rows, id: \.first?.id) { row in
                HStack(spacing: 8) {
                    ForEach(row) { tab($0) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
    }
    
    // MARK: - Private
    
    private func tab(_ creation: WitlyCreation) -> some View {
        let isSelected = creation.id == selectedID
        let name = assistant.creations.name(of: creation.kind)
        let state = Self.state(of: creation)
        return WitlySteadyButton { selectedID = creation.id } label: {
            // The state goes below the name where both don't fit.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    mark(of: creation)
                    HStack(alignment: .firstTextBaseline, spacing: 5) { words(name, state) }
                }
                HStack(spacing: 8) {
                    mark(of: creation)
                    VStack(alignment: .leading, spacing: 0) { words(name, state) }
                }
                VStack(spacing: 4) {
                    mark(of: creation)
                    words(name, state)
                }
            }
            .foregroundStyle(isSelected ? accent.text : WitlyTokens.ink)
            .padding(7)
            .frame(maxWidth: .infinity, minHeight: 54, maxHeight: .infinity)
            .background(isSelected ? accent.tint : WitlyTokens.soft, in: .rect(cornerRadius: 18))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 18).strokeBorder(accent.text, lineWidth: 1.5)
                }
            }
            .contentShape(.rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(state)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("witly-make-tab")
    }
    
    @ViewBuilder
    private func words(_ name: String, _ state: String) -> some View {
        Text(name).font(WitlyTokens.Fonts.bodyStrong)
        Text(state).font(WitlyTokens.Fonts.note)
    }
    
    private func mark(of creation: WitlyCreation) -> some View {
        Group {
            if creation.isInProgress {
                WitlyMakingWheel()
            } else if creation.problem != nil {
                WitlyMascotView(.none, size: 28)
            } else {
                WitlyCreationThumbnail(creation: creation, store: assistant.creations, cornerRadius: 11)
            }
        }
        .frame(width: creation.isInProgress ? 18 : 32, height: 32)
    }
    
    private static func state(of creation: WitlyCreation) -> String {
        if creation.isInProgress {
            UntranslatedL10n.screenWitlyCreationsTabMaking
        } else if creation.problem != nil {
            UntranslatedL10n.screenWitlyCreationsTabFailed
        } else {
            UntranslatedL10n.screenWitlyCreationsTabReady
        }
    }
}

/// The picture, always in the same place: a blur while it is being made, and then what was made, whole and in its own shape.
struct WitlyMakeCanvas: View {
    private static let corner: CGFloat = 20
    private static let edge: CGFloat = 7
    
    let creation: WitlyCreation
    let store: WitlyCreationStore
    
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    var body: some View {
        ZStack {
            if creation.isInProgress {
                framed {
                    blur.clipShape(.rect(cornerRadius: Self.corner - Self.edge))
                }
                .overlay {
                    WitlyMascotView(.think, size: 68, isAnimated: true)
                        .frame(width: 96, height: 96)
                        .background(WitlyTokens.paper, in: .circle)
                }
                .accessibilityHidden(true)
                .transition(.opacity)
            } else if creation.problem != nil {
                WitlyMascotView(.none, size: 78)
            } else {
                framed {
                    WitlyCreationMediaView(creation: creation, store: store, cornerRadius: Self.corner - Self.edge, showsMark: false)
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: creation.isInProgress)
    }
    
    // MARK: - Private
    
    private func framed(@ViewBuilder _ picture: () -> some View) -> some View {
        picture()
            .padding(Self.edge)
            .background {
                RoundedRectangle(cornerRadius: Self.corner)
                    .fill(WitlyTokens.paper)
                    .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
                    .shadow(color: .black.opacity(0.16), radius: 12, y: 5)
            }
    }
    
    /// The photo it is made from, if this phone still has it. Nobody knows yet what it will look like, so otherwise only colours.
    private var blur: some View {
        GeometryReader { proxy in
            Group {
                if let photo = store.origin(of: creation.id)?.photos.first?.image {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                } else {
                    colors(in: proxy.size)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .blur(radius: 13, opaque: true)
        }
    }
    
    private func colors(in size: CGSize) -> some View {
        let grounds = WitlyTokens.Make.grounds
        return ZStack {
            grounds[1]
            Ellipse().fill(grounds[3])
                .frame(width: size.width * 0.5, height: size.height * 1.2)
                .offset(x: -size.width * 0.16)
            Ellipse().fill(grounds[0])
                .frame(width: size.width * 0.5, height: size.height * 0.75)
                .offset(x: size.width * 0.3, y: size.height * 0.12)
            Rectangle().fill(grounds[1])
                .frame(height: size.height * 0.22)
                .offset(y: size.height * 0.42)
        }
    }
}

/// What it is, its description, and how long it takes. As high as the longest of all tabs, in any state.
struct WitlyMakePageWords: View {
    private enum Stage: CaseIterable {
        case making, ready, failed
        
        init(_ creation: WitlyCreation) {
            self = creation.isInProgress ? .making : creation.problem == nil ? .ready : .failed
        }
    }
    
    let creations: [WitlyCreation]
    let selected: WitlyCreation
    let assistant: WitlyAssistant
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        ZStack(alignment: .top) {
            ForEach(creations) { creation in
                ForEach(Stage.allCases, id: \.self) { stage in
                    if creation.id != selected.id || stage != Stage(selected) {
                        words(creation, stage)
                            .hidden()
                            .accessibilityHidden(true)
                    }
                }
            }
            words(selected, .init(selected))
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }
    
    // MARK: - Private
    
    private func words(_ creation: WitlyCreation, _ stage: Stage) -> some View {
        VStack(spacing: 0) {
            Text(title(creation, stage))
                .font(WitlyTokens.Fonts.dialogTitle)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("witly-make-page-title")
            if stage == .ready {
                if let result = creation.result {
                    WitlyCreationFoot(expiresAt: result.expiresAt, font: WitlyTokens.Fonts.body)
                        .padding(.top, 7)
                }
            } else if let prompt = creation.prompt, !prompt.isEmpty, stage == .making || assistant.creations.canStartNew {
                Text(prompt)
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.muted)
                    // A description can have 2000 letters, and the buttons are below it.
                    .lineLimit(3)
                    .frame(maxWidth: 300)
                    .padding(.top, 7)
            }
            if stage == .making {
                Text(creation.kind == .video ? UntranslatedL10n.screenWitlyCreationsMakingVideoHint : UntranslatedL10n.screenWitlyCreationsMakingPictureHint)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .padding(.top, 8)
            }
        }
    }
    
    private func title(_ creation: WitlyCreation, _ stage: Stage) -> String {
        let name = assistant.creations.name(of: creation.kind)
        return switch stage {
        case .making: UntranslatedL10n.screenWitlyMakingTitle(name.lowercased())
        case .ready: UntranslatedL10n.screenWitlyCreationsCardReady(name)
        case .failed: UntranslatedL10n.screenWitlyCreateSheetFailedTitle
        }
    }
}
