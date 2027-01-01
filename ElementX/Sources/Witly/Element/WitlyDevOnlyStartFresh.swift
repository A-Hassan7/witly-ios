//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

// The normal app that users get has nothing of this file.
#if DEBUG || WITLY_DEV
import SwiftUI

/// Only for testers, until the real pages are there: starts fresh from "Confirm your digital identity", and from Developer options while one is
/// unfinished, as the first page goes once the phone is confirmed. Witly Dev and debug builds show it if the app was launched with
/// `WITLY_START_FRESH=1` in its environment. Its texts aren't the app's.
struct WitlyStartFreshTest: ViewModifier {
    let clientProxy: ClientProxyProtocol?
    /// Whether it only shows while one is unfinished.
    var isOnlyToFinish = false
    var isOn = ProcessInfo.processInfo.environment["WITLY_START_FRESH"] == "1"
    
    @State private var isPresented = false
    
    func body(content: Content) -> some View {
        if isOn, let clientProxy, isPresented || Self.isOffered(isOnlyToFinish: isOnlyToFinish, state: state) {
            content
                .safeAreaInset(edge: .bottom) {
                    Button("Start fresh (test)") { isPresented = true }
                        .accessibilityIdentifier("witlyStartFreshTest")
                        .witlyIsFoot()
                }
                .sheet(isPresented: $isPresented) { WitlyStartFreshTestPage(clientProxy: clientProxy, isOnlyToFinish: isOnlyToFinish) }
        } else {
            content
        }
    }
    
    static func isOffered(isOnlyToFinish: Bool, state: WitlyStartFreshMark.State?) -> Bool {
        !isOnlyToFinish || state != nil
    }
    
    private var state: WitlyStartFreshMark.State? {
        (clientProxy as? ClientProxy)?.witlyFirstDeviceRecovery.flatMap { WitlyStartFreshMark(session: $0.session, defaults: .standard).state }
    }
}

private struct WitlyStartFreshTestPage: View {
    let clientProxy: ClientProxyProtocol
    let isOnlyToFinish: Bool
    
    @State private var startFresh: WitlyStartFresh?
    @State private var service: WitlyStartFreshService?
    @State private var methods = [WitlyReauthMethod]()
    @State private var method: WitlyReauthMethod?
    @State private var challenge: WitlyDeletionChallenge?
    @State private var secret = ""
    @State private var otherDevices = [WitlyDevice]()
    @State private var otherDeviceID: String?
    @State private var status = "Loading"
    @State private var isBusy = false
    
    var body: some View {
        Form {
            Section {
                Text("Older messages can’t be opened afterwards. Only with a throwaway account.")
                Text("Unfinished: \(startFresh?.state?.rawValue ?? "no"). Passcode: \(startFresh?.hasPasscode == true ? "yes" : "no")")
                Text(status).accessibilityIdentifier("witlyStartFreshTestStatus")
            }
            // Or a start from Developer options could replace the newer one of another phone.
            let isOffered = WitlyStartFreshTest.isOffered(isOnlyToFinish: isOnlyToFinish, state: startFresh?.state)
            if isOffered {
                Section("1. Ask the server, then sign in again") {
                    ForEach(methods, id: \.self) { method in
                        Button(name(of: method)) { perform { await ask(method) } }
                    }
                }
            }
            if isOffered, let challenge, let method {
                Section("2. Start") {
                    SecureField("Password or code", text: $secret)
                    Picker("Sign out first", selection: $otherDeviceID) {
                        Text("Nobody").tag(String?.none)
                        ForEach(otherDevices) { Text($0.name ?? $0.id).tag(String?.some($0.id)) }
                    }
                    Button("Start fresh", role: .destructive) { perform { await start(method, challenge: challenge) } }
                }
            }
            if startFresh?.state == .accepted {
                Button("Go on without signing in") { perform { status = await text(startFresh?.goOn()) } }
            }
        }
        .disabled(isBusy)
        .interactiveDismissDisabled(isBusy)
        .task { await load() }
    }
    
    private func load() async {
        let session = WitlySession()
        let apiClient = AGChatAPIClient(session: session, matrixDeviceID: clientProxy.deviceID)
        let service = WitlyStartFreshService(session: session) { _ in .failure(.init(message: "Not in this test", status: 0)) }
        self.service = service
        startFresh = WitlyStartFresh(clientProxy: clientProxy, service: service, apiClient: apiClient)
        let reason = await startFresh?.lookAgain()
        do {
            let identity = try await WitlyAccountService(session: session).identity()
            methods = WitlyReauthMethod.methods(for: identity, isAppleEnabled: false, isMicrosoftEnabled: false).filter { !$0.isOAuth }
            otherDevices = try await apiClient.devices().filter { !$0.isThisDevice }
            status = methods.isEmpty ? "Only for accounts with email or a phone number" : reason.map { "Looked again: \($0)" } ?? "Ready"
        } catch {
            status = "Loading failed. Close this page and open it again."
        }
    }
    
    private func ask(_ method: WitlyReauthMethod) async {
        do {
            challenge = try await service?.signIn.requestChallenge()
            try await service?.signIn.startReauthentication(method)
            self.method = method
            status = "Asked. Type the password or the code."
        } catch {
            status = "Asking failed: \(error as? WitlyAccountDeletionError ?? .unavailable)"
        }
    }
    
    private func start(_ method: WitlyReauthMethod, challenge: WitlyDeletionChallenge) async {
        do {
            guard let credential = try await service?.signIn.completeReauthentication(method, secret: secret) else { return }
            secret = ""
            self.challenge = nil
            status = await text(startFresh?.run(credential: credential, challenge: challenge, signingOut: otherDeviceID))
        } catch {
            status = "Signing in failed: \(error as? WitlyAccountDeletionError ?? .unavailable)"
        }
    }
    
    private func perform(_ work: @escaping () async -> Void) {
        isBusy = true
        status = "Working…"
        // Goes on when this page closes: it does as soon as the phone is confirmed.
        Task {
            await work()
            isBusy = false
        }
    }
    
    private func text(_ outcome: WitlyStartFresh.Outcome?) -> String {
        switch outcome {
        case .done: "Done. The new code is in You, Security and recovery."
        case .nothingChanged(let reason): "Nothing changed: \(reason)"
        case .unfinished(let reason): "Not finished: \(reason)"
        case nil: "Not possible here"
        }
    }
    
    private func name(of method: WitlyReauthMethod) -> String {
        switch method {
        case .password: "With the password"
        case .emailCode: "With a code by email"
        case .phoneCode: "With a code by text message"
        case .google, .apple, .microsoft: "Not in this test"
        }
    }
}
#endif
