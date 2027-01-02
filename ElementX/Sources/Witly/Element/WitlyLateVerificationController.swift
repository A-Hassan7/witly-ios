//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine

/// Stands in for the controller of the checks with emoji where the app has none, as making it failed. Each request tries to get it again, and
/// fails as any other request if there still is none, so the page says that it didn't work and has "Try again".
final class WitlyLateVerificationController: SessionVerificationControllerProxyProtocol {
    let actions = PassthroughSubject<SessionVerificationControllerProxyAction, Never>()
    
    private let find: @MainActor () async -> SessionVerificationControllerProxyProtocol?
    private var controller: SessionVerificationControllerProxyProtocol?
    private var forwarding: AnyCancellable?
    
    /// - Parameter find: Gets the controller, which may make it first.
    init(find: @escaping @MainActor () async -> SessionVerificationControllerProxyProtocol?) {
        self.find = find
    }
    
    /// The controller of an account for a page that is about to open, or a stand-in if there is none.
    static func controller(of clientProxy: ClientProxyProtocol) -> SessionVerificationControllerProxyProtocol {
        clientProxy.sessionVerificationController ?? WitlyLateVerificationController {
            await (clientProxy as? ClientProxy)?.witlyMakeVerificationController() ?? clientProxy.sessionVerificationController
        }
    }
    
    func acknowledgeVerificationRequest(details: SessionVerificationRequestDetails) async -> Result<Void, SessionVerificationControllerProxyError> {
        await found()?.acknowledgeVerificationRequest(details: details) ?? .failure(.failedAcknowledgingVerificationRequest)
    }
    
    func acceptVerificationRequest() async -> Result<Void, SessionVerificationControllerProxyError> {
        await found()?.acceptVerificationRequest() ?? .failure(.failedAcceptingVerificationRequest)
    }
    
    func requestDeviceVerification() async -> Result<Void, SessionVerificationControllerProxyError> {
        await found()?.requestDeviceVerification() ?? .failure(.failedRequestingVerification)
    }
    
    func requestOwnDeviceVerification(_ deviceID: String) async -> Result<Void, SessionVerificationControllerProxyError> {
        await found()?.requestOwnDeviceVerification(deviceID) ?? .failure(.failedRequestingVerification)
    }
    
    func requestUserVerification(_ userID: String) async -> Result<Void, SessionVerificationControllerProxyError> {
        await found()?.requestUserVerification(userID) ?? .failure(.failedRequestingVerification)
    }
    
    func startSasVerification() async -> Result<Void, SessionVerificationControllerProxyError> {
        await controller?.startSasVerification() ?? .failure(.failedStartingSasVerification)
    }
    
    func approveVerification() async -> Result<Void, SessionVerificationControllerProxyError> {
        await controller?.approveVerification() ?? .failure(.failedApprovingVerification)
    }
    
    func declineVerification() async -> Result<Void, SessionVerificationControllerProxyError> {
        await controller?.declineVerification() ?? .failure(.failedDecliningVerification)
    }
    
    func cancelVerification() async -> Result<Void, SessionVerificationControllerProxyError> {
        await controller?.cancelVerification() ?? .failure(.failedCancellingVerification)
    }
    
    // MARK: - Private
    
    private func found() async -> SessionVerificationControllerProxyProtocol? {
        if let controller { return controller }
        
        let found = await find()
        if controller == nil, let found {
            controller = found
            forwarding = found.actions.sink { [actions] in actions.send($0) }
        }
        return controller
    }
}
