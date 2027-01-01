//
// Copyright 2025 Element Creations Ltd.
// Copyright 2023-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import SwiftUI

protocol AlertProtocol {
    var title: String { get }
}

extension View {
    func alert<Item: AlertProtocol, Actions: View, Message: View>(item: Binding<Item?>, @ViewBuilder actions: (Item) -> Actions, @ViewBuilder message: (Item) -> Message) -> some View {
        let binding = Binding<Bool>(get: {
            item.wrappedValue != nil
        }, set: { newValue in
            if !newValue {
                item.wrappedValue = nil
            }
        })
        return alert(item.wrappedValue?.title ?? "", isPresented: binding, presenting: item.wrappedValue, actions: actions, message: message)
    }
    
    // periphery: ignore - not used yet but might be useful
    func alert<Item: AlertProtocol, Actions: View>(item: Binding<Item?>, @ViewBuilder actions: (Item) -> Actions) -> some View {
        let binding = Binding<Bool>(get: {
            item.wrappedValue != nil
        }, set: { newValue in
            if !newValue {
                item.wrappedValue = nil
            }
        })
        return alert(item.wrappedValue?.title ?? "", isPresented: binding, presenting: item.wrappedValue, actions: actions)
    }
}

/// A type that describes an alert to be shown to the user.
///
/// The alert info can be added to the view state bindings and used as an alert's `item`:
/// ```
/// view
///     .alert(item: $context.alertInfo)
/// ```
struct AlertInfo<T: Hashable>: Identifiable, AlertProtocol {
    // The button types live outside this generic type, otherwise the default
    // primaryButton would need T's (possibly isolated) Hashable conformance.
    typealias AlertButton = AlertInfoButton
    typealias AlertTextField = AlertInfoTextField
    
    /// An identifier that can be used to distinguish one error from another.
    let id: T
    /// The alert's title.
    let title: String
    /// The alert's message (optional).
    var message: String?
    /// The alert's primary button title and action. Defaults to an Ok button with no action.
    var primaryButton = AlertButton(title: L10n.actionOk, action: nil)
    /// The alert's secondary button title and action.
    var secondaryButton: AlertButton?
    /// The alert's displayed text fields.
    var textFields: [AlertTextField]?
    /// The alert's additional buttons displayed vertically above the primary button.
    var verticalButtons: [AlertButton]?
    /// WITLY SEAM (question-card): shown as a card of ours by `witlyAlert(item:)`.
    var witlyIsCard = false
}

extension AlertInfo {
    /// Initialises the type with a generic title and message for an unknown error along with the default Ok button.
    /// - Parameters:
    ///   - id: An ID that identifies the error.
    ///   - error: The Error that occurred.
    init(id: T) {
        self.id = id
        title = L10n.commonError
        message = L10n.errorUnknown
    }
    
    // periphery: ignore - might be useful in the future
    /// Initialises the type with the title from an `Error`'s localised description along with the default Ok button.
    ///
    /// Currently this initialiser creates an alert for every error, however in the future it may be updated to filter
    /// out some specific errors such as cancellation and networking issues that create too much noise or are
    /// indicated to the user using other mechanisms.
    init(error: Error) where T == String {
        self.init(id: error.localizedDescription,
                  title: error.localizedDescription)
    }
}

struct AlertInfoButton: Identifiable {
    let id = UUID()
    let title: String
    var role: ButtonRole?
    var witlyIsMain = false // WITLY SEAM (question-cancel)
    let action: (() -> Void)?
}

// WITLY SEAM (question-cancel)
extension AlertInfo {
    /// Return on a keyboard takes the way out of a question with a red button. By itself iOS presses the red one.
    /// Where a button is the main one it takes that, and iOS makes it stand out.
    func witlyShortcut(for button: AlertButton) -> KeyboardShortcut? {
        if let main = verticalButtons?.first(where: \.witlyIsMain) {
            return button.id == main.id ? .defaultAction : nil
        }
        let buttons = [primaryButton, secondaryButton].compactMap(\.self) + (verticalButtons ?? [])
        return button.role == .cancel && buttons.contains { $0.role == .destructive } ? .defaultAction : nil
    }
}

struct AlertInfoTextField: Identifiable {
    let id = UUID()
    let placeholder: String
    let text: Binding<String>
    let autoCapitalization: TextInputAutocapitalization
    let autoCorrectionDisabled: Bool
}

extension View {
    func alert<T: Hashable>(item: Binding<AlertInfo<T>?>) -> some View {
        alert(item: item) { item in
            if let verticalButtons = item.verticalButtons {
                ForEach(verticalButtons) { button in
                    Button(button.title, role: button.role) {
                        button.action?()
                    }
                    .keyboardShortcut(item.witlyShortcut(for: button)) // WITLY SEAM (question-cancel)
                }
            }
            
            if let textFields = item.textFields {
                VStack(spacing: 24) {
                    ForEach(textFields) { textField in
                        TextField(textField.placeholder, text: textField.text)
                            .textInputAutocapitalization(textField.autoCapitalization)
                            .autocorrectionDisabled(textField.autoCorrectionDisabled)
                    }
                }
            }
            
            Button(item.primaryButton.title, role: item.primaryButton.role) {
                item.primaryButton.action?()
            }
            .keyboardShortcut(item.witlyShortcut(for: item.primaryButton)) // WITLY SEAM (question-cancel)
            .accessibilityIdentifier(A11yIdentifiers.alertInfo.primaryButton)
            
            if let secondaryButton = item.secondaryButton {
                Button(secondaryButton.title, role: secondaryButton.role) {
                    secondaryButton.action?()
                }
                .keyboardShortcut(item.witlyShortcut(for: secondaryButton)) // WITLY SEAM (question-cancel)
                .accessibilityIdentifier(A11yIdentifiers.alertInfo.secondaryButton)
            }
        } message: { item in
            if let message = item.message {
                Text(message)
            }
        }
    }
}
