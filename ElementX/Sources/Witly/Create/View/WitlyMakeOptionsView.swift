//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The newest photos on the iPhone, for "From a photo". Only where the user has already let Witly look at them: nothing here asks.
@Observable
final class WitlyMakePhotos {
    static let count = 4
    
    private(set) var newest: [WitlyRecentPhoto] = []
    /// The one that is being read, which can take a while from iCloud.
    private(set) var readingID: WitlyRecentPhoto.ID?
    @ObservationIgnored let library: WitlyPhotoLibraryProtocol
    @ObservationIgnored private var reading: Task<Void, Never>?
    /// Which photo of the form came from which of these, so that none stands there twice.
    private var added: [WitlyRecentPhoto.ID: WitlyCreationPhoto.ID] = [:]
    
    init(library: WitlyPhotoLibraryProtocol) {
        self.library = library
    }
    
    func load() async {
        newest = library.access.isAllowed ? await library.newest(Self.count) : []
    }
    
    /// Those that aren't in the form.
    func offered(besides used: [WitlyCreationPhoto]) -> [WitlyRecentPhoto] {
        let used = Set(used.map(\.id))
        return newest.filter { photo in added[photo.id].map { !used.contains($0) } ?? true }
    }
    
    func add(_ photo: WitlyRecentPhoto, to form: WitlyMakeForm) {
        guard readingID != photo.id else { return }
        stop()
        readingID = photo.id
        reading = Task {
            let file = try? await library.file(of: photo)
            guard !Task.isCancelled else { return }
            let known = Set(form.content.photos.map(\.id))
            await form.addPhoto(file?.data)
            if let new = form.content.photos.first(where: { !known.contains($0.id) }) {
                added[photo.id] = new.id
            }
            guard !Task.isCancelled else { return }
            readingID = nil
        }
    }
    
    /// Also when the page closes: nothing is added behind the user's back.
    func stop() {
        reading?.cancel()
        reading = nil
        readingID = nil
    }
}

/// "Picture options" and "Video options", in the same sheet: the photos, the shape and the length.
struct WitlyMakeOptionsView: View {
    let form: WitlyMakeForm
    let kind: WitlyMakeKind
    let photos: WitlyMakePhotos
    let onHeight: (CGFloat) -> Void
    let onBack: () -> Void
    
    @State private var isPickerPresented = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    /// Such as "Square", and "5 sec · Photo shape" for a video.
    static func summary(of form: WitlyMakeForm) -> String {
        let shape = form.shapes.isEmpty && !form.usedPhotos.isEmpty ? UntranslatedL10n.screenWitlyCreateSheetPhotoShape : name(of: form.shape)
        return [form.seconds.map { UntranslatedL10n.screenWitlyCreateSheetSeconds($0) }, shape].compactMap(\.self).joined(separator: " · ")
    }
    
    /// A single photo gives its place to the next one.
    private var canAdd: Bool {
        form.remainingPhotos > 0 || form.usedPhotos.count == 1
    }
    
    var body: some View {
        WitlyMakeFrame(onHeight: onHeight) {
            WitlyMakeHead(closeTitle: L10n.actionBack, onClose: onBack) {
                WitlyMakeTitle(text: UntranslatedL10n.screenWitlyCreateSheetOptions(kind.name))
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                heading(UntranslatedL10n.screenWitlyCreateSheetFromPhoto)
                photoGrid
                if canAdd {
                    WitlyTextButton(title: UntranslatedL10n.screenWitlyCreateSheetChoosePhoto) { isPickerPresented = true }
                        .padding(.top, 4)
                }
                if form.usedPhotos.count == 1, let photo = form.usedPhotos.first {
                    WitlyTextButton(title: UntranslatedL10n.screenWitlyCreateRemovePhoto) { form.removePhoto(photo) }
                }
                WitlyMakeFormNotice(form: form, kind: kind, onCredits: nil, onCreations: nil)
                    .padding(.top, 8)
                shape
                length
            }
            .padding(.bottom, 16)
        } foot: {
            WitlyMainButton(title: L10n.actionDone, action: onBack)
        }
        .task { await photos.load() }
        .onDisappear { photos.stop() }
        .witlyPhotoPicker(isPresented: $isPickerPresented, limit: form.remainingPhotos) { await form.addPhoto($0) }
    }
    
    // MARK: - Private
    
    @ViewBuilder
    private var photoGrid: some View {
        let offered = photos.offered(besides: form.usedPhotos)
        if !form.usedPhotos.isEmpty || !offered.isEmpty {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 7) {
                ForEach(form.usedPhotos) { photo in
                    WitlySteadyButton { form.removePhoto(photo) } label: {
                        WitlyMakePhotoTile(image: photo.image, isSelected: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(UntranslatedL10n.screenWitlyCreateRemovePhoto)
                    .accessibilityAddTraits(.isSelected)
                }
                ForEach(offered) { photo in
                    WitlyMakeNewestPhoto(photo: photo, library: photos.library, isReading: photos.readingID == photo.id) { photos.add(photo, to: form) }
                        .disabled(!canAdd)
                        .opacity(canAdd ? 1 : 0.4)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(UntranslatedL10n.screenWitlyCreateSheetFromPhoto)
        }
    }
    
    @ViewBuilder
    private var shape: some View {
        heading(UntranslatedL10n.screenWitlyCreateShape)
        if form.shapes.isEmpty {
            Text(UntranslatedL10n.screenWitlyCreateSheetShapeOfPhoto)
                .font(WitlyTokens.Fonts.preview)
                .foregroundStyle(WitlyTokens.Make.quiet)
        } else {
            // Like the photo is only a choice when there is one.
            let shapes: [WitlyMakeShape?] = (form.usedPhotos.isEmpty ? [] : [nil]) + form.shapes.map(Optional.some)
            WitlyMakeChoices(name: UntranslatedL10n.screenWitlyCreateShape, choices: shapes.map { (value: $0, title: Self.name(of: $0)) }, selection: form.shape) {
                form.content.aspectRatio = $0?.rawValue
            }
        }
    }
    
    @ViewBuilder
    private var length: some View {
        if let seconds = form.seconds {
            heading(UntranslatedL10n.screenWitlyCreateLength)
            WitlyMakeChoices(name: UntranslatedL10n.screenWitlyCreateLength,
                             choices: form.lengths.map { (value: $0, title: UntranslatedL10n.screenWitlyCreateSheetSeconds($0)) }, selection: seconds) {
                form.content.seconds = $0
            }
        }
    }
    
    private func heading(_ title: String) -> some View {
        Text(title)
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(WitlyTokens.Make.quiet)
            .padding(.top, 16)
            .padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }
    
    private static func name(of shape: WitlyMakeShape?) -> String {
        switch shape {
        case .none: UntranslatedL10n.screenWitlyCreateShapeSame
        case .square: UntranslatedL10n.screenWitlyCreateShapeSquare
        case .tall: UntranslatedL10n.screenWitlyCreateSheetShapeTall
        case .wide: UntranslatedL10n.screenWitlyCreateSheetShapeWide
        }
    }
}

private struct WitlyMakePhotoTile: View {
    let image: UIImage?
    var isSelected = false
    var isReading = false
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        WitlyTokens.Make.note
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .overlay {
                if isReading {
                    Color.black.opacity(0.55)
                        .overlay { ProgressView().tint(.white) }
                }
            }
            .clipShape(.rect(cornerRadius: 14))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 14).strokeBorder(accent.text, lineWidth: 1.5)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(accent.onFill)
                        .frame(width: 22, height: 22)
                        .background(accent.fill, in: .circle)
                        .padding(5)
                }
            }
            .contentShape(.rect(cornerRadius: 14))
    }
}

private struct WitlyMakeNewestPhoto: View {
    let photo: WitlyRecentPhoto
    let library: WitlyPhotoLibraryProtocol
    let isReading: Bool
    let onTap: () -> Void
    
    @State private var picture: UIImage?
    
    var body: some View {
        WitlySteadyButton(action: onTap) {
            WitlyMakePhotoTile(image: picture, isReading: isReading)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.commonImage)
        .accessibilityValue(isReading ? L10n.commonLoading : photo.date?.formatted(date: .abbreviated, time: .shortened) ?? "")
        .task(id: photo.id) {
            // Sharp enough for a quarter of any iPhone.
            for await sharper in library.pictures(of: photo, size: .init(width: 330, height: 330)) {
                picture = sharper
            }
        }
    }
}

/// A few choices beside each other, or below each other where they don't fit.
private struct WitlyMakeChoices<Value: Hashable>: View {
    let name: String
    let choices: [(value: Value, title: String)]
    let selection: Value
    let onChoose: (Value) -> Void
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 7) { buttons }
            VStack(spacing: 7) { buttons }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }
    
    private var buttons: some View {
        ForEach(choices, id: \.value) { choice in
            let isSelected = choice.value == selection
            WitlySteadyButton { onChoose(choice.value) } label: {
                Text(choice.title)
                    .font(WitlyTokens.Fonts.preview.weight(.medium))
                    .foregroundStyle(isSelected ? accent.text : WitlyTokens.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
                    .background(isSelected ? accent.tint : WitlyTokens.Make.note, in: .rect(cornerRadius: 13))
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 13).strokeBorder(accent.text, lineWidth: 1.5)
                        }
                    }
                    .contentShape(.rect(cornerRadius: 13))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

/// Everyone in the photos agrees. One tick for all of them.
struct WitlyMakePhotoTick: View {
    @Bindable var form: WitlyMakeForm
    
    var body: some View {
        Toggle(form.usedPhotos.count > 1 ? UntranslatedL10n.screenWitlyCreateSheetAgreePhotos : UntranslatedL10n.screenWitlyCreateSheetAgreePhoto,
               isOn: $form.content.isAgreed)
            .toggleStyle(WitlyMakeTickStyle())
            .accessibilityIdentifier("witly-make-people_agree")
    }
}

private struct WitlyMakeTickStyle: ToggleStyle {
    @ScaledMetric private var scale: CGFloat = 1
    @Environment(\.witlyAccent) private var accent
    
    /// Grows with the text, up to twice its size.
    private var size: CGFloat {
        23 * min(max(scale, 1), 2)
    }
    
    func makeBody(configuration: Configuration) -> some View {
        WitlySteadyButton { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: WitlyTokens.Radius.tickBox)
                    .fill(configuration.isOn ? accent.text : .clear)
                    .strokeBorder(configuration.isOn ? .clear : WitlyTokens.Make.quiet, lineWidth: 1.5)
                    .overlay {
                        if configuration.isOn {
                            Image(systemName: "checkmark")
                                .font(.system(size: size / 2, weight: .bold))
                                .foregroundStyle(WitlyTokens.paper)
                        }
                    }
                    .frame(width: size, height: size)
                configuration.label
                    .font(WitlyTokens.Fonts.preview)
                    .foregroundStyle(WitlyTokens.ink)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
