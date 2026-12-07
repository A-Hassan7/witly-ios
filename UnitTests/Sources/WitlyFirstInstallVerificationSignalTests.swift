//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing

struct WitlyFirstInstallVerificationSignalTests {
    private final class Session { }
    
    @Test
    func onlyExactSessionCanConsumeSignalOnce() {
        let signal = WitlyFirstInstallVerificationSignal()
        let first = Session()
        let other = Session()
        
        signal.markVerified(session: first)
        
        #expect(!signal.take(session: other))
        #expect(signal.take(session: first))
        #expect(!signal.take(session: first))
    }
    
    @Test
    func signalDoesNotRetainDiscardedSession() {
        let signal = WitlyFirstInstallVerificationSignal()
        weak var discarded: Session?
        do {
            let session = Session()
            discarded = session
            signal.markVerified(session: session)
            #expect(discarded != nil)
        }
        
        #expect(discarded == nil)
        #expect(!signal.take(session: Session()))
    }
}
