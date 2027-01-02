//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

/// The pages of "Start fresh": which one comes when, and that nothing begins before the last tap. What a start does is in `WitlyStartFreshTests`.
final class WitlyStartFreshPagesTests {
    private let start = WitlyStartFreshStandIn()
    private let signIn = WitlyFreshSignInStandIn()
    private var account = WitlyFreshAccountStandIn()
    private var time = Date(timeIntervalSince1970: 1_800_000_000)
    private var ends = [WitlyStartFreshModel.End]()
    private var isOwner = true
    private var isReachable = true
    private var copied = [WitlyRecoveryCode]()
    /// How often the pages waited before they asked again.
    private var waits = 0
    
    init() {
        signIn.now = { [unowned self] in time }
    }
    
    // MARK: The way there
    
    @Test("Nothing is asked and nothing begins before the red button, and then it goes to the new code")
    func wholeWay() async {
        let model = makeModel()
        #expect(model.page == .whatChanges)
        model.goOn()
        #expect(model.page == .check)
        #expect(signIn.calls.isEmpty, "Continue only shows the next page")
        
        await goThroughSignIn(on: model)
        #expect(model.page == .confirm)
        #expect(signIn.calls == ["challenge", "sign in"])
        #expect(start.runs == 0)
        #expect(!start.hasLookedAgain)
        
        start.whileItRuns = {
            #expect(model.page == .running)
            #expect(!model.canClose && !model.canGoBack)
            model.close()
            model.goBack()
            #expect(model.page == .running)
        }
        await confirm(model)
        #expect(model.page == .done)
        #expect(model.code == WitlyStartFreshStandIn.code)
        #expect(start.runs == 1)
        #expect(start.credential?.accessToken == "invented-fresh-token")
        #expect(ends.isEmpty)
    }
    
    @Test("While Face ID asks, the page stays and nothing leads away")
    func whileFaceIDAsks() async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.beforeFaceID = {
            #expect(model.page == .confirm)
            #expect(model.isStarting)
            #expect(!model.canClose && !model.canGoBack)
            model.close()
            model.goBack()
            model.confirm()
        }
        await confirm(model)
        #expect(start.runs == 1, "A second tap starts nothing")
        #expect(ends.isEmpty)
    }
    
    @Test("Both buttons of the last page lead out, and the code is gone from it", arguments: [true, false])
    func endOfTheWay(isCodeKept: Bool) async {
        let model = makeModel()
        await goToTheLastStep(model)
        await confirm(model)
        model.finish(isCodeKept: isCodeKept)
        #expect(ends == [.done(isCodeKept: isCodeKept)])
        #expect(model.code == nil)
    }
    
    @Test("Cancel closes each page before the start, and sends nothing")
    func cancel() async {
        for page in [WitlyStartFreshModel.Page.whatChanges, .passcode, .check, .confirm] {
            ends = []
            start.hasPasscode = page != .passcode
            let model = makeModel()
            if page == .confirm {
                await goToTheLastStep(model)
            } else if page != .whatChanges {
                model.goOn()
            }
            #expect(model.page == page)
            model.close()
            #expect(ends == [.closed])
            #expect(start.runs == 0)
        }
    }
    
    @Test("Back leads one page back each time, and then it takes a new sign-in")
    func back() async {
        let model = makeModel()
        #expect(!model.canGoBack)
        await goToTheLastStep(model)
        
        model.goBack()
        #expect(model.page == .check)
        #expect(model.direction.isBack)
        #expect(!model.isSignedIn)
        #expect(model.signIn.methods.isEmpty)
        model.goBack()
        #expect(model.page == .whatChanges)
        #expect(ends.isEmpty)
        
        await goToTheLastStep(model)
        #expect(!model.direction.isBack)
        #expect(signIn.calls == ["challenge", "sign in", "challenge", "sign in"])
        #expect(start.runs == 0)
    }
    
    @Test("An answer that comes after Back changes nothing")
    func answerAfterBack() async {
        let model = makeModel()
        model.goOn()
        signIn.whileItAsks = { model.goBack() }
        model.begin()
        let task = model.task
        await task?.value
        #expect(model.page == .whatChanges)
        #expect(model.signIn == .init())
        #expect(model.problem == nil)
    }
    
    // MARK: A way back turns up
    
    @Test("If the phone is confirmed on any page before the start, the pages close at once",
          arguments: [WitlyStartFreshModel.Page.whatChanges, .passcode, .check, .confirm])
    func phoneConfirmed(page: WitlyStartFreshModel.Page) async {
        start.hasPasscode = page != .passcode
        let model = makeModel()
        if page == .confirm {
            await goToTheLastStep(model)
        } else if page != .whatChanges {
            model.goOn()
        }
        #expect(model.page == page)
        model.phoneWasConfirmed()
        model.phoneWasConfirmed()
        #expect(ends == [.wayBack])
        #expect(start.stops == 1)
        #expect(start.runs == 0)
        #expect(!model.isSignedIn)
    }
    
    @Test("Also while Face ID is asked, and what comes of it changes nothing more")
    func phoneConfirmedDuringFaceID() async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.beforeFaceID = { model.phoneWasConfirmed() }
        await confirm(model)
        #expect(start.stops == 1, "So the start knows, whatever Face ID says")
        #expect(ends == [.wayBack])
        #expect(model.page == .confirm)
        #expect(model.code == nil)
    }
    
    @Test("A start confirms the phone itself, and the pages stay until the new code was shown")
    func phoneConfirmedByTheStart() async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.whileItRuns = { [unowned self] in
            model.phoneWasConfirmed()
            #expect(model.page == .running)
        }
        await confirm(model)
        model.phoneWasConfirmed()
        #expect(model.page == .done)
        #expect(ends.isEmpty)
    }
    
    @Test("An interrupted one stays when the phone is confirmed")
    func phoneConfirmedWhileUnfinished() {
        start.state = .begun
        let model = makeModel()
        model.phoneWasConfirmed()
        #expect(model.page == .unfinished)
        #expect(ends.isEmpty)
    }
    
    @Test("A way back that only the start finds closes the pages too")
    func startFindsWayBack() async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.outcomes = [.nothingChanged(.wayBack)]
        await confirm(model)
        #expect(ends == [.wayBack])
    }
    
    @Test("If another device started fresh, the page says so, and only leads on")
    func startedElsewhere() async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.outcomes = [.nothingChanged(.startedElsewhere)]
        await confirm(model)
        #expect(model.page == .startedElsewhere)
        #expect(!model.canClose && !model.canGoBack)
        #expect(!model.isSignedIn)
        #expect(ends.isEmpty)
        model.goOn()
        #expect(ends == [.startedElsewhere])
        #expect(start.runs == 1)
    }
    
    @Test("If another device changed the account, \"Try again\" and Cancel lead back to the page with the ways to confirm this phone, and nothing starts",
          arguments: [true, false])
    func changed(triesAgain: Bool) async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.outcomes = [.nothingChanged(.changed)]
        await confirm(model)
        #expect(model.page == .failed)
        #expect(!model.isSignedIn)
        #expect(ends.isEmpty)
        
        if triesAgain {
            model.tryAgain()
        } else {
            model.close()
        }
        #expect(ends == [.changed])
        #expect(model.page == .failed, "Not the first page either")
        #expect(start.runs == 1)
    }
    
    @Test("If nobody can say whether there is a way back, the last step stays and can be tried again", arguments: [true, false])
    func unclear(hasConnection: Bool) async {
        let model = makeModel()
        await goToTheLastStep(model)
        isReachable = hasConnection
        start.outcomes = [.nothingChanged(.unclear)]
        await confirm(model)
        #expect(model.page == .confirm)
        #expect(model.problem == (hasConnection ? .notConfirmed : .noConnection))
        #expect(!model.isFinishing)
        #expect(model.canClose)
        
        isReachable = true
        await confirm(model)
        #expect(model.page == .done)
        #expect(signIn.calls == ["challenge", "sign in"])
    }
    
    @Test("The account is looked at as the pages open, and without an answer nobody signs in for nothing")
    func accountNotRemembered() async {
        start.canRemember = false
        let model = makeModel()
        #expect(start.opens == 1)
        model.goOn()
        model.begin()
        await model.task?.value
        #expect(model.page == .check)
        #expect(model.problem == .noConnection)
        #expect(signIn.calls.isEmpty)
        
        start.canRemember = true
        await goThroughSignIn(on: model)
        #expect(model.page == .confirm)
    }
    
    // MARK: The sign-in
    
    @Test("Apple and Google sign in like the others", arguments: [("google", WitlyReauthMethod.google), ("apple", .apple), ("azure", .microsoft)])
    func otherAccounts(provider: String, method: WitlyReauthMethod) async {
        account = WitlyFreshAccountStandIn(provider: provider)
        let model = makeModel()
        model.goOn()
        model.begin()
        await model.task?.value
        #expect(model.signIn.methods == [method])
        #expect(model.signIn.selectedMethod == method)
        model.submitSignIn()
        await model.task?.value
        #expect(model.page == .confirm)
        #expect(signIn.method == method)
    }
    
    @Test("With an email address it is the password or a code, and the field is emptied")
    func email() async {
        account = WitlyFreshAccountStandIn(provider: "email")
        let model = makeModel()
        model.goOn()
        model.begin()
        await model.task?.value
        #expect(model.signIn.methods.count == 2)
        #expect(model.signIn.selectedMethod == nil)
        
        model.select(.emailCode(email: "sam@example.com"))
        model.submitSignIn()
        #expect(signIn.calls == ["challenge"], "Nothing is typed yet")
        model.sendCode()
        await model.task?.value
        #expect(model.signIn.isCodeSent)
        model.secret = "123456"
        model.submitSignIn()
        await model.task?.value
        #expect(signIn.calls == ["challenge", "code", "sign in"])
        #expect(model.secret.isEmpty)
        #expect(model.page == .confirm)
    }
    
    nonisolated static let failures: [(WitlyAccountDeletionError, WitlyStartFreshModel.Problem?)] = [
        (.networkUnavailable, .noConnection), (.challengeUnavailable, .noConnection), (.reauthFailed, .notSignedIn), (.differentAccount, .notSignedIn),
        (.unavailable, .notSignedIn), (.reauthCancelled, nil)
    ]
    
    @Test("What went wrong shows on the page, and the sign-in can be tried again", arguments: failures)
    func signInFails(error: WitlyAccountDeletionError, problem: WitlyStartFreshModel.Problem?) async {
        let model = makeModel()
        model.goOn()
        signIn.challengeError = error
        model.begin()
        await model.task?.value
        #expect(model.problem == problem)
        #expect(model.page == .check)
        #expect(!model.signIn.isWorking)
        
        signIn.challengeError = nil
        signIn.signInError = error
        await goThroughSignIn(on: model)
        #expect(model.problem == problem)
        #expect(model.page == .check)
        
        signIn.signInError = nil
        model.submitSignIn()
        await model.task?.value
        #expect(model.page == .confirm)
        #expect(model.problem == nil)
    }
    
    @Test("If the server can't do it for this account yet, it says that nothing has changed. That isn't said once something has")
    func notYet() async {
        let model = makeModel()
        model.canOpenDevices = { true }
        model.goOn()
        signIn.challengeError = .homeserverOutdated
        model.begin()
        await model.task?.value
        #expect(model.problem == .notYet)
        #expect(model.page == .check)
        #expect(model.signIn.methods.isEmpty)
        #expect(!model.offersDevices, "Nobody was asked about another device")
        #expect(model.canClose && model.canGoBack)
        #expect(WitlyStartFreshScreen.notYet(offersDevices: false)
            == "Witly can’t do this for your account yet. That’s on us, and nothing has changed. Try again another day.")
        model.goBack()
        #expect(model.problem == nil)
        
        start.state = .begun
        let unfinished = makeModel()
        unfinished.begin()
        await unfinished.task?.value
        #expect(unfinished.problem == .later)
    }
    
    @Test("A sign-in that took too long starts over in the same place, without a word")
    func challengeTooOld() async {
        let model = makeModel()
        model.goOn()
        model.begin()
        await model.task?.value
        time += 601
        model.submitSignIn()
        #expect(signIn.calls == ["challenge"])
        #expect(model.page == .check)
        #expect(model.signIn == .init())
        #expect(model.problem == nil)
    }
    
    @Test("If the sign-in is too old at the last tap, it is asked for again and nothing begins")
    func signInTooOld() async {
        let model = makeModel()
        await goToTheLastStep(model)
        time += 301
        model.confirm()
        #expect(model.page == .check)
        #expect(model.problem == nil)
        #expect(start.runs == 0)
        
        await goThroughSignIn(on: model)
        await confirm(model)
        #expect(model.page == .done)
    }
    
    // MARK: A phone without a passcode
    
    @Test("Without a passcode nobody signs in for nothing, and with one it goes on")
    func noPasscode() {
        start.hasPasscode = false
        let model = makeModel()
        model.goOn()
        #expect(model.page == .passcode)
        model.lookForPasscode()
        #expect(model.page == .passcode)
        start.hasPasscode = true
        model.lookForPasscode()
        #expect(model.page == .check)
        #expect(signIn.calls.isEmpty)
    }
    
    @Test("Back from there leads to what changes")
    func backFromPasscode() {
        start.hasPasscode = false
        let model = makeModel()
        model.goOn()
        model.goBack()
        #expect(model.page == .whatChanges)
    }
    
    @Test("If the passcode goes after the sign-in, that sign-in counts until it is too old", arguments: [false, true])
    func passcodeRemovedLater(takesLong: Bool) async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.hasPasscode = false
        model.confirm()
        #expect(model.page == .passcode)
        #expect(start.runs == 0)
        
        time += takesLong ? 301 : 60
        start.hasPasscode = true
        model.lookForPasscode()
        #expect(model.page == (takesLong ? .check : .confirm))
        #expect(model.isSignedIn == !takesLong)
        #expect(model.signIn.methods.isEmpty == takesLong)
    }
    
    // MARK: It doesn't work
    
    @Test("If Face ID isn't right, the page says so and asks again with the same sign-in")
    func notConfirmed() async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.outcomes = [.nothingChanged(.notConfirmed)]
        await confirm(model)
        #expect(model.page == .confirm)
        #expect(model.problem == .notConfirmed)
        #expect(!model.isFinishing)
        
        await confirm(model)
        #expect(model.page == .done)
        #expect(signIn.calls == ["challenge", "sign in"])
    }
    
    @Test("\"Nothing has changed\" only shows when that is certain, and then it can be tried again or left",
          arguments: [WitlyStartFresh.Reason.connection, .later, .unavailable, .busy, .keychain, .signInAgain, .startOver])
    func nothingChanged(reason: WitlyStartFresh.Reason) async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.outcomes = [.nothingChanged(reason)]
        await confirm(model)
        #expect(model.page == .failed)
        #expect(model.canClose)
        
        model.tryAgain()
        await model.run?.value
        // The server wants a new sign-in after these.
        let needsSignIn = reason == .signInAgain || reason == .startOver
        #expect(model.page == (needsSignIn ? .check : .done))
        #expect(start.runs == (needsSignIn ? 1 : 2))
    }
    
    @Test("If the first try has used up the sign-in without an answer, \"Try again\" leads to a new one and doesn't fail once more",
          arguments: [WitlyStartFresh.Reason.signInAgain, .startOver])
    func signInUsedUp(reason: WitlyStartFresh.Reason) async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.outcomes = [.nothingChanged(.connection), .nothingChanged(reason)]
        await confirm(model)
        #expect(model.page == .failed)
        
        model.tryAgain()
        await model.run?.value
        #expect(start.runs == 2)
        #expect(model.page == .check)
        #expect(!model.isSignedIn)
        #expect(ends.isEmpty)
        
        // After the new sign-in the page says it again.
        await goToTheLastStep(model)
        start.outcomes = [.nothingChanged(reason)]
        await confirm(model)
        #expect(model.page == .failed)
    }
    
    @Test("What may have begun never says that nothing has changed, and can't be closed",
          arguments: [WitlyStartFresh.Reason.connection, .startOver, .keychain, .signInAgain])
    func cut(reason: WitlyStartFresh.Reason) async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.outcomes = [.unfinished(reason)]
        start.stateAfterRun = .begun
        await confirm(model)
        #expect(model.page == .unfinished)
        #expect(model.isFinishing)
        #expect(model.problem == nil)
        #expect(!model.isSignedIn)
        #expect(!model.canClose && !model.canGoBack)
        model.close()
        #expect(ends.isEmpty)
    }
    
    @Test("If the server can't finish it right now, the page says so, and \"Finish\" asks again")
    func notNow() async {
        start.state = .begun
        start.outcomes = [.unfinished(.later)]
        start.stateAfterRun = .begun
        let model = makeModel()
        await goThroughSignIn(on: model)
        await model.run?.value
        #expect(model.page == .unfinished)
        #expect(model.problem == .later)
        #expect(!model.canClose && !model.canGoBack)
        
        model.begin()
        await model.run?.value
        #expect(model.page == .done)
        #expect(signIn.calls == ["challenge", "sign in"])
    }
    
    @Test("If it can't be finished here at all, the page says why, and only \"Log out\" is left, without a question",
          arguments: [(WitlyStartFresh.Reason.unavailable, WitlyStartFreshModel.Page.cannotFinish), (.signedOut, .cannotFinish), (.beingDeleted, .beingDeleted)])
    func notPossible(reason: WitlyStartFresh.Reason, page: WitlyStartFreshModel.Page) async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.outcomes = [.unfinished(reason)]
        start.stateAfterRun = .begun
        await confirm(model)
        #expect(model.page == page)
        #expect(!model.isSignedIn)
        #expect(!model.canClose && !model.canGoBack)
        model.close()
        model.goBack()
        model.begin()
        model.goOn()
        #expect(model.page == page)
        #expect(ends.isEmpty)
        
        model.logOut()
        #expect(ends == [.loggedOut])
        #expect(model.alertInfo == nil)
    }
    
    @Test("When only the code is missing it goes on by itself, without a new sign-in")
    func goesOnByItself() async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.outcomes = [.unfinished(.connection), .unfinished(.connection), .unfinished(.busy)]
        start.stateAfterRun = .accepted
        await confirm(model)
        #expect(model.page == .done)
        #expect(start.runs == 1)
        #expect(start.goneOn == 3)
        #expect(waits >= 3)
    }
    
    @Test("If the new code doesn't come for minutes, it ends on the page that finishes it, and without a connection it goes on waiting", arguments: [true, false])
    func newCodeDoesNotCome(hasConnection: Bool) async {
        isReachable = hasConnection
        let model = makeModel()
        await goToTheLastStep(model)
        start.outcomes = Array(repeating: .unfinished(.connection), count: 20)
        start.stateAfterRun = .accepted
        await confirm(model)
        #expect(model.page == (hasConnection ? .unfinished : .done))
        #expect(start.goneOn == (hasConnection ? WitlyStartFreshModel.codeTries : 20))
        #expect(!model.isStarting)
    }
    
    @Test("If another phone finished or overtook it, the pages close", arguments: [WitlyStartFresh.Reason.overtaken, .recoveredElsewhere])
    func anotherPhoneDidIt(reason: WitlyStartFresh.Reason) async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.outcomes = [.unfinished(reason)]
        await confirm(model)
        #expect(ends == [.closed])
    }
    
    @Test("After 15 seconds without an answer the page says so, until there is one again", arguments: [false, true])
    func noSignal(isPhoneOffline: Bool) async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.whileItRuns = { [unowned self] in
            isReachable = !isPhoneOffline
            start.onWaiting?(!isPhoneOffline)
            model.lookAtConnection()
            time += 14
            model.lookAtConnection()
            #expect(!model.hasNoSignal)
            time += 1
            model.lookAtConnection()
            #expect(model.hasNoSignal)
            
            isReachable = true
            start.onWaiting?(false)
            model.lookAtConnection()
            #expect(!model.hasNoSignal)
            time += 14
            start.onWaiting?(true)
            model.lookAtConnection()
            #expect(!model.hasNoSignal, "It counts from the last answer")
        }
        await confirm(model)
        #expect(model.page == .done)
        #expect(!model.hasNoSignal)
    }
    
    // MARK: An interrupted start
    
    @Test("One that was cut off opens with the page that finishes it, and Face ID comes right after the sign-in")
    func finish() async {
        start.state = .begun
        let model = makeModel()
        #expect(model.page == .unfinished)
        model.begin()
        await model.task?.value
        #expect(start.hasLookedAgain)
        #expect(model.page == .unfinished, "The sign-in shows here")
        #expect(model.signIn.selectedMethod == .google)
        #expect(start.runs == 0)
        
        model.submitSignIn()
        await model.task?.value
        await model.run?.value
        #expect(model.page == .done)
        #expect(start.runs == 1)
    }
    
    @Test("If Face ID isn't right there, \"Finish\" asks again, and with a new sign-in only if the last one is too old", arguments: [false, true])
    func finishNotConfirmed(takesLong: Bool) async {
        start.state = .begun
        start.outcomes = [.unfinished(.notConfirmed)]
        start.stateAfterRun = .begun
        let model = makeModel()
        await goThroughSignIn(on: model)
        await model.run?.value
        #expect(model.page == .unfinished)
        #expect(model.problem == .notConfirmed)
        #expect(model.isFinishing, "So the sentence doesn't say that nothing has changed")
        
        time += takesLong ? 301 : 60
        model.begin()
        await model.task?.value
        await model.run?.value
        #expect(start.runs == (takesLong ? 1 : 2))
        #expect(model.page == (takesLong ? .unfinished : .done))
        #expect(model.problem == nil)
        #expect(model.signIn.methods.isEmpty == !takesLong)
    }
    
    @Test("If it can't be looked at again, the page says so and stays",
          arguments: [(WitlyStartFresh.Reason.connection, WitlyStartFreshModel.Problem.noConnection), (.busy, .notConfirmed), (.keychain, .notConfirmed)])
    func finishWithoutAnswer(reason: WitlyStartFresh.Reason, problem: WitlyStartFreshModel.Problem) async {
        start.state = .begun
        start.looks = [reason]
        let model = makeModel()
        model.begin()
        await model.task?.value
        #expect(model.page == .unfinished)
        #expect(model.problem == problem)
        #expect(signIn.calls.isEmpty)
        #expect(!model.signIn.isWorking)
    }
    
    @Test("If nothing is left to finish, the pages close", arguments: [WitlyStartFresh.Reason?.some(.overtaken), .some(.recoveredElsewhere), nil])
    func nothingToFinish(reason: WitlyStartFresh.Reason?) async {
        start.state = .begun
        start.looks = [reason]
        start.stateAfterLook = .some(nil)
        let model = makeModel()
        model.begin()
        await model.task?.value
        #expect(ends == [.closed])
        #expect(signIn.calls.isEmpty)
    }
    
    @Test("Without a passcode an interrupted one leads to the same page, and back to the one that finishes it")
    func finishWithoutPasscode() {
        start.state = .begun
        start.hasPasscode = false
        let model = makeModel()
        model.begin()
        #expect(model.page == .passcode)
        #expect(!model.canClose)
        model.goBack()
        #expect(model.page == .unfinished)
        model.begin()
        start.hasPasscode = true
        model.lookForPasscode()
        #expect(model.page == .unfinished)
    }
    
    @Test("\"Log out\" asks first")
    func logOut() async throws {
        start.state = .begun
        let model = makeModel()
        model.askLogOut()
        await model.task?.value
        #expect(ends.isEmpty)
        let alert = try #require(model.alertInfo)
        alert.primaryButton.action?()
        #expect(ends == [.loggedOut])
    }
    
    @Test("A log-out that was confirmed doesn't come while it runs")
    func logOutDuringTheStart() async throws {
        start.state = .begun
        let model = makeModel()
        model.askLogOut()
        await model.task?.value
        let alert = try #require(model.alertInfo)
        start.beforeFaceID = { alert.primaryButton.action?() }
        await goThroughSignIn(on: model)
        await model.run?.value
        #expect(start.runs == 1)
        #expect(ends.isEmpty)
        #expect(model.page == .done)
    }
    
    // MARK: The code
    
    @Test("Once the app was left, the code only shows again to the owner", arguments: [false, true])
    func appWasLeft(isStillRunning: Bool) async {
        let model = makeModel()
        await goToTheLastStep(model)
        if isStillRunning {
            start.whileItRuns = { model.appWasLeft() }
        }
        await confirm(model)
        if !isStillRunning {
            #expect(!model.isCodeHidden)
            model.copyCode()
            #expect(model.isCopied)
            model.appWasLeft()
        }
        #expect(model.isCodeHidden)
        #expect(!model.isCopied)
        model.copyCode()
        #expect(copied.count == (isStillRunning ? 0 : 1))
        
        isOwner = false
        model.showCode()
        await model.task?.value
        #expect(model.isCodeHidden)
        #expect(model.isCodeSeen == !isStillRunning)
        isOwner = true
        model.showCode()
        await model.task?.value
        #expect(!model.isCodeHidden)
        #expect(model.isCodeSeen)
    }
    
    @Test("Nobody can have saved a code that never showed, but \"Later\" always works", arguments: [true, false])
    func codeNeverShown(isShownLater: Bool) async {
        let model = makeModel()
        await goToTheLastStep(model)
        start.whileItRuns = { model.appWasLeft() }
        await confirm(model)
        #expect(!model.isCodeSeen)
        model.finish(isCodeKept: true)
        #expect(ends.isEmpty)
        #expect(model.code != nil)
        
        if isShownLater {
            model.showCode()
            await model.task?.value
            model.appWasLeft()
            #expect(model.isCodeSeen, "It was there once")
        }
        model.finish(isCodeKept: isShownLater)
        #expect(ends == [.done(isCodeKept: isShownLater)])
    }
    
    // MARK: The words
    
    @Test("Only the connected apps are named, and without one the line is gone")
    func apps() async {
        #expect(WitlyStartFreshScreen.staying([]) == nil)
        #expect(WitlyStartFreshScreen.staying([.slack]) == "Everything in Slack itself.")
        #expect(WitlyStartFreshScreen.staying([.whatsapp, .slack]) == "Everything in WhatsApp and Slack themselves.")
        #expect(WitlyStartFreshScreen.staying(WitlyPlatform.allCases) == "Everything in WhatsApp, Instagram and Slack themselves.")
        
        let model = makeModel()
        await model.loadApps()
        #expect(model.apps == [.whatsapp])
    }
    
    @Test("That the backup comes on is only said where none runs", arguments: [false, true])
    func backup(isMissing: Bool) async {
        start.isBackupMissing = isMissing
        let model = makeModel()
        #expect(!model.isWithoutBackup)
        await model.loadBackup()
        #expect(model.isWithoutBackup == isMissing)
    }
    
    // MARK: - Private
    
    private func makeModel() -> WitlyStartFreshModel {
        WitlyStartFreshModel(startFresh: start, accountService: account, signInService: signIn,
                             actions: .init(loadApps: { [.whatsapp] }, isReachable: { [unowned self] in isReachable }, isOwner: { [unowned self] in isOwner },
                                            askLogOut: { show, logOut in show(.witlyLogOut(id: "logOut", unsent: nil, logOut: logOut)) },
                                            copyCode: { [unowned self] in copied.append($0) }, isAppleEnabled: true, isMicrosoftEnabled: true,
                                            now: { [unowned self] in time }, sleep: { [unowned self] duration in
                                                waits += duration == .seconds(3) ? 1 : 0
                                                await Task.yield()
                                            })) { [unowned self] in ends.append($0) }
    }
    
    private func goThroughSignIn(on model: WitlyStartFreshModel) async {
        model.begin()
        await model.task?.value
        model.submitSignIn()
        await model.task?.value
    }
    
    private func goToTheLastStep(_ model: WitlyStartFreshModel) async {
        model.goOn()
        await goThroughSignIn(on: model)
        #expect(model.page == .confirm)
    }
    
    private func confirm(_ model: WitlyStartFreshModel) async {
        model.confirm()
        await model.run?.value
    }
}

/// Stands in for `WitlyStartFresh`. It ends well, unless it is told otherwise.
final class WitlyStartFreshStandIn: WitlyStartingFresh {
    static let code = WitlyRecoveryCode(rawValue: "INVENTED CODE")
    
    var state: WitlyStartFreshMark.State?
    var hasPasscode = true
    var onWaiting: ((Bool) -> Void)?
    /// How the next tries end, of `run` and `goOn` together.
    var outcomes = [WitlyStartFresh.Outcome]()
    /// What the phone remembers after each of those.
    var stateAfterRun: WitlyStartFreshMark.State?
    var looks = [WitlyStartFresh.Reason?]()
    /// Nil leaves it as it is.
    var stateAfterLook: WitlyStartFreshMark.State??
    var beforeFaceID: () -> Void = { }
    var whileItRuns: () -> Void = { }
    /// From here on nothing stops it, as with the real one, until the pages open again.
    private var hasBegun = false
    var canRemember = true
    var isBackupMissing = false
    var isStartedElsewhere = false
    /// What `run` gets to before its outcome.
    var signsOthersOut = true
    private(set) var hasSignedOthersOut = false
    private(set) var tookBack = [Bool]()
    private(set) var opens = 0
    private(set) var stops = 0
    private(set) var runs = 0
    private(set) var goneOn = 0
    private(set) var hasLookedAgain = false
    private(set) var credential: WitlyFreshCredential?
    
    func pagesOpened() {
        opens += 1
        hasBegun = state != nil
    }
    
    func rememberAccount() async -> Bool {
        canRemember
    }
    
    func stop() -> Bool {
        guard state == nil, !hasBegun else { return false }
        stops += 1
        return true
    }
    
    func wasStartedElsewhere() async -> Bool {
        isStartedElsewhere
    }
    
    func isWithoutBackup() async -> Bool {
        isBackupMissing
    }
    
    func lookAgain() async -> WitlyStartFresh.Reason? {
        hasLookedAgain = true
        if let stateAfterLook {
            state = stateAfterLook
        }
        return looks.isEmpty ? nil : looks.removeFirst()
    }
    
    func run(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge, isTakingBack: Bool,
             onConfirmed: @escaping () -> Void) async -> WitlyStartFresh.Outcome {
        runs += 1
        tookBack.append(isTakingBack)
        self.credential = credential
        beforeFaceID()
        guard stops == 0 else { return .nothingChanged(.wayBack) }
        switch outcomes.first {
        case .nothingChanged(.notConfirmed), .unfinished(.notConfirmed): break
        default:
            onConfirmed()
            if case .nothingChanged? = outcomes.first {
                hasBegun = state != nil
            } else {
                hasBegun = true
            }
            hasSignedOthersOut = isTakingBack && signsOthersOut
            whileItRuns()
        }
        return nextOutcome()
    }
    
    func goOn() async -> WitlyStartFresh.Outcome {
        goneOn += 1
        hasBegun = true
        return nextOutcome()
    }
    
    private func nextOutcome() -> WitlyStartFresh.Outcome {
        guard !outcomes.isEmpty else {
            state = nil
            return .done(Self.code)
        }
        let outcome = outcomes.removeFirst()
        if case .unfinished = outcome {
            state = stateAfterRun
        }
        return outcome
    }
}

final class WitlyFreshSignInStandIn: WitlyAccountDeletionServiceProtocol {
    var now: () -> Date = { .now }
    var challengeError: WitlyAccountDeletionError?
    var signInError: WitlyAccountDeletionError?
    var whileItAsks: () -> Void = { }
    private(set) var calls = [String]()
    private(set) var method: WitlyReauthMethod?
    
    func requestChallenge() async throws -> WitlyDeletionChallenge {
        calls.append("challenge")
        whileItAsks()
        if let challengeError {
            throw challengeError
        }
        return .init(challengeID: "challenge", expiresAt: now() + 600, ttlSeconds: 600, maxAuthAgeSeconds: 300)
    }
    
    func startReauthentication(_ method: WitlyReauthMethod) async throws {
        calls.append("code")
    }
    
    func completeReauthentication(_ method: WitlyReauthMethod, secret: String) async throws -> WitlyFreshCredential {
        calls.append("sign in")
        self.method = method
        if let signInError {
            throw signInError
        }
        return .init(accessToken: "invented-fresh-token", userID: "user", obtainedAt: now())
    }
    
    func deleteAccount(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge) async throws {
        Issue.record("Nothing here deletes an account")
    }
    
    func deletionProgress() async -> WitlyDeletionProgress {
        .notRequested
    }
}

final class WitlyFreshAccountStandIn: WitlyAccountServiceProtocol {
    private let provider: String
    
    init(provider: String = "google") {
        self.provider = provider
    }
    
    func identity() async throws -> WitlyAccountIdentity {
        .init(user: .init(id: "user", email: "sam@example.com", phone: nil, emailConfirmedAt: "2026-01-01T00:00:00Z",
                          appMetadata: .init(provider: provider, providers: [provider])))
    }
    
    func credits() async throws -> WitlyCreditsState {
        .unavailable
    }
}
