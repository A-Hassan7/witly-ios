//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

typealias ReportContentScreenViewModelType = StateStoreViewModelV2<ReportContentScreenViewState, ReportContentScreenViewAction>

class ReportContentScreenViewModel: ReportContentScreenViewModelType, ReportContentScreenViewModelProtocol {
    private let eventID: String
    private let senderID: String
    private let roomProxy: JoinedRoomProxyProtocol
    private let witlyBlocking: WitlyBlocking // WITLY SEAM (real block)
    private let actionsSubject: PassthroughSubject<ReportContentScreenViewModelAction, Never> = .init()
    
    var actions: AnyPublisher<ReportContentScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(eventID: String, senderID: String, roomProxy: JoinedRoomProxyProtocol, clientProxy: ClientProxyProtocol, witlyBlocking: WitlyBlocking? = nil) {
        self.eventID = eventID
        self.senderID = senderID
        self.roomProxy = roomProxy
        self.witlyBlocking = witlyBlocking ?? .init(clientProxy: clientProxy) // WITLY SEAM (real block)
        
        super.init(initialViewState: ReportContentScreenViewState(bindings: ReportContentScreenViewStateBindings(reasonText: "", ignoreUser: false)))
        
        // WITLY SEAM (real block)
        state.witlyBlockHint = WitlyBlockWords.reportHint(alsoIn: self.witlyBlocking.chat(roomProxy.id, with: senderID)?.appName)
    }
    
    // MARK: - Public
    
    override func process(viewAction: ReportContentScreenViewAction) {
        switch viewAction {
        case .cancel:
            actionsSubject.send(.cancel)
        case .submit:
            Task { await submitReport() }
        }
    }
    
    // MARK: Private
    
    private func submitReport() async {
        actionsSubject.send(.submitStarted)
        
        if case let .failure(error) = await roomProxy.reportContent(eventID, reason: state.bindings.reasonText) {
            MXLog.error("Submit Report Content failed: \(error)")
            actionsSubject.send(.submitFailed(message: error.localizedDescription))
            return
        }
        
        // Ignore the sender if the user wants to.
        if state.bindings.ignoreUser {
            // WITLY SEAM (real block)
            switch await witlyBlocking.block(senderID, in: witlyBlocking.chat(roomProxy.id, with: senderID)) {
            case .success(.done):
                break
            case .success(.blocked(let change)):
                actionsSubject.send(.witlyBlocked(change))
            case .success(.onlyInWitly(let appName)):
                // The report has arrived, so the page closes with this message.
                let words = WitlyBlockWords.onlyInWitly(isBlocked: true, appName: appName)
                actionsSubject.send(.witlyBlockedOnlyInWitly)
                state.bindings.witlyAlert = .init(id: words.title, title: words.title, message: words.message,
                                                  primaryButton: .init(title: L10n.actionOk) { [weak self] in
                                                      self?.actionsSubject.send(.submitFinished)
                                                  })
                return
            case .failure(let error):
                MXLog.error("Ignore user failed: \(error)")
                actionsSubject.send(.submitFailed(message: error.localizedDescription))
                return
            }
        }
        
        MXLog.info("Submit Report Content succeeded")
        actionsSubject.send(.submitFinished)
    }
}
