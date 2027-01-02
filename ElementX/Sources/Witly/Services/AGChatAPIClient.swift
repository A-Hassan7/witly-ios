//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

nonisolated enum ProvisionStatus: String, Sendable, Codable {
    case provisioning = "PROVISIONING"
    case ready = "READY"
    case error = "ERROR"
}

/// Response of the provisioning endpoints. Field names match the backend 1:1.
nonisolated struct ProvisionStatusResponse: Sendable, Codable {
    let homeserverId: String
    let status: ProvisionStatus
    let doublepuppetRegistered: Bool
    let serverName: String?
    let homeserverUrl: String?
    let matrixUserId: String?
    
    enum CodingKeys: String, CodingKey {
        case homeserverId = "homeserver_id"
        case status
        case doublepuppetRegistered = "doublepuppet_registered"
        case serverName = "server_name"
        case homeserverUrl = "homeserver_url"
        case matrixUserId = "matrix_user_id"
    }
}

nonisolated struct AGChatAPIError: Error, Sendable {
    let status: Int
    let detail: String
    /// The bridge's own error code on a failed bridge login call (e.g. a security checkpoint), or the reason
    /// an AI request was turned down (`detail.code`); `nil` otherwise.
    var code: String?
    /// The price to agree to first, with the code `price_first`.
    var price: WitlyCreationPrice?
    /// Today's free questions about Witly are used up (`detail.daily_limit`).
    var helpLimit: WitlyHelpLimit?
    
    /// The server refuses the account because it is being deleted. Older servers send no code for that, only these words.
    var isAccountBeingDeleted: Bool {
        status == 403 && (code == "deletion_pending" || detail == "Account is pending deletion")
    }
}

// MARK: - Installation sessions (P0: per-device Matrix sessions)

/// Response of `POST /provision/installation-sessions`. Field names match the backend 1:1.
/// `matrixRefreshToken` is only ever present if the backend's Matrix session actually carries one —
/// it is decoded here for contract-completeness but is intentionally **not** wired into session
/// restore (`WitlyInstallationSessionProvisioning`/`WitlySessionRestorer`); there is no refresh
/// requirement for this installation-session flow.
///
/// `isFirstInstall` is additive: older backend deployments (or any response that simply omits the
/// field) decode it as `false`, never a decode failure — see the custom `init(from:)` below. `false`
/// is always the conservative default: a response this client can't positively confirm as "the
/// backend's attested first install" must never be treated as one.
nonisolated struct InstallationSessionResponse: Sendable, Codable {
    let homeserverUrl: String
    let matrixUserId: String
    let matrixAccessToken: String
    let matrixDeviceId: String
    let matrixRefreshToken: String?
    let isFirstInstall: Bool
    
    enum CodingKeys: String, CodingKey {
        case homeserverUrl = "homeserver_url"
        case matrixUserId = "matrix_user_id"
        case matrixAccessToken = "matrix_access_token"
        case matrixDeviceId = "matrix_device_id"
        case matrixRefreshToken = "matrix_refresh_token"
        case isFirstInstall = "is_first_install"
    }
    
    init(homeserverUrl: String, matrixUserId: String, matrixAccessToken: String,
         matrixDeviceId: String,
         matrixRefreshToken: String? = nil, isFirstInstall: Bool = false) {
        self.homeserverUrl = homeserverUrl
        self.matrixUserId = matrixUserId
        self.matrixAccessToken = matrixAccessToken
        self.matrixDeviceId = matrixDeviceId
        self.matrixRefreshToken = matrixRefreshToken
        self.isFirstInstall = isFirstInstall
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        homeserverUrl = try container.decode(String.self, forKey: .homeserverUrl)
        matrixUserId = try container.decode(String.self, forKey: .matrixUserId)
        matrixAccessToken = try container.decode(String.self, forKey: .matrixAccessToken)
        matrixDeviceId = try container.decode(String.self, forKey: .matrixDeviceId)
        matrixRefreshToken = try container.decodeIfPresent(String.self, forKey: .matrixRefreshToken)
        // Additive, optional field: absent (older backend/replay without the field) decodes as
        // `false`, never a decode failure.
        isFirstInstall = try container.decodeIfPresent(Bool.self, forKey: .isFirstInstall) ?? false
    }
}

// MARK: - Style controls

/// One selectable level of a `WitlyStyleControl` (e.g. "Low"). The backend's underlying
/// prompt-injection text for this option is never sent to the client — only `id`/`label`
/// (`app.ai.style_controls.sanitize_style_controls_for_client`).
nonisolated struct WitlyStyleControlOption: Sendable, Codable, Identifiable, Equatable {
    let id: String
    let label: String
}

/// A single response-style control (e.g. Boldness) that the active "Me + Wittier" prompt supports.
/// Metadata-only — the roster and copy are entirely backend-owned (`ai_prompts.style_controls_schema`),
/// so the client never hardcodes which controls exist.
nonisolated struct WitlyStyleControl: Sendable, Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let description: String
    let defaultOption: String
    let options: [WitlyStyleControlOption]
    
    enum CodingKeys: String, CodingKey {
        case id, name, description, options
        case defaultOption = "default"
    }
    
    /// Drawn as a switch and not as a choice, such as Flirting.
    var isSwitch: Bool {
        Set(options.map(\.id)) == ["off", "on"]
    }
    
    /// What the server uses for a saved choice, which may be one that this control no longer has.
    func value(saved: String?) -> String {
        saved.flatMap { saved in options.first { $0.id == saved }?.id } ?? defaultOption
    }
}

nonisolated struct WitlyCatalogPrompt: Sendable, Decodable {
    let feature: String
    let isDefault: Bool
    let styleControls: [WitlyStyleControl]?
    /// In the order to show them. Any number, also none, as from an older server.
    let moods: [WitlyMood]
    
    enum CodingKeys: String, CodingKey {
        case feature
        case isDefault = "is_default"
        case styleControls = "style_controls"
        case moods
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        feature = try container.decode(String.self, forKey: .feature)
        isDefault = try container.decode(Bool.self, forKey: .isDefault)
        styleControls = try container.decodeIfPresent([WitlyStyleControl].self, forKey: .styleControls)
        moods = container.readable(WitlyMood.self, forKey: .moods) ?? []
    }
}

nonisolated struct WitlyCreditsResponse: Sendable, Codable, Equatable {
    let tokensRemaining: Int?
    let tokensAllocated: Int?
    /// When the allowance was last refilled, and how often it is: "month" or "day".
    var lastResetAt: Date?
    var resetPeriod: String?
    /// Whether this server answers questions about Witly itself, for free. An older one doesn't say.
    var helpAnswers: Bool?
    /// Today's free ones are used up. Left out while they aren't, and by an older server.
    var helpLimit: WitlyHelpLimit?
    
    enum CodingKeys: String, CodingKey {
        case tokensRemaining = "tokens_remaining"
        case tokensAllocated = "tokens_allocated"
        case lastResetAt = "last_reset_at"
        case resetPeriod = "reset_period"
        case helpAnswers = "help_answers"
        case helpLimit = "daily_limit"
    }
}

nonisolated struct WitlyCatalogResponse: Sendable, Decodable {
    let prompts: [WitlyCatalogPrompt]
    
    /// The prompt that the suggested replies in a chat come from, with their moods and controls.
    var replies: WitlyCatalogPrompt? {
        prompts.first { $0.feature == "suggestions/me_wittier" && $0.isDefault }
    }
}

// MARK: - AI suggestions

/// Body for `POST /suggestions`. `variables` is untyped JSON (feature-specific), so it's carried as
/// `[String: Any]` and encoded manually rather than via `Encodable` (see `request(_:method:body:)`).
nonisolated struct SuggestionsResponse: Sendable, Codable {
    let taskId: String
    let streamKey: String
    let requestId: String
    
    enum CodingKeys: String, CodingKey {
        case taskId = "task_id"
        case streamKey = "stream_key"
        case requestId = "request_id"
    }
}

nonisolated struct IdeasResponse: Sendable, Codable {
    let streamKey: String
    
    enum CodingKeys: String, CodingKey {
        case streamKey = "stream_key"
    }
}

// MARK: - Bridges

nonisolated enum BridgeService: String, Sendable, Codable {
    case whatsapp
    case instagram
    case slack
    case meta
    case telegram
}

/// Live remote-network connectivity, refreshed by the backend's health worker (~60s, or ~5s while
/// a bridge is still provisioning/logging in) from the bridge's own `whoami`. Distinct from
/// `loginStatus` (the control-plane's record of the login *flow*) — `remoteState` is the ongoing
/// health/connectivity signal once a login exists. `NOT_PROVISIONED` is the default for any bridge
/// that isn't deployed/registered yet and is not an error state.
nonisolated enum BridgeRemoteState: String, Sendable, Codable {
    case notProvisioned = "NOT_PROVISIONED"
    case loggedOut = "LOGGED_OUT"
    case connected = "CONNECTED"
    case backfilling = "BACKFILLING"
    case transientDisconnect = "TRANSIENT_DISCONNECT"
    case badCredentials = "BAD_CREDENTIALS"
}

nonisolated struct BridgeStatusResponse: Sendable, Codable {
    let bridgeId: String
    let service: BridgeService
    let deployStatus: String
    let registrationStatus: String
    let loginStatus: String
    let remoteState: BridgeRemoteState
    /// The last time `remoteState` was *successfully* refreshed — if the bridge becomes
    /// unreachable, `remoteState` is left at its last-known value rather than reset, so check this
    /// for staleness before trusting it after a long gap. `nil` if it's never been checked.
    let remoteStateCheckedAt: Date?
    /// Set by the backend when `remoteState` could not be refreshed recently. Absent on older backends.
    let statusStale: Bool?
    
    enum CodingKeys: String, CodingKey {
        case bridgeId = "bridge_id"
        case service
        case deployStatus = "deploy_status"
        case registrationStatus = "registration_status"
        case loginStatus = "login_status"
        case remoteState = "remote_state"
        case remoteStateCheckedAt = "remote_state_checked_at"
        case statusStale = "status_stale"
    }
    
    var isReadyForLogin: Bool {
        deployStatus == "READY" && registrationStatus == "REGISTERED"
    }
}

nonisolated enum BridgeRemovalOutcome: Sendable, Equatable {
    case completed
    case queued
}

nonisolated struct BridgeLoginFlow: Sendable, Codable {
    let id: String
    let name: String?
    let description: String?
}

nonisolated struct BridgeLoginFlowsResponse: Sendable, Codable {
    let flows: [BridgeLoginFlow]
}

nonisolated struct LoginStepField: Sendable, Codable {
    let type: String
    let id: String
    let name: String
    let description: String?
    /// The choices of a `select` field, exactly as the bridge sent them (opaque: never parsed or reordered).
    var options: [String]?
}

nonisolated struct LoginStepUserInput: Sendable, Codable {
    let fields: [LoginStepField]
}

nonisolated struct LoginStepDisplayAndWait: Sendable, Codable {
    let type: String
    /// The raw pairing code (or QR string) to show the user.
    let data: String?
    let imageUrl: String?
    
    enum CodingKeys: String, CodingKey {
        case type
        case data
        case imageUrl = "image_url"
    }
}

/// A `cookies` step (bridgev2 `LoginCookiesParams`): the bridge hands the login to a browser. The client
/// loads `url`, collects each field from its sources (cookies, or the result of `extractJS`) and submits
/// them; `waitForURLPattern`, when set, is the URL the page must reach before the browser closes itself.
nonisolated struct LoginStepCookieSource: Sendable, Codable {
    let type: String
    let name: String?
    let cookieDomain: String?
    
    enum CodingKeys: String, CodingKey {
        case type
        case name
        case cookieDomain = "cookie_domain"
    }
}

nonisolated struct LoginStepCookieField: Sendable, Codable {
    let id: String
    let required: Bool?
    let sources: [LoginStepCookieSource]?
}

nonisolated struct LoginStepInitialCookie: Sendable, Codable {
    let name: String
    let value: String
    let domain: String
    let path: String?
    let secure: Bool?
    let httpOnly: Bool?
    
    enum CodingKeys: String, CodingKey {
        case name, value, domain, path, secure
        case httpOnly = "http_only"
    }
}

nonisolated struct LoginStepCookies: Sendable, Codable {
    let url: String?
    let userAgent: String?
    let userAgentHints: [String]?
    let initialCookies: [LoginStepInitialCookie]?
    let fields: [LoginStepCookieField]?
    let extractJS: String?
    let initJS: String?
    let waitForURLPattern: String?
    let hidden: Bool?
    
    enum CodingKeys: String, CodingKey {
        case url
        case userAgent = "user_agent"
        case userAgentHints = "user_agent_hints"
        case initialCookies = "initial_cookies"
        case fields
        case extractJS = "extract_js"
        case initJS = "init_js"
        case waitForURLPattern = "wait_for_url_pattern"
        case hidden
    }
}

/// Matches the mautrix bridgev2 provisioning API's `LoginStep` shape.
nonisolated struct LoginStep: Sendable, Codable {
    let loginId: String?
    let stepId: String
    /// The bridge's own mark of this one step. Sent along with a repeated request it tells which step that is about.
    var txnId: String?
    let type: String // "user_input" | "display_and_wait" | "cookies" | "complete"
    let instructions: String?
    let displayAndWait: LoginStepDisplayAndWait?
    let userInput: LoginStepUserInput?
    let cookies: LoginStepCookies?
    
    enum CodingKeys: String, CodingKey {
        case loginId = "login_id"
        case stepId = "step_id"
        case txnId = "txn_id"
        case type
        case instructions
        case displayAndWait = "display_and_wait"
        case userInput = "user_input"
        case cookies
    }
}

/// Typed client for the AGChat control-plane API, ported from the web fork's `agchatApi.ts`.
///
/// Auth: bearer Supabase token from `WitlySession`; on a 401 it forces a token refresh and retries
/// once (server-side invalidation / clock skew). The endpoint surface is unchanged from web —
/// provisioning, bridges, and the `POST /suggestions` AI entry point are exposed here; the SSE
/// stream itself is read separately via `WitlyAIStreamClient` (`GET /ai/stream/{stream_key}` is
/// unauthenticated — a capability token in the URL — so it doesn't go through `request(_:)`).
nonisolated struct AGChatAPIClient: Sendable {
    private let session: WitlySession
    private let urlSession: URLSession
    /// This installation's Matrix device: the backend only starts a bridge login once it has keys.
    private let matrixDeviceID: String?
    private var baseURL: String {
        WitlyConfig.apiBase
    }
    
    init(session: WitlySession, urlSession: URLSession = .witly, matrixDeviceID: String? = nil) {
        self.session = session
        self.urlSession = urlSession
        self.matrixDeviceID = matrixDeviceID
    }
    
    // MARK: - Provision
    
    func startProvision() async throws -> ProvisionStatusResponse {
        try await request("/provision", method: "POST")
    }
    
    func provisionStatus() async throws -> ProvisionStatusResponse {
        try await request("/provision/status", method: "GET")
    }
    
    func deleteProvision() async throws {
        let _: EmptyResponse = try await request("/provision", method: "DELETE")
    }
    
    /// Issues this installation's own per-device Matrix session, proven by `installationSecret`
    /// (never logged — `request(_:method:body:)` only ever logs method + path, never the body).
    func createInstallationSession(installationSecret: WitlyInstallationSecret) async throws
        -> InstallationSessionResponse {
        try await request("/provision/installation-sessions", method: "POST",
                          body: Self.installationSessionBody(installationSecret: installationSecret,
                                                             deviceName: WitlyDeviceName.current))
    }
    
    static func installationSessionBody(installationSecret: WitlyInstallationSecret, deviceName: String) -> [String: Any] {
        ["installation_secret": installationSecret.base64URLEncoded, "device_name": deviceName]
    }
    
    // MARK: - Your devices
    
    func devices() async throws -> [WitlyDevice] {
        let list: WitlyDeviceList = try await request("/devices", method: "GET", headers: deviceHeaders)
        return list.devices
    }
    
    /// Signs out another install. The backend answers only once it has confirmed it.
    func signOut(deviceID: String) async throws {
        let _: EmptyResponse = try await request("/devices/\(Self.pathComponent(deviceID))", method: "DELETE",
                                                 headers: deviceHeaders, timeout: 60)
    }
    
    func signOutOtherDevices() async throws {
        let _: EmptyResponse = try await request("/devices/sign-out-others", method: "POST", headers: deviceHeaders, timeout: 60)
    }
    
    /// The fresh starts of other devices that this one hasn't answered for, the newest first.
    func identityResets() async throws -> [WitlyIdentityResetEntry] {
        let list: WitlyIdentityResetList = try await request("/account/identity-resets", method: "GET", headers: deviceHeaders, timeout: 15)
        return list.resets
    }
    
    /// This device needn't ask about it again. Repeating it is safe.
    func answerIdentityReset(id: String, installationSecret: WitlyInstallationSecret) async throws {
        let _: EmptyResponse = try await request("/account/identity-resets/\(Self.pathComponent(id))/answer", method: "POST",
                                                 body: ["installation_secret": installationSecret.base64URLEncoded], headers: deviceHeaders)
    }
    
    /// The device that Witly reads the user's chats with, or nil when there is none (yet).
    func witlyAIDevice() async throws -> WitlyAIDevice? {
        let response: WitlyAIDevice.Response = try await request("/devices/witly-ai", method: "GET", timeout: 10)
        return response.device
    }
    
    /// Says which install is asking.
    private var deviceHeaders: [String: String] {
        matrixDeviceID.map { ["X-Matrix-Device-Id": $0] } ?? [:]
    }
    
    // MARK: - AI
    
    /// Kick off an AI generation request. `variables` is feature-specific untyped JSON (e.g.
    /// `["messages": [["sender_id": ..., "is_own": ..., "body": ...], ...]]` for `suggestions/mix`).
    /// The response's `streamKey` is then read via `WitlyAIStreamClient` — this call only enqueues
    /// the generation, it does not itself return suggestions.
    ///
    /// `styleControls` is `{control_id: option_id}` (e.g. `["boldness": "high"]`) — stable
    /// identifiers only, never prompt text. The backend resolves these against the active prompt's
    /// own `style_controls_schema` and ignores anything it doesn't recognise.
    func postSuggestions(feature: String, variables: [String: Any], version: String? = nil,
                         roomId: String? = nil, styleControls: [String: String]? = nil,
                         oneMore: WitlySuggestionsService.OneMore? = nil) async throws -> SuggestionsResponse {
        var body: [String: Any] = ["feature": feature, "variables": variables]
        if let oneMore {
            body["mood"] = oneMore.mood
            body["shown"] = oneMore.shown
        }
        if let version {
            body["version"] = version
        }
        if let roomId {
            body["room_id"] = roomId
        }
        if let styleControls, !styleControls.isEmpty {
            body["style_controls"] = styleControls
        }
        return try await request("/suggestions", method: "POST", body: body)
    }
    
    /// Asks for ideas beside the suggested replies with the request ID `repliesID`. Returns the key of their stream, or nil
    /// when Witly doesn't look now, which is normal.
    func postIdeas(repliesID: String, isRefresh: Bool) async throws -> String? {
        let (data, statusCode) = try await send("/ideas", method: "POST", body: ["request_id": repliesID, "refresh": isRefresh])
        return statusCode == 204 ? nil : try Self.jsonDecoder.decode(IdeasResponse.self, from: data).streamKey
    }
    
    /// Asks for an idea because the user opened the Make sheet for this kind and Witly had none ready. It uses none of their credits. Asked
    /// again, the server gives the same look until there is a newer message. The answer is that of `postIdeas(repliesID:isRefresh:)`.
    func postIdeas(roomID: String, kind: WitlyCreationKind) async throws -> String? {
        do {
            let (data, statusCode) = try await send("/ideas", method: "POST", body: ["room_id": roomID, "kind": kind.rawValue, "asked": true])
            return statusCode == 204 ? nil : try Self.jsonDecoder.decode(IdeasResponse.self, from: data).streamKey
        } catch let error as AGChatAPIError where error.status == 422 {
            // A server that only looks beside replies.
            return nil
        }
    }
    
    /// The set of active prompts (+ the features/style-controls they expose). Used to render the
    /// Witly Settings tab's style controls from backend-owned metadata rather than a hardcoded roster.
    func getCatalog() async throws -> WitlyCatalogResponse {
        try await request("/ai/catalog", method: "GET")
    }
    
    /// The caller's AI token balance. Fields are optional so a partial payload reads as unavailable.
    func getCredits() async throws -> WitlyCreditsResponse {
        try await request("/ai/credits", method: "GET")
    }
    
    // MARK: - Bridges
    
    /// Says that the user is choosing an app to connect, so that the server starts the apps that wait switched off. Nothing depends on
    /// it: whoever calls it ignores the error, also the `422` of a server without this route.
    func prepareBridges() async throws {
        // `retried`: a 401 is left to the requests that matter.
        _ = try await send("/bridges/prepare", method: "POST", retried: true)
    }
    
    /// Deploy (idempotent) the bridge for `service`. Returns 200 if already active, 202 if newly created.
    func postBridge(service: BridgeService) async throws -> BridgeStatusResponse {
        try await request("/bridges/\(service.rawValue)", method: "POST")
    }
    
    func bridgeStatus(service: BridgeService) async throws -> BridgeStatusResponse {
        try await bridgeStatus(service: service, timeout: 30)
    }
    
    func bridgeStatus(service: BridgeService, timeout: TimeInterval) async throws -> BridgeStatusResponse {
        try await request("/bridges/\(service.rawValue)/status", method: "GET", timeout: timeout)
    }
    
    /// Soft-delete the bridge row and its K8s resources so a fresh `postBridge` can redeploy it.
    /// Runs several sequential remote calls server-side (unregister, k8s delete), so allow longer than the default.
    func deleteBridge(service: BridgeService) async throws {
        let _: EmptyResponse = try await request("/bridges/\(service.rawValue)", method: "DELETE", timeout: 60)
    }
    
    /// Every bridge the account has, from `GET /bridges`, decoded row by row (see `WitlyBridgeList`).
    func bridgeList() async throws -> WitlyBridgeList {
        try await bridgeList(timeout: 30)
    }
    
    func bridgeList(timeout: TimeInterval) async throws -> WitlyBridgeList {
        try await request("/bridges", method: "GET", timeout: timeout)
    }
    
    /// Who is logged in, from the bridge's live `whoami`.
    func bridgeLogins(service: BridgeService) async throws -> WitlyBridgeLogins {
        try await request("/bridges/\(service.rawValue)/login", method: "GET")
    }
    
    /// Permanently removes the bridge. Only an explicit `204` means it is gone; any other success is only queued.
    func removeBridge(service: BridgeService) async throws -> BridgeRemovalOutcome {
        let (_, statusCode) = try await send("/bridges/\(service.rawValue)", method: "DELETE", timeout: 60)
        return statusCode == 204 ? .completed : .queued
    }
    
    /// The login flows the bridge advertises (flow ids are internal — never show them to the user).
    func bridgeLoginFlows(service: BridgeService) async throws -> [BridgeLoginFlow] {
        let response: BridgeLoginFlowsResponse = try await request("/bridges/\(service.rawValue)/login/flows", method: "GET")
        return response.flows
    }
    
    /// Start a login flow (e.g. `flowId: "phone"` for WhatsApp) and return the first step.
    func startBridgeLogin(service: BridgeService, flowId: String) async throws -> LoginStep {
        // Slack never starts without this installation's own Matrix device: no any-device fallback.
        if service == .slack, matrixDeviceID?.isEmpty != false {
            throw AGChatAPIError(status: -1, detail: "This device isn't ready yet")
        }
        let headers = matrixDeviceID.map { ["X-Matrix-Device-Id": $0] } ?? [:]
        return try await WitlyEncryptionGateRetry.run {
            try await request("/bridges/\(service.rawValue)/login/start", method: "POST",
                              body: ["flow_id": flowId], headers: headers)
        }
    }
    
    /// Submit data for the current step and advance the flow. `data: [:]` for `display_and_wait`, which
    /// long-polls server-side for up to 230s until the user completes the action on their device. With the
    /// step's `txnId`, a bridge that has moved on by one step meanwhile answers with the step it is at now.
    func submitBridgeLoginStep(service: BridgeService, loginId: String, stepId: String, stepType: String,
                               txnId: String?, data: [String: String]) async throws -> LoginStep {
        let timeout: TimeInterval = stepType == "display_and_wait" ? 235 : 30
        return try await request("/bridges/\(service.rawValue)/login/\(Self.pathComponent(loginId))/step", method: "POST",
                                 body: Self.loginStepBody(stepId: stepId, stepType: stepType, txnId: txnId, data: data),
                                 timeout: timeout)
    }
    
    /// Ends a login that the user left, and answers how the bridge is now: `CONNECTED` if the login finished just
    /// before. Harmless for one that is over. A server from before this route answers `404`.
    func cancelBridgeLogin(service: BridgeService, loginId: String) async throws -> BridgeStatusResponse {
        try await request("/bridges/\(service.rawValue)/login/\(Self.pathComponent(loginId))/cancel", method: "POST", timeout: 15)
    }
    
    static func loginStepBody(stepId: String, stepType: String, txnId: String?, data: [String: String]) -> [String: Any] {
        var body: [String: Any] = ["step_id": stepId, "step_type": stepType, "data": data]
        if let txnId, !txnId.isEmpty {
            body["txn_id"] = txnId
        }
        return body
    }
    
    /// A server-provided ID as one path segment: it can never add segments or break the URL.
    static func pathComponent(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? ""
    }
    
    /// The path as it may be logged: the login attempt ID in `/login/{id}/step` and `/cancel` is never written out.
    static func redactedLogPath(_ path: String) -> String {
        var components = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        if let index = components.firstIndex(of: "login"), index + 2 < components.count {
            components[index + 1] = "{id}"
        }
        return components.joined(separator: "/")
    }
    
    // MARK: - Request helper
    
    func request<T: Decodable>(_ path: String, method: String, body: [String: Any]? = nil,
                               headers: [String: String] = [:],
                               timeout: TimeInterval = 30) async throws -> T {
        let (data, statusCode) = try await send(path, method: method, body: body, headers: headers, timeout: timeout)
        if statusCode == 204 || data.isEmpty {
            return try Self.jsonDecoder.decode(T.self, from: Data("{}".utf8))
        }
        return try Self.jsonDecoder.decode(T.self, from: data)
    }
    
    /// Performs an authenticated request and returns the raw body with its (2xx) status code.
    /// `rawBody` is sent as it is, with the `Content-Type` from `headers`.
    func send(_ path: String, method: String, body: [String: Any]? = nil, rawBody: Data? = nil,
              headers: [String: String] = [:],
              timeout: TimeInterval = 30, retried: Bool = false) async throws -> (Data, Int) {
        let token = try await session.validToken()
        
        var request = URLRequest(url: URL(string: baseURL + path)!)
        request.httpMethod = method
        request.timeoutInterval = timeout
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        } else if let rawBody {
            request.httpBody = rawBody
        }
        
        // Never logs the token/body — only method + path, so this is safe at .info (visible by default).
        let loggedPath = Self.redactedLogPath(path)
        WitlyLog.info("→ \(method) \(loggedPath)")
        
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch let error as URLError where error.code == .timedOut {
            WitlyLog.warning("← timeout \(method) \(loggedPath)")
            throw AGChatAPIError(status: -1, detail: "The server took too long to respond. Please try again.")
        }
        guard let http = response as? HTTPURLResponse else {
            WitlyLog.warning("← no HTTP response \(method) \(loggedPath)")
            throw AGChatAPIError(status: -1, detail: "No HTTP response")
        }
        WitlyLog.info("← \(http.statusCode) \(method) \(loggedPath)")
        
        // On 401: force a refresh and retry once (server-side invalidation / skew).
        if http.statusCode == 401, !retried {
            WitlyLog.warning("401 on \(loggedPath) — refreshing token and retrying")
            _ = try await session.forceRefresh()
            return try await send(path, method: method, body: body, rawBody: rawBody, headers: headers, timeout: timeout, retried: true)
        }
        
        guard (200..<300).contains(http.statusCode) else {
            if path == "/provision/installation-sessions" {
                throw AGChatAPIError(status: http.statusCode, detail: "Installation session request failed", code: extractCode(data))
            }
            let detail = extractDetail(data, fallback: "\(http.statusCode)")
            // Bridge login errors concern a user's credentials, so only the status is logged for them.
            WitlyLog.warning(path.contains("/login")
                ? "← \(http.statusCode) \(method) \(loggedPath)"
                : "← \(http.statusCode) \(method) \(loggedPath): \(detail)")
            throw AGChatAPIError(status: http.statusCode, detail: detail, code: extractCode(data), price: extractPrice(data),
                                 helpLimit: extractHelpLimit(data))
        }
        
        return (data, http.statusCode)
    }
    
    /// The backend emits naive (no timezone suffix) UTC timestamps, e.g. `remote_state_checked_at`
    /// (Python's `datetime.isoformat()`), which Foundation's default/`.iso8601` strategies can't
    /// parse (they require a timezone). Try with-fractional-seconds first, then without. Others do have
    /// one, e.g. `last_reset_at`, so those are tried after that.
    static let jsonDecoder: JSONDecoder = {
        let decoder = JSONDecoder()
        let withFractional = DateFormatter()
        withFractional.locale = Locale(identifier: "en_US_POSIX")
        withFractional.timeZone = TimeZone(identifier: "UTC")
        withFractional.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSSSS"
        
        let withoutFractional = DateFormatter()
        withoutFractional.locale = Locale(identifier: "en_US_POSIX")
        withoutFractional.timeZone = TimeZone(identifier: "UTC")
        withoutFractional.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            if let date = withFractional.date(from: string) ?? withoutFractional.date(from: string)
                ?? (try? Date(string, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
                ?? (try? Date(string, strategy: .iso8601)) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unrecognised date format: \(string)")
        }
        return decoder
    }()
    
    private func extractCode(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return object["code"] as? String ?? (object["detail"] as? [String: Any])?["code"] as? String
    }
    
    private func extractPrice(_ data: Data) -> WitlyCreationPrice? {
        struct Refusal: Decodable {
            let detail: WitlyCreationPrice
        }
        return try? JSONDecoder().decode(Refusal.self, from: data).detail
    }
    
    private func extractHelpLimit(_ data: Data) -> WitlyHelpLimit? {
        struct Refusal: Decodable {
            struct Detail: Decodable {
                let daily_limit: WitlyHelpLimit
            }
            
            let detail: Detail
        }
        return try? Self.jsonDecoder.decode(Refusal.self, from: data).detail.daily_limit
    }
    
    private func extractDetail(_ data: Data, fallback: String) -> String {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return fallback }
        return object["detail"] as? String ?? (object["detail"] as? [String: Any])?["message"] as? String ?? fallback
    }
}

/// Decodes an empty/`204` body for endpoints that return no content.
private nonisolated struct EmptyResponse: Decodable { }
