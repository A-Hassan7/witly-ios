//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// The invented account that the made-up app is signed in with.
nonisolated extension WitlyMadeUp {
    /// The app was started to show made-up data.
    static let isShown = ProcessInfo.testScreenID == .witlyMadeUp
    
    static let account = WitlySessionData(supabaseToken: "made-up", supabaseRefreshToken: "made-up",
                                          supabaseTokenExpiresAt: Date.distantFuture.timeIntervalSince1970,
                                          userId: "made-up", email: "sam@example.com")
    
    /// What `WitlyMadeUpServer` answers unless the screen has others.
    static let answers: [String: WitlyMadeUpAnswer] = [
        "GET /auth/v1/user": .init(userAnswer()),
        "GET /ai/credits": #"{"tokens_allocated": 2000000, "tokens_used": 18184, "tokens_remaining": 1981816, "reset_period": "month", "last_reset_at": "2026-12-01T00:00:00Z"}"#,
        "GET /ai/catalog": .init(catalogAnswer),
        "GET /create": .init(createAnswer),
        "GET /bridges": .init(bridgesAnswer),
        "GET /devices": .init(devicesAnswer)
    ]
    
    static func userAnswer(email: String = "sam@example.com") -> String {
        """
        {"id": "made-up", "email": "\(email)", "phone": "", "email_confirmed_at": "2026-12-01T09:00:00Z",
         "app_metadata": {"provider": "email", "providers": ["email"]}}
        """
    }
    
    /// Everything is connected.
    private static let bridgesAnswer = "[" + ["whatsapp", "instagram", "slack"].map {
        #"{"service": "\#($0)", "deploy_status": "READY", "registration_status": "REGISTERED", "login_status": "CONNECTED", "remote_state": "CONNECTED", "status_stale": false}"#
    }.joined(separator: ", ") + "]"
    
    private static let devicesAnswer = """
    {"devices": [{"device_id": "MADEUP", "name": "iPhone 17", "last_active_at": null, "this_device": true},
                 {"device_id": "MADEUPTOO", "name": "iPad Air", "last_active_at": "2026-12-29T18:42:00Z", "this_device": false}]}
    """
}
#endif
