//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The small accent pill used for every secondary action in Suggestions, Ask Witly and Create.
struct WitlyPillButton: View {
    let title: String
    var icon: KeyPath<CompoundIcons, Image>?
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    CompoundIcon(icon, size: .xSmall, relativeTo: .compound.bodySMSemibold)
                }
                Text(title)
                    .font(.compound.bodySMSemibold)
            }
            .foregroundStyle(WitlyBrand.colorScheme.accentText)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(WitlyBrand.colorScheme.accentTint, in: Capsule())
            .witlyTouchArea()
        }
        .buttonStyle(.plain)
    }
}

/// An entry of Witly's own in the menu of a message.
struct WitlyMessageMenuLabel: View {
    let title: String
    
    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: "sparkles")
                // As wide as the icons of the other entries, so that the titles line up.
                .scaledFrame(size: 24)
        }
        .foregroundStyle(WitlyBrand.colorScheme.accentText)
    }
}

/// The ✨ mark as a round button: the entry to Witly in a chat and in the inbox.
struct WitlySparklesLabel: View {
    var body: some View {
        Image(systemName: "sparkles")
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(WitlyBrand.colorScheme.accentText)
            .frame(width: 36, height: 36)
            .background(WitlyBrand.colorScheme.accentTint, in: Circle())
            .witlyTouchArea()
    }
}

/// The way into Ask Witly from the inbox.
struct WitlyAskToolbarButton: View {
    let action: () -> Void
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.isInSidebar) private var isInSidebar
    
    var body: some View {
        Button(action: action) {
            // Beside the title there is no room for the words with large text or in a sidebar.
            if dynamicTypeSize.isAccessibilitySize || isInSidebar {
                WitlySparklesLabel()
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                    Text(UntranslatedL10n.screenWitlyAskTitle)
                        .lineLimit(1)
                        .fixedSize()
                }
                .font(.compound.bodyMDSemibold)
                .foregroundStyle(WitlyBrand.colorScheme.accentText)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(WitlyBrand.colorScheme.accentTint, in: Capsule())
                .witlyTouchArea()
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyAskTitle)
    }
}

/// A round, quiet button of 44 points, as at the top of Witly's sheets.
struct WitlyRoundButton: View {
    let icon: KeyPath<CompoundIcons, Image>
    let accessibilityLabel: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            CompoundIcon(icon, size: .small, relativeTo: .compound.bodyLG)
                // Larger ones don't fit in the circle.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(.compound.iconPrimary)
                .frame(width: 44, height: 44)
                .background(Color.compound.bgSubtleSecondary, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// A full-width accent button, for the one thing a screen is for.
struct WitlyPrimaryButton: View {
    let title: String
    var isBusy = false
    let action: () -> Void
    
    @Environment(\.isEnabled) private var isEnabled
    
    var body: some View {
        WitlySteadyButton(action: action) {
            HStack(spacing: 8) {
                if isBusy {
                    ProgressView()
                        .tint(.compound.textDisabled)
                }
                Text(title)
                    .font(.compound.bodyLGSemibold)
            }
            .foregroundStyle(isEnabled ? WitlyBrand.colorScheme.onAccent : .compound.textDisabled)
            // Only large text is high enough to need it.
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(isEnabled ? WitlyBrand.colorScheme.accent : .compound.bgSubtleSecondary, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// A quiet card that says what is going on, with at most one thing to do about it.
struct WitlyNoticeCard: View {
    let title: String
    var message: String?
    var actionTitle: String?
    var actionIdentifier: String?
    var action: (() -> Void)?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.compound.bodyMDSemibold)
                    .foregroundStyle(.compound.textPrimary)
                if let message {
                    Text(message)
                        .font(.compound.bodyMD)
                        .foregroundStyle(.compound.textSecondary)
                }
            }
            // Large text would be cut off otherwise.
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            
            if let actionTitle, let action {
                WitlyPillButton(title: actionTitle, action: action)
                    .accessibilityIdentifier(actionIdentifier ?? "")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(Color.compound.bgSubtleSecondary, in: RoundedRectangle(cornerRadius: 14))
    }
}

/// The text field with its round send button, used for asking and for steering suggestions.
struct WitlyMessageField<Attachment: View>: View {
    @Binding var text: String
    let placeholder: String
    /// Shown instead of the placeholder while the field can't be used.
    var disabledReason: String?
    var isBusy = false
    /// Something besides text is ready to be sent.
    var hasAttachment = false
    let sendLabel: String
    let isFocused: FocusState<Bool>.Binding
    let onSend: () -> Void
    @ViewBuilder var attachment: () -> Attachment
    
    private var canSend: Bool {
        disabledReason == nil && !isBusy && (hasAttachment || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
    
    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                attachment()
                
                if let disabledReason {
                    Text(disabledReason)
                        .font(.compound.bodyLG)
                        .foregroundStyle(.compound.textDisabled)
                } else {
                    TextField(placeholder, text: $text, axis: .vertical)
                        .font(.compound.bodyLG)
                        .foregroundStyle(.compound.textPrimary)
                        .lineLimit(1...5)
                        .focused(isFocused)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 11)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Color.compound.bgSubtleSecondary, in: RoundedRectangle(cornerRadius: 22))
            
            // precheck:ignore steady-buttons: beside the message field and outside of the ScrollView, where a drag scrolls nothing (§13)
            Button(action: onSend) {
                Group {
                    if isBusy {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(canSend ? WitlyBrand.colorScheme.onAccent : .compound.iconDisabled)
                    }
                }
                .frame(width: 44, height: 44)
                .background(canSend ? WitlyBrand.colorScheme.accent : .compound.bgSubtleSecondary, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .accessibilityLabel(sendLabel)
        }
    }
}

extension WitlyMessageField where Attachment == EmptyView {
    init(text: Binding<String>, placeholder: String, disabledReason: String? = nil, isBusy: Bool = false,
         sendLabel: String, isFocused: FocusState<Bool>.Binding, onSend: @escaping () -> Void) {
        self.init(text: text, placeholder: placeholder, disabledReason: disabledReason, isBusy: isBusy,
                  sendLabel: sendLabel, isFocused: isFocused, onSend: onSend) { EmptyView() }
    }
}

/// Grey lines in place of text that is on its way.
struct WitlySkeletonLines: View {
    /// The width of each line as a part of the space there is.
    var widths: [CGFloat] = [0.9, 0.6]
    
    var body: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(widths.enumerated()), id: \.offset) { _, width in
                    Capsule()
                        .fill(Color.compound.borderInteractiveSecondary)
                        .frame(width: geometry.size.width * width, height: 8)
                }
            }
        }
        .frame(height: CGFloat(widths.count) * 16 - 8)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Makes a small control as easy to hit as a full-size one without changing how it is laid out or drawn.
    func witlyTouchArea() -> some View {
        contentShape(Rectangle().inset(by: -4))
    }
}

extension View {
    /// For a text field that is in use. Its cursor shows that, in the accent's text colour (`tint`), so there is an outline only with
    /// Increase Contrast.
    func witlyFieldMark(isInUse: Bool, in shape: some InsettableShape) -> some View {
        modifier(WitlyFieldMark(isInUse: isInUse, shape: shape))
    }
}

private struct WitlyFieldMark<Outline: InsettableShape>: ViewModifier {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.colorSchemeContrast) private var contrast
    
    let isInUse: Bool
    let shape: Outline
    
    func body(content: Content) -> some View {
        content.overlay {
            if isInUse, contrast == .increased {
                shape.strokeBorder(accent.text, lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - Previews

struct WitlyControls_Previews: PreviewProvider, TestablePreview {
    private struct Field: View {
        @State var text: String
        var disabledReason: String?
        var isBusy = false
        @FocusState private var isFocused: Bool
        
        var body: some View {
            WitlyMessageField(text: $text, placeholder: "What do you want to say?", disabledReason: disabledReason,
                              isBusy: isBusy, sendLabel: "Send", isFocused: $isFocused) { }
        }
    }
    
    static var previews: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                WitlySparklesLabel()
                WitlyAskToolbarButton { }
                WitlyPillButton(title: "Suggest replies") { }
                WitlyPillButton(title: "Create", icon: \.image) { }
                WitlyRoundButton(icon: \.close, accessibilityLabel: "Close") { }
            }
            WitlyNoticeCard(title: "Couldn't get suggestions", message: "Check your connection, then try again.",
                            actionTitle: "Try again") { }
            WitlySkeletonLines()
            Field(text: "")
            Field(text: "Tell them I'm running late")
            Field(text: "", disabledReason: "Available again on 1 January")
            Field(text: "", isBusy: true)
            WitlyPrimaryButton(title: "Make picture") { }
            WitlyPrimaryButton(title: "Make picture") { }
                .disabled(true)
        }
        .padding(16)
        .previewLayout(.sizeThatFits)
    }
}
