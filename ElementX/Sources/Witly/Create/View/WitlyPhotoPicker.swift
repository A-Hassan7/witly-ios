//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import PhotosUI
import SwiftUI

extension View {
    /// The system's photo picker, which needs no access to the photo library. Hands over each photo's data, or nil
    /// for one that can't be read.
    func witlyPhotoPicker(isPresented: Binding<Bool>, limit: Int, onPick: @escaping (Data?) async -> Void) -> some View {
        witlyPhotosPicker(isPresented: isPresented, limit: limit) { loads in
            Task {
                for load in loads {
                    await onPick(load())
                }
            }
        }
    }
    
    /// The same, but it hands over the chosen photos at once, before any of them is read. That can take a while, such as from iCloud.
    func witlyPhotosPicker(isPresented: Binding<Bool>, limit: Int, onChoose: @escaping ([() async -> Data?]) -> Void) -> some View {
        modifier(WitlyPhotoPickerModifier(isPresented: isPresented, limit: limit, onChoose: onChoose))
    }
}

private struct WitlyPhotoPickerModifier: ViewModifier {
    @Binding var isPresented: Bool
    let limit: Int
    let onChoose: ([() async -> Data?]) -> Void
    
    @State private var selection: [PhotosPickerItem] = []
    
    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $isPresented, selection: $selection, maxSelectionCount: max(limit, 1), matching: .images)
            .onChange(of: selection) { _, items in
                guard !items.isEmpty else { return }
                selection = []
                onChoose(items.map { item in { try? await item.loadTransferable(type: Data.self) } })
            }
    }
}
