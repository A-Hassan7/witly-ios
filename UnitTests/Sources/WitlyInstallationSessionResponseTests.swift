//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

/// `is_first_install` is an additive field on `POST /provision/installation-sessions`'s response —
/// these tests pin the decode contract so the P0 fields (and any response that simply omits the
/// new field, e.g. an older/mocked backend) never fail to decode, and so the new field defaults to
/// the conservative `false` rather than ever being silently treated as `true`.
struct WitlyInstallationSessionResponseTests {
    private func decode(_ json: String) throws -> InstallationSessionResponse {
        try JSONDecoder().decode(InstallationSessionResponse.self, from: Data(json.utf8))
    }
    
    @Test
    func missingIsFirstInstallDecodesAsFalse() throws {
        let response = try decode("""
        {
            "homeserver_url": "https://example.com",
            "matrix_user_id": "@user:example.com",
            "matrix_access_token": "token",
            "matrix_device_id": "device"
        }
        """)
        
        #expect(response.isFirstInstall == false)
    }
    
    @Test
    func explicitFalseIsFirstInstallDecodesAsFalse() throws {
        let response = try decode("""
        {
            "homeserver_url": "https://example.com",
            "matrix_user_id": "@user:example.com",
            "matrix_access_token": "token",
            "matrix_device_id": "device",
            "is_first_install": false
        }
        """)
        
        #expect(response.isFirstInstall == false)
    }
    
    @Test
    func explicitTrueIsFirstInstallDecodesAsTrue() throws {
        let response = try decode("""
        {
            "homeserver_url": "https://example.com",
            "matrix_user_id": "@user:example.com",
            "matrix_access_token": "token",
            "matrix_device_id": "device",
            "is_first_install": true
        }
        """)
        
        #expect(response.isFirstInstall == true)
    }
}
