//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

extension WitlyRedesign {
    /// The Make sheet in place of today's Create sheet, which Ask Witly, "Your creations" and a finished creation open. Not
    /// before the server recognises a repeated order (`order_id`).
    static let showsMakeSheet = isOn("WITLY_MAKE")
}

/// "Make a meme", "Make a picture" and "Make a video": one low sheet, the same wherever it is opened, with what was under it still in
/// view. Two ideas to start from, one note to write in, and what it costs. Only Make spends anything.
struct WitlyMakeSheet: View {
    enum Page {
        case form
        /// The photos, the shape and the length.
        case options
        /// What it costs, line by line.
        case bill
    }
    
    let assistant: WitlyAssistant
    /// The message it is made from. It is only shown, and never sent anywhere.
    let quote: String?
    let author: WitlyMakeAuthor?
    /// What "Use these words" beside that message puts into the description. Nil leaves the button out.
    let words: String?
    /// The idea it was filled in from has gone, and the sheet closes by itself. Whoever opened it says why.
    let onIdeaGone: () -> Void
    /// An idea is being made, or one that was chosen in the sheet turned out to be gone. Either way it shouldn't be offered any more.
    let onIdeaOver: (WitlyIdea.ID) -> Void
    let onMade: (WitlyCreation) -> Void
    /// Those that Witly has for the chat now. `ideas` are the ones on the sheet.
    private let latestIdeas: [WitlyIdea]
    /// The one of `latestIdeas` that an untouched, empty sheet is filled in with when it comes.
    private let lateIdea: WitlyIdea?
    /// Witly looks for an idea now, as it had none when the sheet was opened.
    private let isLooking: Bool
    
    @State private var form: WitlyMakeForm
    @State private var ideas: WitlyMakeSheetIdeas
    /// The words of `lateIdea` were just filled in, and fade in from here.
    @State private var isTextComing = false
    @State private var hasSaidLooking = false
    @State private var hasSaidMissingPhotos = false
    @State private var hasShownMissingPhotos = false
    /// The empty note stays as high as the longer hint of a sheet that waits for an idea, until nothing is in use there.
    @State private var keepsHintRoom = false
    @State private var finger = WitlyFinger()
    @State private var keyboard = WitlyKeyboardWatch()
    @State private var openedAt = Date.now
    @State private var page: Page
    @State private var photos: WitlyMakePhotos
    @State private var isPickerPresented = false
    @State private var showsPhotoUse = false
    @State private var openedMaking: WitlyMakePage.Start?
    @State private var showsPopular = false
    @State private var height = WitlyMakeSheet.startHeight(in: .current)
    /// Another kind never makes the sheet lower, or the next tap on the kinds would land above it. Nil until one is chosen.
    @State private var leastHeight: CGFloat?
    @State private var room = WitlyMakeRoom.current
    @State private var pillSheet = WitlyPillSheet()
    @FocusState private var focus: WitlyMakeKind.Box.Field?
    @AccessibilityFocusState private var isTickFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.witlyAccent) private var accent
    @Environment(\.witlyOpensPopularInChat) private var opensPopularInChat
    
    /// - Parameters:
    ///   - draft: what is filled in already.
    ///   - chosenIdea: one of `ideas` that is filled in as if it was tapped. If it turns out to be gone the sheet stays, unlike with the idea of a draft.
    ///   - lateIdea: one of `ideas` that comes while the sheet is open, and is filled in if nothing was tapped or typed by then. Nil where a
    ///     late idea only takes the place of a picture.
    ///   - isLooking: Witly looks for an idea for this sheet, and the first picture without one says so.
    ///   - ideas: those that Witly has for this chat, the best first. Without them the first two pictures are the same for everybody.
    init(assistant: WitlyAssistant, draft: WitlyCreationDraft, chosenIdea: WitlyIdea? = nil, lateIdea: WitlyIdea? = nil, isLooking: Bool = false,
         ideas: [WitlyIdea] = [],
         onIdeaGone: @escaping () -> Void = { }, onIdeaOver: @escaping (WitlyIdea.ID) -> Void = { _ in },
         onMade: @escaping (WitlyCreation) -> Void) {
        let form = WitlyMakeForm(draft: draft, store: assistant.creations, credits: assistant.credits)
        if let chosenIdea {
            form.fillIn(chosenIdea)
        }
        self.init(assistant: assistant, form: form, lateIdea: lateIdea, isLooking: isLooking, ideas: ideas,
                  onIdeaGone: onIdeaGone, onIdeaOver: onIdeaOver, onMade: onMade)
    }
    
    init(assistant: WitlyAssistant, form: WitlyMakeForm, lateIdea: WitlyIdea? = nil, isLooking: Bool = false, ideas: [WitlyIdea] = [], quote: String? = nil,
         author: WitlyMakeAuthor? = nil, words: String? = nil,
         page: Page = .form, library: WitlyPhotoLibraryProtocol = WitlyPhotoLibrary(),
         onIdeaGone: @escaping () -> Void = { }, onIdeaOver: @escaping (WitlyIdea.ID) -> Void = { _ in },
         onMade: @escaping (WitlyCreation) -> Void) {
        self.assistant = assistant
        self.quote = quote
        self.author = author
        self.words = words
        self.onIdeaGone = onIdeaGone
        self.onIdeaOver = onIdeaOver
        self.onMade = onMade
        latestIdeas = ideas
        self.lateIdea = lateIdea
        self.isLooking = isLooking
        _form = State(initialValue: form)
        _ideas = State(initialValue: .init(ideas, isLooking: isLooking))
        _page = State(initialValue: page)
        _photos = State(initialValue: .init(library: library))
    }
    
    /// That of an empty meme with the usual text size, until the page is measured.
    static func startHeight(in room: WitlyMakeRoom) -> CGFloat {
        549 - room.bottomInset
    }
    
    /// That it needs all of the height is known before anything is measured, so it asks for that from the start.
    private var askedHeight: CGFloat {
        guard !hasAllHeight else { return .infinity }
        return page == .form ? max(height, leastHeight ?? 0) : height
    }
    
    /// Then the kinds stay in their place by themselves.
    private var hasAllHeight: Bool {
        room.isShort || WitlyMakeRoom.scrollsWhole(dynamicTypeSize, verticalSizeClass)
    }
    
    var body: some View {
        pages
            .environment(\.witlyMakeRoom, room)
            .background(WitlyTokens.input.ignoresSafeArea())
            // On its side the iPhone has no room for a low one, and the × shows at once.
            .witlySheetHeight(askedHeight, standsLowOnItsSide: false, isChecked: true)
            // It has a × instead.
            .presentationDragIndicator(.hidden)
            .presentationCornerRadius(WitlyTokens.Make.corner)
            .presentationBackground(WitlyTokens.input)
            // Swiping it away wouldn't say whether it is still made. The × does.
            .interactiveDismissDisabled(form.isUnsettled)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in room = .current }
            .sheet(item: $openedMaking, onDismiss: makePageClosed) { start in
                WitlyMakePageSheet(start: start, assistant: assistant, place: .init(roomID: form.scope.roomID)) { openedMaking = nil }
            }
            .sheet(isPresented: $showsPopular) {
                WitlyPopularPage(assistant: assistant, roomID: form.scope.roomID)
            }
            .sheet(isPresented: $showsPhotoUse) { WitlyPhotoUseView() }
            .witlyPhotosPicker(isPresented: $isPickerPresented, limit: form.remainingPhotos) { form.readPhotos($0) }
            // Prices and limits can have changed since the last time.
            .task { await assistant.refresh() }
            .onAppear {
                // The second of two taps on what opened it would close it again, or press something in it.
                WitlyLateTaps.shared.stop(for: WitlyRestTime.makeSheet)
                countShownIdeas()
                form.sheetCameUp()
                if ideas.isLooking, !hasSaidLooking {
                    hasSaidLooking = true
                    announce(UntranslatedL10n.screenWitlyCreateSheetLookingSpoken)
                }
            }
            .onChange(of: form.isIdeaGone) { _, isGone in
                if isGone {
                    // Before the wait, as the user can swipe the sheet away during it.
                    onIdeaGone()
                    Task {
                        await keyboard.gone()
                        dismiss()
                    }
                }
            }
            .onChange(of: form.goneIdeas) { old, new in
                new.subtracting(old).forEach(onIdeaOver)
            }
            .onChange(of: form.notStoppedID, initial: true) { _, id in
                if let id {
                    openedMaking = .init(id: id, cancelNotice: form.notice)
                }
            }
            .onChange(of: form.missingPhotosLine, initial: true) { _, line in
                // Only as the sheet comes up, and not again after a look at a meme.
                if line != nil, !hasSaidMissingPhotos {
                    hasSaidMissingPhotos = true
                    announce(line)
                }
            }
            .onChange(of: form.quietLine) { _, line in announce(line) }
            .onChange(of: form.changeLine) { _, line in announce(line) }
            .onChange(of: form.notice) { _, notice in
                if let notice {
                    let texts = WitlyMakeNotice.texts(of: notice, kind: form.kind?.id ?? .image)
                    announce([texts.title, texts.message].compactMap(\.self).joined(separator: ". "))
                }
            }
            // The keyboard, a turned iPhone and another text size change all of it anyway.
            .onChange(of: focus == nil) { leastHeight = nil }
            .onChange(of: hasAllHeight) { leastHeight = nil }
            .onChange(of: dynamicTypeSize) { leastHeight = nil }
            .onChange(of: page) { AccessibilityNotification.ScreenChanged().post() }
    }
    
    // MARK: - Private
    
    private var pages: some View {
        Group {
            if let kind = form.kind {
                switch page {
                case .form:
                    formPage(kind)
                case .options where kind.takesPhotos:
                    WitlyMakeOptionsView(form: form, kind: kind, photos: photos, onHeight: { height = $0 }, onBack: showForm)
                case .options:
                    // What can be made changed meanwhile.
                    formPage(kind)
                case .bill:
                    WitlyMakeBill(form: form, kind: kind, onHeight: { height = $0 }, onBack: showForm)
                }
            } else {
                nothingToMake
            }
        }
        .background { WitlyPillMark { pillSheet.view = $0 }.allowsHitTesting(false) }
        .background { WitlyFingerMoveWatch(finger: finger).allowsHitTesting(false).accessibilityHidden(true) }
        .witlyWatchesKeyboard(keyboard)
        .onAppear {
            finger.onTouch = { [weak ideas = ideas] in ideas?.settle() }
            finger.onLift = { [weak ideas = ideas] in ideas?.lifted() }
        }
        .onChange(of: ideas.lifts) { letHintRoomGo() }
        .onChange(of: isWaitingForIdea, initial: true) { _, isWaiting in
            if isWaiting {
                keepsHintRoom = true
            } else {
                letHintRoomGo()
            }
        }
        .onChange(of: focus) { letHintRoomGo() }
        .onChange(of: form.content.prompt.isEmpty) { _, isEmpty in
            if !isEmpty {
                keepsHintRoom = false
            }
        }
        // For VoiceOver and a keyboard, which need no finger.
        .onChange(of: isInUse, initial: true) { _, isInUse in
            if isInUse {
                ideas.settle()
            }
        }
        .onChange(of: isNoteEmpty, initial: true) { _, isEmpty in
            if !isEmpty {
                ideas.noteWasFilled()
            }
        }
        .onChange(of: ideas.saysNothingFound) { _, saysNothingFound in
            if saysNothingFound {
                announce(UntranslatedL10n.screenWitlyCreateSheetNothingFound, isPolite: true)
            }
        }
        .onChange(of: latestIdeas) { ideasCame() }
        .onChange(of: lateIdea) { ideasCame() }
        .onChange(of: isLooking) { ideasCame() }
        .onChange(of: isTextComing) { isTextComing = false }
    }
    
    /// An idea that comes now will be filled in.
    private var isWaitingForIdea: Bool {
        ideas.isLooking && !ideas.isSettled && !form.startsFromPhoto
    }
    
    private var isNoteEmpty: Bool {
        form.content.prompt.isEmpty && form.content.lettering.isEmpty && !form.startsFromPhoto
    }
    
    private var starts: [WitlyMakeIdea] {
        WitlyMakeIdea.shown(of: ideas.ideas, without: form.goneIdeas, at: openedAt)
    }
    
    /// Whether the user has begun with something here.
    private var isInUse: Bool {
        focus != nil || page != .form || isPickerPresented || showsPopular || showsPhotoUse || openedMaking != nil
            || form.content.isAgreed || form.hasTried || form.isLocked
    }
    
    private func formPage(_ kind: WitlyMakeKind) -> some View {
        WitlyMakeFrame(isEditing: focus != nil, hasKeyboard: keyboard.isOnScreen) { height = $0 } head: {
            head(kind)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                if saysMissingPhotosFirst {
                    missingPhotosLine
                }
                if let quote {
                    WitlyMakeOrigin(text: quote, author: author, onUse: words.map { words in { use(words) } },
                                    canUse: !form.isLocked && words.map(form.isUsing) != true)
                        .padding(.top, room.isShort ? 6 : 16)
                }
                if focus == nil {
                    // The keyboard leaves no room for them.
                    WitlyMakeTiles(ideas: starts, waitingPlace: ideas.waitingPlace, hasTwoLines: ideas.hasLooked, isChosen: form.isChosen, onChoose: choose,
                                   onPopular: assistant.popular.isAvailable ? { openPopular() } : nil, isLocked: form.isLocked)
                        .padding(.top, 16)
                        .padding(.bottom, room.isShort ? 0 : 8)
                }
                WitlyMakeNoteLayout {
                    WitlyMakeNote(form: form, kind: kind, isTextComing: isTextComing, isWaiting: isWaitingForIdea, saysNothingFound: ideas.saysNothingFound,
                                  keepsHintRoom: keepsHintRoom, focus: $focus,
                                  onAddPhoto: { isPickerPresented = true }, onOptions: { show(.options) })
                        .padding(.top, notePadding)
                    belowNote(kind)
                    if let highest = kindWithHighestNote(besides: kind) {
                        WitlyMakeNoteRoom(form: form, kind: highest, isWaiting: isWaitingForIdea, saysNothingFound: ideas.saysNothingFound,
                                          keepsHintRoom: keepsHintRoom)
                            .padding(.top, notePadding)
                    }
                }
            }
        } foot: {
            WitlyMakeFoot(form: form, kind: kind, onTap: { focus = nil }, onGap: go, onMake: make, onFindOut: findOut,
                          onBill: { show(.bill) }, onCredits: showCredits, onMaking: showMaking, onPhotoUse: showPhotoUse)
        }
        // The kinds are its top, so it has no title for VoiceOver to read.
        .accessibilityElement(children: .contain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyCreateSheetMake)
    }
    
    private var notePadding: CGFloat {
        focus == nil || quote != nil ? 16 : 10
    }
    
    /// Only a meme has words on it besides the scene, so its note is the highest. Nil where the sheet has all of the height anyway.
    private func kindWithHighestNote(besides kind: WitlyMakeKind) -> WitlyMakeKind? {
        guard !hasAllHeight, !kind.hasLettering else { return nil }
        return form.offeredKinds.first(where: \.hasLettering)
    }
    
    private func belowNote(_ kind: WitlyMakeKind) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !saysMissingPhotosFirst {
                missingPhotosLine
            }
            if !form.usedPhotos.isEmpty {
                WitlyMakePhotoTick(form: form)
                    .accessibilityFocused($isTickFocused)
                    .disabled(form.isLocked)
                    .padding(.top, 8)
            }
            if let line = form.quietLine {
                quiet(line)
                    .accessibilityIdentifier("witly-make-line")
                    .modifier(WitlyMakeComesIntoView(value: line))
            }
            WitlyMakeFormNotice(form: form, kind: kind)
                .padding(.top, WitlyMakeFormNotice.notice(of: form) == nil ? 0 : 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    @ViewBuilder
    private func head(_ kind: WitlyMakeKind) -> some View {
        let onDone: (() -> Void)? = focus == nil ? nil : { focus = nil }
        if form.offeredKinds.count > 1 {
            WitlyMakeKindHead(kinds: form.offeredKinds, selection: kind.id, isLocked: form.isLocked, onDone: onDone, onClose: close, onChoose: choose)
        } else {
            WitlyMakeHead(onDone: onDone, onClose: close) {
                WitlyMakeTitle(text: UntranslatedL10n.screenWitlyCreateSheetTitle(kind.name.lowercased()))
            }
        }
    }
    
    /// Where all of the page scrolls, the note is far below the edge as the sheet comes up. So the line stands right under the title there.
    private var saysMissingPhotosFirst: Bool {
        WitlyMakeRoom.scrollsWhole(dynamicTypeSize, verticalSizeClass)
    }
    
    /// On a small iPhone it can be out of sight under the note too. It comes into sight only the first time: once the iPhone is turned it stands
    /// elsewhere, and somebody may be reading or typing further down by then.
    @ViewBuilder
    private var missingPhotosLine: some View {
        if let line = form.missingPhotosLine {
            // On the left under the title, as all that is around it there. In the middle under the note.
            quiet(line, isCentred: !saysMissingPhotosFirst)
                .accessibilityIdentifier("witly-make-missing-photos")
                .modifier(WitlyMakeComesIntoView(value: line, hasCome: $hasShownMissingPhotos))
        }
    }
    
    private func quiet(_ line: String, isCentred: Bool = true) -> some View {
        Text(line)
            .font(WitlyTokens.Fonts.note)
            .foregroundStyle(WitlyTokens.Make.quiet)
            .multilineTextAlignment(isCentred ? .center : .leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: isCentred ? .center : .leading)
            .padding(.top, 8)
    }
    
    private var nothingToMake: some View {
        WitlyMakeFrame { height = $0 } head: {
            WitlyMakeHead(onClose: close) { WitlyMakeTitle(text: UntranslatedL10n.screenWitlyCreateMakeSomething) }
        } content: {
            Group {
                if assistant.creations.makeKinds == nil, assistant.creations.loadState == .loading {
                    ProgressView()
                        .accessibilityLabel(L10n.commonLoading)
                        .frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    // Also with an older server, which says no prices.
                    WitlyMakeNotice(notice: assistant.creations.isOffline ? .noSignal : .problem(.unavailable),
                                    action: assistant.creations.loadState == .failed ? .init(title: L10n.actionTryAgain, perform: reload) : nil,
                                    background: WitlyTokens.Make.note)
                }
            }
            .padding(.top, 16)
        } foot: { }
    }
    
    /// The short hint can need fewer lines. The note gets lower then, but never under a finger or while it is typed in.
    private func letHintRoomGo() {
        guard keepsHintRoom else { return }
        Task {
            if finger.isDownOrJustLifted() {
                // A tap gives the field the cursor only after the finger has lifted.
                try? await Task.sleep(for: WitlyFinger.time)
            }
            guard !finger.isDown, focus == nil, !isWaitingForIdea else { return }
            withAnimation(reduceMotion ? nil : WitlyTokens.Make.ideasCome) { keepsHintRoom = false }
        }
    }
    
    /// Takes them in, and fills the best one in if nobody has begun with anything here.
    private func ideasCame() {
        var isFilledIn = false
        withAnimation(reduceMotion ? nil : WitlyTokens.Make.ideasCome) {
            ideas.take(latestIdeas, isLooking: isLooking)
            if let lateIdea, ideas.canFillIn, starts.contains(.witly(lateIdea)) {
                isFilledIn = form.fillInLate(lateIdea)
            }
        }
        countShownIdeas()
        if isFilledIn {
            isTextComing = !reduceMotion
            announce(UntranslatedL10n.screenWitlyCreateSheetIdeaFilledIn)
        }
    }
    
    // MARK: - What a tap does
    
    private func countShownIdeas() {
        assistant.creations.counts.shown(starts.compactMap(\.witlyIdea))
    }
    
    private func choose(_ idea: WitlyMakeIdea) {
        ideas.settle()
        if let idea = idea.witlyIdea, !form.isChosen(.witly(idea)) {
            assistant.creations.counts.tapped(idea)
        }
        form.choose(idea)
    }
    
    private func use(_ words: String) {
        ideas.settle()
        form.use(words: words)
        announce(UntranslatedL10n.screenWitlyCreateSheetWordsAdded)
    }
    
    private func choose(_ kind: WitlyCreationKind) {
        guard !form.isLocked else { return }
        if !hasAllHeight, height.isFinite {
            leastHeight = max(height, leastHeight ?? 0)
        }
        withAnimation(reduceMotion ? nil : WitlyTokens.Make.kindChange) {
            form.change(to: kind, beside: ideas)
        }
        if focus == .lettering, form.kind?.boxes.contains(where: { $0.id == .lettering }) != true {
            focus = .prompt
        }
    }
    
    /// To what is missing.
    private func go(to gap: WitlyMakeForm.Gap) {
        switch gap {
        case .prompt: focus = .prompt
        case .lettering: focus = .lettering
        case .consent:
            focus = nil
            isTickFocused = true
        }
    }
    
    private func show(_ page: Page) {
        focus = nil
        self.page = page
    }
    
    /// In a chat the sheet that floats there takes the place of this one. Not when something is written here, which would be lost.
    private func openPopular() {
        if form.isUntouched, opensPopularInChat?() == true { return }
        showsPopular = true
    }
    
    private func showForm() {
        page = .form
    }
    
    private func close() {
        Task {
            if await form.cancel() {
                // "Done" may have been tapped just before.
                await keyboard.gone()
                dismiss()
            }
        }
    }
    
    private func make() {
        close(with: form.startMaking())
    }
    
    private func findOut() {
        close(with: form.startFindingLostOrder())
    }
    
    /// Once there is something. Nil if nothing was started.
    private func close(with creation: Task<WitlyCreation?, Never>?) {
        guard let creation else { return }
        let making = assistant.making
        let travel = making.travel
        let pillPlace = travel.expect(from: pillSheet, roomID: form.scope.roomID, held: making.pill)
        Task {
            guard let creation = await creation.value else {
                if let pillPlace {
                    travel.giveUp(pillPlace)
                }
                return
            }
            if let idea = form.idea {
                onIdeaOver(idea.id)
            }
            // The answer can be there before the keyboard has gone.
            await keyboard.gone()
            onMade(creation)
            dismiss()
            if let pillPlace {
                await showPill(about: creation, at: pillPlace)
            }
        }
    }
    
    /// Goes on after the sheet has closed.
    private func showPill(about creation: WitlyCreation, at place: WitlyPillPlace) async {
        let making = assistant.making
        guard let content = making.content(of: [creation]) else {
            making.travel.giveUp(place)
            return
        }
        await making.travel.go(from: pillSheet, to: place, held: making.pill(besides: creation.id),
                               pill: WitlyTravellingPill(content: content, assistant: assistant, accent: accent), reduceMotion: reduceMotion) {
            var announcement = AttributedString(making.title(of: creation))
            // VoiceOver also reads the page that comes back from behind the sheet.
            announcement.accessibilitySpeechAnnouncementPriority = .high
            AccessibilityNotification.Announcement(announcement).post()
        } onOpen: {
            place.onOpen(creation)
        }
    }
    
    private func reload() {
        Task { await assistant.refresh() }
    }
    
    /// Whatever is in the way of another one, also if another phone asked for it.
    private func showMaking() {
        openedMaking = assistant.creations.creations.last(where: \.isInProgress).map { .init(id: $0.id) }
    }
    
    /// After Cancel there is nothing left to do here.
    private func makePageClosed() {
        if form.notStoppedID != nil {
            dismiss()
        }
    }
    
    private func showPhotoUse() {
        showsPhotoUse = true
    }
    
    private func showCredits() {
        assistant.actions.send(.showCredits)
    }
    
    /// - Parameter isPolite: it waits until VoiceOver has said what it is saying.
    private func announce(_ text: String?, isPolite: Bool = false) {
        guard let text else { return }
        var announcement = AttributedString(text)
        if isPolite {
            announcement.accessibilitySpeechAnnouncementPriority = .low
        }
        Task {
            // Moving to another field would talk over it.
            try? await Task.sleep(for: .milliseconds(500))
            AccessibilityNotification.Announcement(announcement).post()
        }
    }
}

/// Gone at once, and back softly.
private struct WitlyMakeTextFade: ViewModifier {
    let isTextComing: Bool
    
    func body(content: Content) -> some View {
        content
            .opacity(isTextComing ? 0 : 1)
            .animation(isTextComing ? nil : WitlyTokens.Make.ideasCome, value: isTextComing)
    }
}

private extension WitlyMakeKind {
    var hasLettering: Bool {
        boxes.contains { $0.id == .lettering }
    }
}

/// The note, what stands right below it, and the unseen `WitlyMakeNoteRoom` if there is one. All of it is as high as with the higher of the two
/// notes, so that the sheet keeps its height with every kind. What is free is at the end, above the price.
private nonisolated struct WitlyMakeNoteLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.init(width: proposal.width, height: nil)) }
        guard sizes.count > 1 else { return sizes.first ?? .zero }
        let note = max(sizes[0].height, sizes.count > 2 ? sizes[2].height : 0)
        return .init(width: proposal.width ?? sizes.map(\.width).max() ?? 0, height: note + sizes[1].height)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let proposal = ProposedViewSize(width: bounds.width, height: nil)
        for (index, subview) in subviews.enumerated() {
            let y = index == 1 ? subviews[0].sizeThatFits(proposal).height : 0
            subview.place(at: .init(x: bounds.minX, y: bounds.minY + y), proposal: proposal)
        }
    }
}

/// As high as `WitlyMakeNote` of another kind with what is filled in now, and never seen. Its fields are real ones, as a text has other heights.
private struct WitlyMakeNoteRoom: View {
    let form: WitlyMakeForm
    let kind: WitlyMakeKind
    let isWaiting: Bool
    let saysNothingFound: Bool
    let keepsHintRoom: Bool
    
    @Environment(\.witlyMakeRoom) private var room
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                if form.content.prompt.isEmpty {
                    ForEach(hints, id: \.self) { hint in
                        Text(hint)
                            .fontWeight(.medium)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                TextField("", text: .constant(form.content.prompt), axis: .vertical)
                    .lineLimit(2...2)
            }
            .font(WitlyTokens.Fonts.bodyStrong)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
            ZStack(alignment: .topLeading) {
                if form.content.lettering.isEmpty {
                    Text(UntranslatedL10n.screenWitlyCreateSheetLettering)
                        .fixedSize(horizontal: false, vertical: true)
                }
                TextField("", text: .constant(form.content.lettering), axis: .vertical)
                    .lineLimit(1...1000)
            }
            .font(WitlyTokens.Fonts.body)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            if kind.takesPhotos {
                // The button for a photo.
                Color.clear.frame(height: WitlyTokens.tapSize)
            }
        }
        .padding(.top, 16)
        .padding(.horizontal, room.isNarrow ? 12 : 16)
        .padding(.bottom, 10)
        .disabled(true)
        .hidden()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
    
    private var hints: [String] {
        let name = kind.name.lowercased()
        let waiting = UntranslatedL10n.screenWitlyCreateSheetDescribeOrWait(name)
        let usual = kind.takesPhotos && !form.usedPhotos.isEmpty ? UntranslatedL10n.screenWitlyCreateSheetSceneOrKeepPhoto
            : UntranslatedL10n.screenWitlyCreateSheetDescribePlaceholder(name)
        let shown = isWaiting ? waiting : saysNothingFound ? UntranslatedL10n.screenWitlyCreateSheetNothingFound : usual
        return keepsHintRoom && shown != waiting ? [shown, waiting] : [shown]
    }
}

/// The one place to write in: the scene, and below it the words on a meme and its photo, or the photo and the shape.
private struct WitlyMakeNote: View {
    @Bindable var form: WitlyMakeForm
    let kind: WitlyMakeKind
    /// For a moment, when Witly fills it in. Then the words fade in.
    let isTextComing: Bool
    /// An idea that comes now will be filled in.
    let isWaiting: Bool
    /// Witly looked for an idea and has none.
    let saysNothingFound: Bool
    /// The empty note is as high as with the hint that waits for one.
    let keepsHintRoom: Bool
    let focus: FocusState<WitlyMakeKind.Box.Field?>.Binding
    let onAddPhoto: () -> Void
    let onOptions: () -> Void
    
    @Environment(\.witlyMakeRoom) private var room
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    private var isTyping: Bool {
        focus.wrappedValue != nil
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let box = kind.boxes.first(where: { $0.id == .prompt }) {
                scene(box)
            }
            ZStack(alignment: .leading) {
                if let box = kind.boxes.first(where: { $0.id == .lettering }) {
                    VStack(alignment: .leading, spacing: 8) {
                        lettering(box)
                        if kind.takesPhotos {
                            // The shape is on the page behind it, once there is a photo.
                            photoButton
                                .font(WitlyTokens.Fonts.note.weight(.medium))
                                .foregroundStyle(WitlyTokens.Make.quiet)
                        }
                    }
                    .transition(.opacity)
                } else {
                    settings
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        }
        .padding(.top, 16)
        .padding(.horizontal, room.isNarrow ? 12 : 16)
        .padding(.bottom, 10)
        .background(WitlyTokens.Make.note, in: .rect(cornerRadius: WitlyTokens.Make.noteCorner))
        .overlay {
            if isTyping {
                RoundedRectangle(cornerRadius: WitlyTokens.Make.noteCorner)
                    .strokeBorder(WitlyTokens.Make.quiet, lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
        }
        // Not before the field has given up the keyboard, as iOS may still put a correction in.
        .disabled(form.isLocked && !isTyping)
    }
    
    // MARK: - Private
    
    private func scene(_ box: WitlyMakeKind.Box) -> some View {
        let usualHint = form.canKeepPhoto ? UntranslatedL10n.screenWitlyCreateSheetSceneOrKeepPhoto
            : UntranslatedL10n.screenWitlyCreateSheetDescribePlaceholder(kind.name.lowercased())
        let waitingHint = UntranslatedL10n.screenWitlyCreateSheetDescribeOrWait(kind.name.lowercased())
        // Both are announced, and are no name for the field.
        let passingHint = isWaiting ? waitingHint : saysNothingFound ? UntranslatedL10n.screenWitlyCreateSheetNothingFound : nil
        return ZStack(alignment: .topLeading) {
            if form.content.prompt.isEmpty {
                // The field's own placeholder stays on one line. This makes the note as high as all of it.
                placeholder(passingHint ?? usualHint)
                    .id(isWaiting ? 1 : saysNothingFound ? 2 : 0)
                    .transition(.opacity)
                if keepsHintRoom {
                    placeholder(waitingHint)
                        .hidden()
                }
            }
            // Its own one isn't seen, and is there for VoiceOver.
            TextField(text: $form.content.prompt, prompt: passingHint != nil ? nil : Text(usualHint).foregroundStyle(.clear), axis: .vertical) { }
                .foregroundStyle(WitlyTokens.ink)
                .witlyMakeLines(2, upTo: 2)
                .modifier(WitlyMakeTextFade(isTextComing: isTextComing))
                .focused(focus, equals: .prompt)
                .accessibilityLabel(UntranslatedL10n.screenWitlyCreateSheetDescribe(kind.name.lowercased()))
                .accessibilityIdentifier("witly-make-prompt")
        }
        .font(WitlyTokens.Fonts.bodyStrong)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
        .contentShape(.rect)
        .onTapGesture { focus.wrappedValue = .prompt }
        .overlay(alignment: .bottomTrailing) { counter(box) }
        .witlyKeepsAboveKeyboard(text: form.content.prompt, isFocused: focus.wrappedValue == .prompt)
    }
    
    /// All of a hint, never cut.
    private func placeholder(_ text: String) -> some View {
        Text(text)
            .fontWeight(.medium)
            .foregroundStyle(WitlyTokens.Make.quiet)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityHidden(true)
    }
    
    private func lettering(_ box: WitlyMakeKind.Box) -> some View {
        ZStack(alignment: .topLeading) {
            if form.content.lettering.isEmpty {
                // The field's own placeholder stays on one line, where large text has no room.
                Text(UntranslatedL10n.screenWitlyCreateSheetLettering)
                    .foregroundStyle(WitlyTokens.Make.quiet)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
            TextField("", text: $form.content.lettering, axis: .vertical)
                .foregroundStyle(WitlyTokens.ink)
                .witlyMakeLines(1)
                .modifier(WitlyMakeTextFade(isTextComing: isTextComing))
                .focused(focus, equals: .lettering)
                .submitLabel(.done)
                // The model chooses where lines break, so the return key ends typing.
                .onChange(of: form.content.lettering) { old, new in
                    guard new.contains(where: \.isNewline) else { return }
                    if new.count == old.count + 1 {
                        form.content.lettering = old
                        focus.wrappedValue = nil
                    } else {
                        form.content.lettering = new.split(whereSeparator: \.isNewline).joined(separator: " ")
                    }
                }
                .accessibilityLabel(UntranslatedL10n.screenWitlyCreateSheetLettering)
                .accessibilityIdentifier("witly-make-lettering")
        }
        .font(WitlyTokens.Fonts.body)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .contentShape(.rect)
        .onTapGesture { focus.wrappedValue = .lettering }
        .overlay(alignment: .bottomTrailing) { counter(box) }
        .witlyKeepsAboveKeyboard(text: form.content.lettering, isFocused: focus.wrappedValue == .lettering)
    }
    
    /// In the gap below the field, where it moves nothing.
    @ViewBuilder
    private func counter(_ box: WitlyMakeKind.Box) -> some View {
        if let text = form.counter(for: box) {
            Text(text)
                .font(WitlyTokens.Fonts.smallest.monospacedDigit())
                .foregroundStyle(box.left(in: box.id == .prompt ? form.content.prompt : form.content.lettering) < 0 ? WitlyTokens.danger : WitlyTokens.Make.quiet)
                .fixedSize()
                .offset(y: 8)
                .allowsHitTesting(false)
        }
    }
    
    private var settings: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                photoButton.fixedSize()
                Spacer(minLength: 0)
                optionsButton.fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                photoButton
                optionsButton
            }
        }
        .font(WitlyTokens.Fonts.note.weight(.medium))
        .foregroundStyle(WitlyTokens.Make.quiet)
    }
    
    /// The first one opens the pictures of the phone. After that the page with all of them is a better place to change one.
    private var photoButton: some View {
        WitlySteadyButton(action: form.usedPhotos.isEmpty && !form.isReadingPhoto ? onAddPhoto : onOptions) {
            HStack(spacing: 6) {
                if let first = form.usedPhotos.first {
                    Image(uiImage: first.image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 38, height: 42)
                        .clipShape(.rect(cornerRadius: 9))
                        .overlay(alignment: .topTrailing) {
                            if form.usedPhotos.count > 1 {
                                WitlyMakePhotoCount(count: form.usedPhotos.count)
                                    .offset(x: 6, y: -6)
                            }
                        }
                        .padding(.trailing, form.usedPhotos.count > 1 ? 4 : 0)
                        .accessibilityHidden(true)
                }
                if form.isReadingPhoto {
                    ProgressView()
                        .accessibilityHidden(true)
                } else if form.usedPhotos.isEmpty {
                    Image(systemName: "photo")
                        .font(.system(size: 17))
                        .accessibilityHidden(true)
                }
                Text(photoTitle)
                    .multilineTextAlignment(.leading)
            }
            .frame(minHeight: WitlyTokens.tapSize)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(form.isReadingPhoto ? L10n.commonLoading : "")
        .accessibilityIdentifier("witly-make-photo")
    }
    
    private var photoTitle: String {
        switch form.usedPhotos.count {
        case 0: UntranslatedL10n.screenWitlyCreateAddPhoto
        case 1: UntranslatedL10n.screenWitlyCreateChangePhoto
        default: UntranslatedL10n.screenWitlyCreateSheetPhotoCount(form.usedPhotos.count)
        }
    }
    
    private var optionsButton: some View {
        WitlySteadyButton(action: onOptions) {
            HStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16))
                Text(WitlyMakeOptionsView.summary(of: form).witlyParts(at: dynamicTypeSize))
                    .multilineTextAlignment(.leading)
            }
            .frame(minHeight: WitlyTokens.tapSize)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(form.seconds == nil ? UntranslatedL10n.screenWitlyCreateSheetChangeShape : UntranslatedL10n.screenWitlyCreateSheetChangeShapeAndLength)
        .accessibilityValue(WitlyMakeOptionsView.summary(of: form))
        .accessibilityIdentifier("witly-make-options")
    }
}

/// How many photos there are, on the first of them.
private struct WitlyMakePhotoCount: View {
    let count: Int
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        Text(count.formatted())
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(accent.onFill)
            .frame(width: 18, height: 18)
            .background(accent.fill, in: .circle)
    }
}

// MARK: - Previews

#if DEBUG
/// Its states are in `WitlyMadeUpMakeScreen`. Not a `TestablePreview`, as made-up data isn't in a release build.
struct WitlyMakeSheet_Previews: PreviewProvider {
    static let assistant = WitlyAssistant(askService: WitlyPreviewAskService(),
                                          creationService: WitlyPreviewCreationService(creations: [], makeKinds: WitlyMadeUp.kinds),
                                          historyService: WitlyPreviewAskHistoryService(),
                                          loadCredits: { .init(tokensRemaining: 50000, tokensAllocated: 2_000_000) },
                                          sources: WitlyPreviewSourceLoader())
    
    static var previews: some View {
        ForEach(WitlyCreationKind.allCases, id: \.self) { kind in
            Color.gray
                .sheet(isPresented: .constant(true)) {
                    WitlyMakeSheet(assistant: assistant, draft: .init(scope: .inbox, kind: kind, prompt: "A singer in a red cape")) { _ in }
                }
                .previewDisplayName(kind.rawValue)
        }
    }
}
#endif
