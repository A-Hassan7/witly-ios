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
    /// Those that are being read, which can take a while from iCloud. It goes on when the page closes, and Make waits for it.
    private var readings: [WitlyRecentPhoto.ID: Task<Void, Never>] = [:]
    @ObservationIgnored let library: WitlyPhotoLibraryProtocol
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
    
    var readingCount: Int {
        readings.count
    }
    
    func isReading(_ photo: WitlyRecentPhoto) -> Bool {
        readings[photo.id] != nil
    }
    
    /// A second tap on one that is still being read stops that.
    func tap(_ photo: WitlyRecentPhoto, for form: WitlyMakeForm) {
        if let reading = readings.removeValue(forKey: photo.id) {
            reading.cancel()
            return
        }
        guard form.canAddPhoto else { return }
        let reading = form.readPhotos([{ [library] in try? await library.file(of: photo).data }])
        readings[photo.id] = Task {
            let new = await withTaskCancellationHandler { await reading.value } onCancel: { reading.cancel() }
            guard !Task.isCancelled else { return }
            readings[photo.id] = nil
            added[photo.id] = new.first?.id
        }
    }
}

/// "Picture options", "Video options" and "Meme options", in the same sheet: the photos, the shape and the length.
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
    
    var body: some View {
        // The next photo moves into the place of one that is taken out.
        WitlyMakeFrame(removable: form.usedPhotos.map(\.id.uuidString), onHeight: onHeight) {
            WitlyMakeHead(closeTitle: L10n.actionBack, onClose: onBack) {
                WitlyMakeTitle(text: UntranslatedL10n.screenWitlyCreateSheetOptions(kind.name))
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                heading(UntranslatedL10n.screenWitlyCreateSheetFromPhoto)
                photoGrid
                if form.canAddPhoto {
                    WitlyTextButton(title: UntranslatedL10n.screenWitlyCreateSheetChoosePhoto) { isPickerPresented = true }
                        .padding(.top, 4)
                }
                if form.usedPhotos.count == 1, let photo = form.usedPhotos.first {
                    WitlyTextButton(title: UntranslatedL10n.screenWitlyCreateRemovePhoto) { form.removePhoto(photo) }
                }
                shape
                length
            }
            .padding(.bottom, 16)
        } foot: {
            // Such as a photo that can't be read. There is no price here to stand above.
            if case .problem(let problem) = form.notice, problem != .busy {
                WitlyMakeNews(notice: .problem(problem), kind: kind.id)
            }
            WitlyMainButton(title: L10n.actionDone, action: onBack)
        }
        .task { await photos.load() }
        .witlyPhotosPicker(isPresented: $isPickerPresented, limit: form.remainingPhotos) { form.readPhotos($0) }
    }
    
    // MARK: - Private
    
    @ViewBuilder
    private var photoGrid: some View {
        let offered = photos.offered(besides: form.usedPhotos)
        // From the iPhone's own picker, or of the message that the sheet was opened from. The newest ones show it themselves.
        let unseen = max(form.readingCount - photos.readingCount, 0)
        if !form.usedPhotos.isEmpty || !offered.isEmpty || unseen > 0 {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 7) {
                ForEach(form.usedPhotos) { photo in
                    WitlySteadyButton { form.removePhoto(photo) } label: {
                        WitlyMakePhotoTile(image: photo.image, isSelected: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(UntranslatedL10n.screenWitlyCreateRemovePhoto)
                    .accessibilityAddTraits(.isSelected)
                }
                ForEach(0..<unseen, id: \.self) { _ in
                    WitlyMakePhotoTile(image: nil, isReading: true)
                        .accessibilityElement()
                        .accessibilityLabel(L10n.commonImage)
                        .accessibilityValue(L10n.commonLoading)
                }
                ForEach(offered) { photo in
                    let isOn = form.canAddPhoto || photos.isReading(photo)
                    WitlyMakeNewestPhoto(photo: photo, library: photos.library, isReading: photos.isReading(photo)) { photos.tap(photo, for: form) }
                        .disabled(!isOn)
                        .opacity(isOn ? 1 : 0.4)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(UntranslatedL10n.screenWitlyCreateSheetFromPhoto)
        }
    }
    
    @ViewBuilder
    private var shape: some View {
        // A meme that is the photo as it is has nothing to choose.
        if !form.shapes.isEmpty || kind.hasShapeOfPhoto {
            heading(UntranslatedL10n.screenWitlyCreateShape)
        }
        if form.shapes.isEmpty, kind.hasShapeOfPhoto {
            Text(UntranslatedL10n.screenWitlyCreateSheetShapeOfPhoto)
                .font(WitlyTokens.Fonts.preview)
                .foregroundStyle(WitlyTokens.Make.quiet)
        } else if !form.shapes.isEmpty {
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
            WitlyMakeChoicesLayout(spacing: 7) { buttons }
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
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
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

/// A row in which all are equally wide, except for those whose words need more. In an `HStack` all would be equally wide, and long words cut,
/// although `ViewThatFits` had found room for them: it asks how wide all of them are together.
nonisolated struct WitlyMakeChoicesLayout: Layout {
    let spacing: CGFloat
    
    /// - Parameters:
    ///   - needed: how wide each has to be for its words.
    ///   - width: of the whole row.
    static func widths(needed: [CGFloat], in width: CGFloat, spacing: CGFloat) -> [CGFloat] {
        var widths = needed
        var left = width - spacing * CGFloat(max(needed.count - 1, 0))
        // The widest first, so that what is left for the others is known.
        for (done, index) in needed.indices.sorted(by: { needed[$0] > needed[$1] }).enumerated() {
            widths[index] = max(needed[index], left / CGFloat(needed.count - done))
            left -= widths[index]
        }
        return widths
    }
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let needed = needed(subviews)
        let least = needed.reduce(0, +) + spacing * CGFloat(max(needed.count - 1, 0))
        let width = max(proposal.width ?? least, least)
        return .init(width: width, height: height(of: subviews, widths: Self.widths(needed: needed, in: width, spacing: spacing)))
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, width) in zip(subviews, Self.widths(needed: needed(subviews), in: bounds.width, spacing: spacing)) {
            subview.place(at: .init(x: x, y: bounds.minY), proposal: .init(width: width, height: bounds.height))
            x += width + spacing
        }
    }
    
    /// In whole points, or a rounding error could break a line.
    private func needed(_ subviews: Subviews) -> [CGFloat] {
        subviews.map { $0.sizeThatFits(.unspecified).width.rounded(.up) }
    }
    
    private func height(of subviews: Subviews, widths: [CGFloat]) -> CGFloat {
        zip(subviews, widths).map { $0.sizeThatFits(.init(width: $1, height: nil)).height }.max() ?? 0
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
