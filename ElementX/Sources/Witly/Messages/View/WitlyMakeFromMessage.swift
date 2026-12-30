//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The Make sheet over a chat, opened from a message. The message stands above the empty description. It is only shown: the user
/// writes the description, and nothing goes to Witly before they tap Make.
struct WitlyMakeFromMessageSheet: View {
    let assistant: WitlyAssistant
    let message: WitlyPhotoInChat
    
    @State private var form: WitlyMakeForm
    @State private var hasPhoto = false
    
    init(assistant: WitlyAssistant, roomID: String, message: WitlyPhotoInChat) {
        self.assistant = assistant
        self.message = message
        _form = State(initialValue: Self.form(for: message, roomID: roomID, assistant: assistant))
    }
    
    var body: some View {
        WitlyMakeSheet(assistant: assistant, form: form, isInChat: true, quote: message.quote) { _ in }
            // The form takes no photo before it knows what can be made.
            .task(id: form.kind == nil) {
                guard message.isPhoto, !hasPhoto, form.kind != nil else { return }
                let photo = await message.load()
                guard !Task.isCancelled else { return }
                hasPhoto = true
                await form.addPhoto(photo)
            }
    }
    
    /// Without a description, and without the message: the form is what is sent.
    static func form(for message: WitlyPhotoInChat, roomID: String, assistant: WitlyAssistant) -> WitlyMakeForm {
        let draft = WitlyCreationDraft(scope: .room(id: roomID), kind: message.isPhoto ? .image : .meme, needsPhoto: message.isPhoto)
        return .init(draft: draft, store: assistant.creations, credits: assistant.credits)
    }
}

extension WitlyRoomSuggestionsViewModel {
    /// Hold a message and choose "Make something".
    /// - Parameter isQuoted: whether it opens the Make sheet with the message above it. Today's page is only for photos.
    func makeSomething(from item: any EventBasedTimelineItemProtocol, isQuoted: Bool = WitlyRedesign.makesFromMessages) {
        if let photo = item as? ImageRoomTimelineItem {
            makeSomething(from: photo)
            if isQuoted {
                photoToMakeFrom?.quote = Self.quote(of: photo)
            }
        } else if isQuoted {
            photoToMakeFrom = .init(id: item.id.uniqueID.value, load: { nil }, quote: item.witlyQuote, isPhoto: false)
        }
    }
    
    /// Such as "Photo · Friday, 9pm".
    static func quote(of photo: ImageRoomTimelineItem) -> String {
        let word = UntranslatedL10n.screenWitlyMessagePhoto
        return photo.hasMediaCaption ? "\(word) · \(photo.witlyQuote)" : word
    }
}
