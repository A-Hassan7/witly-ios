# Witly first-device recovery

Witly attempts encrypted backup and recovery setup only on the device that owns the AGChat first-install claim and is genuinely verified by Matrix. The one exception is a sign-up that was cut off before this device was signed ("An identity that hasn't signed this phone"). Signing in does not grant trust. The backend never receives the recovery passphrase.

## Initial setup and interruption

The device may take a while to be verified. So before anything else, a device-only Keychain mark says that this first device still needs its set-up. The sign-up waits at most 3 seconds for the device alone, logs when that runs out, and lets the user in. It makes no code itself. `WitlyRecoverySetup` does, as soon as the device is verified and the homeserver can be reached, and waits for the SDK's message backup itself, in this session or after a restart. The sign-up starts it once the session is ready (`WitlyOnboardingFlowCoordinator.goOnWithRecovery(of:)`), so it works behind "Connect your first app", and nobody sees it. When the chats open they take over the same one (`handOver(with:)`, `forChats(of:)`), so there is never a second one beside it. Leaving the set-up, by "Log out" or by signing in again, stops it: what waits writes nothing any more, and the next set-up waits until a try that has begun is over. Once the homeserver has the code, it is still checked and saved, also if the user leaves in that moment. The marks stay as after a cut, so the same account goes on with the same code. A try that couldn't start or was cut off is repeated with a growing delay, at most five times behind the sign-up and five times per start of the chats. The mark goes when the set-up below starts, when recovery turns out to exist already, or at a logout. Meanwhile `WitlyUnfinishedRecovery` waits, and a recovery key made in Settings is refused with the usual error, so two set-ups never run at once.

**Signing in to an app waits for the code** in "Connect your first app" (`WitlyRecoverySetup.finish(within:)`, asked by `WitlyOnboardingConnectViewModel` once the bridge is ready). Otherwise a phone that is lost right then would take the first messages with it. The app's page stays on "Getting … ready…" meanwhile. A tap ends the pause between two tries, and after the fifth try it begins again. After 30 seconds the page says that it didn't work, with "Try again", and the arrow leads to "Skip for now". Connected apps waits in the same way, so skipping is no way around it (`waitInConnectedApps(of:)`), but only while a try runs or is left. After the 30 seconds the sign-in goes on there without the code, as an account whose code can't be made must not be locked out. A tap there costs none of the five tries, and gets one if none is left. Slack's "Start over" waits again too. An account with nothing left to do never waits.

Once the device is verified, the SDK makes a message backup by itself. Until it has the key of that backup, `enableRecovery` takes the backup for somebody else's and refuses. So each try first waits until the SDK is done with it (`waitForE2eeInitializationTasks`). A refusal comes before anything is written on the server, so the attempt marker and the warning of step 2 are then taken back, and the next try starts again. The log gets only the kind of an error.

Three cases stay unfinished:

- Another phone reset the identity ("Can't confirm?") or switched recovery off before the set-up was done (see after step 5).
- A reset was begun on this phone with a build before Element 26.12 and not finished. "Yes, reset now" deleted the backup and threw the identity's keys away before the homeserver asked for the Matrix password, which Witly gives nobody. Recovery made then would lack the identity. Since 26.12 the SDK uploads the new identity first, so without the password nothing is changed.
- A second phone that signed in meanwhile and was never confirmed made the message backup. It lacks the signatures of the first phone and of the identity, so it stays, and nothing is set up.

### An empty backup that nobody can open

If the app is closed after the homeserver has made that backup and before the SDK has stored its key, nobody has the key, and `enableRecovery` refuses every time. Witly then deletes the backup and lets the SDK make a new one. The owner decided on 29 December 2026 that it may do so, only for an empty backup and only if all of this holds at that moment (`WitlyOwnKeys.deleteLockedEmptyBackup`):

| Condition | Asked from |
|---|---|
| This is the account's first device, and its own set-up is unfinished | The phone |
| The device is verified, and the SDK has no backup and isn't making or opening one | The phone |
| The account still uses this phone's identity | The homeserver |
| There is no default key (a live `M_NOT_FOUND`) | The homeserver |
| The backup is signed by this device and by that identity, so no other device made it, and no reset was begun here before it | The homeserver |
| It holds 0 keys | The homeserver |

All but the first are asked twice, the second time together right before the deletion. Offline, after an error or an unexpected answer, nothing is deleted. The log says when a backup was deleted, and when the homeserver didn't confirm a deletion. **A backup that another device uses is never deleted.** To open one, a device has to have made it or to get its key: from the recovery, which doesn't exist without a default key, or from the device that made it, which is this phone, and it doesn't have the key itself. The deletion names the version that was checked, so a backup that another phone made in the meantime isn't touched.

The same gap after a reset that was finished on this phone is covered by the same conditions. After one that wasn't finished, the backup lacks the identity's signature and stays.

### The steps

1. First persist the Matrix session, which the restore does before the set-up can start. Confirm the SDK reports disabled recovery and Matrix returns a live, authenticated `M_NOT_FOUND` for the secret-storage default key. Every other response starts nothing. What a default key means after a cut-off attempt is in step 4. Then check the identity and backup, as described after step 5.
2. Stage a random passphrase in device-only Keychain, claim a durable one-attempt marker, then set a durable storage-pending warning before calling the SDK's initial setup. Keep the marker even after success.
3. Store that same passphrase in synchronizable Keychain only after the verified device reports enabled recovery and backup. Compare the value read back before clearing the warning. Local read-back does not prove iCloud sync or that another device can recover chats. The recovery code stays after a logout, and is removed when the account is deleted. The staged passphrase goes at a logout only if the same value is saved as the recovery code, or if it was never used (`WitlySignOutCleanup`). While the warning stands, the inbox's banner says so and the Board asks to check the code; both ask `WitlyRecoverySaveCheck`. During the first try neither says anything, as it may still work.
4. On re-entry (also through `WitlyRecoverySetup`) with the same verified claimed device, existing attempt and pending markers, and a remote default key, the SDK may try to open the existing secret store with the staged passphrase. It must not re-enable setup, reset a key, fix a backup, or replace a conflicting Keychain value. If the passphrase cannot open it, leave the warning.
5. The SDK writes the default key last. If the homeserver has none, the same device's own attempt was cut off, and it calls the SDK's setup again with the same staged passphrase. Without that passphrase, or if another code is saved, leave the warning.

**No default key doesn't mean that nothing happened.** Tuwunel answers `M_NOT_FOUND` for one that was emptied as well, and that is what a reset of the identity and switching recovery off do. Another phone may have done either while this one was closed or offline, and the SDK's states only say what this phone remembers. Its keys would then be outdated, and storing them would make the account look recoverable when it isn't. So before the setup, and again before the code is saved, `WitlyOwnKeys` asks the homeserver:

| The homeserver has | Then |
|---|---|
| This phone's identity, and a message backup signed by this device and by that identity (the SDK signs every new one with both, if the phone has the keys) | Go on |
| This phone's identity and no backup, because the SDK lost the connection when it tried | Let the SDK make one first, unless the phone remembers one or backups were switched off (`m.key_backup`) |
| Another identity, a backup without one of the two signatures, or an unclear answer | Set nothing up, or leave the warning and save no code |

The app doesn't offer Element's reset for now (`WitlyIdentityReset`, `Witly/AGENTS.md`), so "Can't confirm?" and "Yes, reset now" are gone, with one exception (next section). An earlier build or another client may still have begun one.

A few seconds stay open: another phone can still reset the identity between this check and the last request of the setup. The second check then only notices it.

### An account without an identity

The SDK uploads the identity right after it made it, at the sign-up, tries three times within about two seconds, and never again. If the connection is lost in that moment, the phone keeps an identity that the homeserver doesn't have, and a message backup signed with it. Whether the SDK takes the device for confirmed depends on which of its uploads came last. So the user is either stuck on "Confirm your digital identity" or sees nothing at all, and recovery can't be set up in both cases.

`WitlyMissingIdentityRepair` then makes a new identity, with the SDK's reset. The homeserver takes it without a password, as it has none. The reset also deletes every version of the message backup and empties the default key, so it runs only if:

- the SDK is done with its own uploads (its recovery state is known);
- the homeserver lists this device and none of an identity's three keys, asked again before every step that deletes something;
- it has no default key;
- it has no backup, or only ones that this device made: the one that the SDK uses may hold keys, any other one must be empty. The SDK then puts the phone's keys into the new backup.

The homeserver only shows the newest version of the backup. An older one by another phone can lie under it: the SDK makes a backup only if it sees none, but two phones can look in the same moment. So the repair doesn't leave that to the reset. It first has the SDK delete the one version that it uses, and asks again. An own empty one that is left goes by its number. If one shows up that this phone can't open, it stops there. That one stays and is the account's backup again, and the keys of the deleted one are still on this phone.

**The SDK has to know that its backup is gone.** It stores on the phone which backup it uses and which keys are in it, also across restarts, and looks at the server only when it has a key to upload. If the app deleted that backup itself, the SDK would go on believing in it: a recovery key made then would open nothing, and a log-out wouldn't warn. So the SDK deletes it (`disableRecovery()`, the only call for that) and counts all keys as not backed up in the same step. The call also switches backups off for the whole account, which `WitlyOwnKeys.switchBackupsOn()` takes back at once.

**The SDK doesn't make a new one by itself afterwards.** It makes one at a start of the app only if it has never stored one. A deleted one stays stored: at each start the SDK reports it again, tries to upload the keys, notices that it is gone and leaves it at that. The same happens when anybody else deletes the backup. So if the repair ends without a new identity, `WitlyMissingIdentityRepair` has the SDK make a new backup. `WitlyBackupLetGo` remembers from before the deletion until then that this is still to be done. If the app is closed or offline meanwhile, the next start does it, also on a phone that isn't confirmed.

| The homeserver says | Then |
|---|---|
| All of that | A new identity, and the set-up goes on |
| No identity, and a backup that this phone can't open | No new identity by itself. The page offers "Can't confirm?", as only the user can decide that |
| No identity, but a default key | Nothing by itself. The page offers to enter the recovery key and doesn't look for the identity, so it doesn't offer "Can't confirm?" either |
| An identity that this phone made and that hasn't signed it | The next section |
| Any other identity, or no clear answer | Nothing, and the reset stays closed |

**The reset always asks, unlike in Element.** Its page has Cancel, and "Continue" asks "Are you sure you want to reset your digital identity?" before anything happens. Element 26.12 leaves out both when the reset is the only way on, which is the only case where Witly offers it. "Log out" on that page and on "Confirm your digital identity" ("Sign out" in Element) warns about the messages if they would be lost, and otherwise asks "Log out of Witly?" (`Witly/AGENTS.md` §12). Element signs out at once. Decided by the owner on 30 December 2026 (`PATCHES.md` #68 and #76).

Element's page of the reset says that nothing is lost if the account has no encrypted chats. Here it never says so (`WitlyIdentityReset.mode`), as there is always a backup or recovery that would go.

The page only looks if it has no other way to offer: no other device and no recovery to confirm with. When "Can't confirm?" is tapped it looks again, and the reset itself asks once more after "Yes, reset now", right before it starts. If the account has an identity by then, or the answer isn't clear, nothing is reset: Element's short message for an unknown error shows, and the user is back on the page.

A few cases stay open:

- If the connection is lost again after the homeserver has the new identity and before it has this device's signature, the account has an identity that hasn't signed the phone. On the first device the next section finishes that.
- Another phone can still upload an identity, or make a backup, in the moment between the last question and the reset. With an identity the homeserver wants a password, and the app leaves it at that. But the repair has deleted this phone's own backup by then, and has the SDK make a new one.
- **Another phone's backup shows up and this phone's own is deleted by then.** Confirming this phone with the other one doesn't give it a backup here either. The way out is the same as in the next point, a recovery key made on the other phone, or "Can't confirm?" where the page offers it. Until then this phone has no backup. The SDK counts its keys as not backed up, so a log-out warns.
- **The app was closed or offline in the very moment of the deletion, and a second phone signs in before the next start.** The account had no identity, so the second phone makes one, and its own backup. This phone goes on believing in the deleted backup then, and opens on "Confirm your digital identity".
  - **Confirming this phone with the second one doesn't end that.** The SDK only asks the other device for the backup's key if it has none stored, and it still has the one of the deleted backup. So the new backup stays without this phone's keys, the second phone can't read the older messages, and "Allow key storage" ends with an error. Nothing is lost on this phone.
  - **A recovery key made on the second phone ends it.** There the user taps "Create recovery key" in the inbox, and saves the key that is shown, which counts from then on; before that tap no key is made. This phone, once confirmed, then shows "Your key storage is out of sync" in the inbox, and the user enters that key under "Enter your recovery key". The SDK switches to the new backup and uploads this phone's keys, and the second phone can read the older messages after its next start. The order matters: before the second phone has made a key, this phone only offers "Allow key storage" with its error, and nothing tells the user to go to the other phone. A key made on this phone doesn't help, as by the code it would hold the key of the deleted backup.
  - **A log-out would lose those messages, so it warns.** The SDK notices that the backup is gone only when it has a key to upload, and forgets that at every start. So `WitlyLogoutCheck` doesn't rely on it. It asks the server whether there is a backup, and a log-out warns when there is none and when nobody can tell. That the server has one isn't enough either, as it can be another one: as long as `WitlyBackupLetGo` still says that the deletion was begun, the backup doesn't count as working. Opening recovery on this phone, as above, ends the warning, as the SDK then has checked the key against the server's backup. "Log out" on "Confirm your digital identity" and on the page of the reset makes the same check.
  - The app doesn't correct it by itself: the call would also empty the recovery that the second phone may have set up.

### An identity that hasn't signed this phone

The SDK uploads the identity first and this device's signature after the answer. If only that answer is lost, the account has an identity, and the SDK never sends the signature. The user is stuck on "Confirm your digital identity", with nothing to confirm with. A reset doesn't help: it ends at a password that nobody has.

But the phone still has the private keys of exactly this identity. The SDK has no call that only sends the signature. Opening recovery does it, though: `recover()` reads the identity's keys from there and signs the device with them. So `WitlyFirstDeviceRecovery.finishSignUp()` does the set-up of the first device early, and opens the new recovery once with the same code. The page calls it when it opens and with every "Try again", and doesn't try a saved code meanwhile. Nothing is reset or deleted. It only runs on the first device with an unfinished set-up, and if

- the SDK says that the identity is confirmed. For the own one that means that the phone has the private master key that belongs to it, or that another device confirmed this one, which would then be signed;
- the homeserver has an identity with the same master key;
- it lists this device, and the identity's signature is not among the device's;
- it has no default key.

An error or an unclear answer to any of these means that nothing happens. The other rules of the set-up stay as they are, also the backup that has to be signed by this device and this identity. Only "the device is confirmed" doesn't count here. The four checks take its place, as it means the same: the identity is this phone's own. Everywhere else the set-up still waits for a confirmed device.

If it stops half way:

| Cut off | Then |
|---|---|
| Before the homeserver has a default key | The next "Try again" or start goes on with the same staged passphrase |
| After that, before the signature | The account has recovery now. The page finds the staged passphrase by itself, as with any saved code, and that signs the device. The set-up then saves the code |
| After the signature | The device is confirmed, and the set-up goes on as after any restart |

Two states stay as they are (`canNeverFinish()`). After a "Try again" that ended in one of them the page says that the account is locked, and offers to delete it too. It never does after a try that failed for now:

- **The message backup isn't this phone's, or nobody can open it.** A second phone made it, or this phone made it and was closed before it had the key. An empty one of the second kind is only deleted on a confirmed device.
- **The phone holds a saved code already.** That is only so if an account with the same name was there before, such as a homeserver that was made again. A saved code is never replaced by the set-up, so nothing is signed. The set-up stays unfinished, and goes on if the code is gone.

**"Log out" would lose the only keys of the identity.** So on this page it shows the usual warning, "You're about to lose access to your encrypted chats".

**A phone that was already signed out can't be helped this way.** After that the private keys are gone, and for the app the account looks like that of somebody who lost everything. It needs the real reset, below.

The recovery credential is the staged high-entropy passphrase in both the initial and reconciliation paths. The SDK's returned export key is not persisted as a second app credential.

## Starting fresh

For somebody with no recovery code and no other device: the account gets a new identity, message backup and recovery code, and keeps everything else. **What only the old backup could open is lost for good**, so nothing of this ever runs by itself. `WitlyStartFresh` does it, `WitlyStartFreshService` asks Witly's server. Its pages are `WitlyStartFreshScreen`, and `WitlyStartFreshFlow` opens them: "Start fresh" on "Your messages are locked", which shows if the homeserver says that there is no code and no other device, or if the user says that they have lost them.

1. A challenge from Witly's server, then a new sign-in. The session from it is never installed or saved, unless an account is taken back (below).
2. Face ID, Touch ID or the passcode. A phone without a passcode refuses. `WitlyOwnerQuestion` is the one place that decides that.
3. With a mark from before, it is compared with the homeserver first (below). Without a mark it then looks for a way back (below), or, if an account is taken back, signs all other devices out.
4. The homeserver's clock is read, for `WitlyNewStart`. Then the one-time pass. Only in memory, and never logged.
5. The mark `begun` is kept on the phone (`WitlyStartFreshMark`), then `resetIdentity()` and `reset(auth:)` with the pass where the password belongs. Without an answer the same handle and pass are repeated until the pass runs out. Only a refused pass and "signed out" (`M_UNKNOWN_TOKEN`) end it at once.
6. The app asks the homeserver what it has. **What the SDK returns doesn't say it:** after a failure behind the upload, its next try reports success without having deleted the old backup. Once the new identity is this phone's, the time goes into the account data (`com.witly.start_fresh`), and nothing waits for that.
7. The old codes on the phone go, the mark becomes `accepted`, and the usual set-up of a first device makes the new code.
8. The code is checked with the homeserver (`WitlyRecoveryCodeCheck`) before anybody sees it. Then the mark goes.

From 2 on iOS is asked for time in the background, about half a minute, so that a locked phone doesn't cut it off.

**The SDK (26.12.17) uploads the new identity first and deletes the old backup and recovery only once the homeserver has taken it.** So until then nothing has changed.

| It stops | Outcome | Then |
|---|---|---|
| A way back has turned up, or nobody can say | `nothingChanged(.wayBack)`, `.startedElsewhere`, `.changed` or `.unclear`. No pass was asked for, except for what turns up during that | The pages close, say "Already started fresh", lead back to the first page, or ask again in place (below) |
| Before the mark | `nothingChanged`, with the reason. If an account is taken back, the other devices can be signed out by then (`hasSignedOthersOut`) | From the beginning |
| The pass is refused and the identity is as before | `nothingChanged` | From the beginning |
| This phone was signed out | `unfinished(.signedOut)`, `begun` | A new sign-in to Witly. The homeserver can have taken the identity before |
| The server isn't ready (`homeserver_not_ready`, `reset_unavailable`, `reset_unsupported`), or refuses with something unknown | `nothingChanged(.later)`, or `unfinished(.later)` with a mark | The same again, later |
| The server doesn't know this phone (`device_unknown`) | The same with `.unavailable` | With a mark it can't be finished here |
| The account is being deleted (`deletion_pending`) | The same with `.beingDeleted` | Nothing |
| No clear answer | `unfinished`, `begun` | A new sign-in, and all of it again |
| The homeserver has the new identity and the app was closed before the SDK stored its private keys | `unfinished`, `begun` | The same. Nobody has those keys |
| The old backup or recovery is still there | `unfinished`, `begun` | The same. Only a reset deletes them |
| The keychain doesn't forget the old code | `unfinished(.keychain)`, `begun` | `lookAgain()`, and then only the code is missing |
| The new code is missing or not confirmed | `unfinished`, `accepted` | `goOn()`, without a sign-in, and with the same code |
| Another device started fresh since, whatever the mark was | `unfinished(.overtaken)`, no mark | This phone is confirmed in the usual way |

**The mark is only what the phone remembers.** `lookAgain()` compares it with the homeserver, and `run()` does so by itself before it signs anybody out or asks for a pass. The mark holds the public key of the identity from before, and the ID of the recovery key from before:

| The account's identity now | The mark |
|---|---|
| The one from before | Goes. Nothing had changed, and the phone may be confirmed with the old code by now |
| Made by another device | Goes, `overtaken` |
| This phone's, with its private keys, no recovery, and no backup but one that this identity signed | `accepted`: only the code is missing |
| The same, with a recovery that has another key than before | Goes, `recoveredElsewhere`. Somebody set it up since, here or on another phone, and it stays. `run()` is `done` if the code is on this phone |
| This phone's otherwise | Stays `begun` |
| No answer | Stays as it is |

Signing out forgets it.

**A way back can turn up while the pages are open**: iCloud Keychain brings the code, somebody confirms this phone on another one, or another device starts fresh. Then a start would replace an identity and a backup that are in order. So `rememberAccount()` notes the account's identity and recovery key as the pages open, and after Face ID, before a pass is asked for, `run()` only goes on if the homeserver says all of this:

| What is asked | It stops with |
|---|---|
| The identity is the one from when the pages opened | `.startedElsewhere` if it is another one, `.changed` if there was or is none |
| This phone isn't confirmed, for the SDK and for the homeserver | `.wayBack` |
| No code on this phone opens the recovery, or what it opens is clearly another identity than the account has now (`isOfAnotherIdentity`), so that it can't confirm the phone | `.wayBack`. `.unclear` if nobody can tell whose recovery it is |
| The recovery has the key from when the pages opened | `.changed` |
| Anything of this without a clear answer, also without a connection | `.unclear` |

**After `.changed` nothing may go on, and not begin again either**: another device most likely still works. "Try again" closes the pages, and so does "Continue" on "Already started fresh". Both lead to "Confirm your digital identity", which looks again as when it opened (`witlyLookAgain()`). It says "Your recovery code has changed" if the homeserver confirms that for the code saved here. Only `.unclear` is tried again in place, and compared with the same identity and key.

Identity and key are compared once more right before the pass, and whether the phone is confirmed right after it. The pages also close by themselves as soon as the phone is confirmed (`phoneWasConfirmed()`). `stop()` then keeps a Face ID that is still asked from starting anything. Once it has begun, `stop()` does nothing, as it is the start itself that confirms the phone.

Going over it twice loses nothing: the phone puts all its keys into the newest backup.

### "Was this you?" and taking the account back

After a fresh start every other device of the account asks once whether that was the user. `WitlyWasThisYou` asks the server and remembers on the phone what was said, `WitlyStartFreshFlow` decides when the question shows, and the contract is in AGChat's `docs/mobile-integration.md`.

| The server answers the question | Then |
|---|---|
| A list | One question for each device, with its newest time. An answer counts for all entries of that device |
| `403` with `device_signed_out` or `sign_in_required`, or the phone has no sign-in to Witly any more | "Sign in again", in place. After it the question. "Not now" closes it until the next start of the app |
| `409`: it doesn't know this phone | Nothing is asked before the next start of the app |
| `404`, or anything else that can't be read | Nothing now, and again when Witly comes back to the front |
| `5xx`, `401`, `408`, `429`, or nothing | Again every three seconds, ten times, and then when Witly comes back to the front |

The new sign-in only counts for the account of the chats on this phone. `GET /provision/status`, asked with it before it is installed, says whose it is (`WitlySignInAgain`). A different account or no answer changes nothing.

| The user | The phone remembers (`Memory`) | The server hears |
|---|---|---|
| "It was me" | `answered`. Never asked again here | At once, and again at each look until it doesn't list it any more |
| "It wasn’t me", about a start from before their own last one (`ownStart`) | `answered`. There is nothing to take back, so Your devices opens, where others can be signed out. An unconfirmed phone asks about it once it is confirmed | At once |
| "Not now", or leaves a page after it | `putOff`. Only the notice and the quiet button are left | Nothing |
| Takes the account back | `takingBack`, from the last tap on | Once the new code has been checked, right before the mark goes: everything that it had listed, and at later looks what is from before that start (`tookBack`) |
| Closes the app before the mark `begun` | Nothing | Nothing, and the page comes again |
| Closes it after that | `takingBack` and the mark. "Starting fresh isn’t finished" comes first | At the end of that |

Taking it back is a start with `isTakingBack`. It differs in this:

1. The challenge comes from the sign-in that the app had, as always. After Face ID the new sign-in takes its place (`WitlySession.establish`), as the old one ends too.
2. The chat login is got once more with the same installation secret, so that the server knows whose sign-in it is. It has to be for this device. The phone keeps the new token for the next time the chats are opened (`WitlyChatLogin`). Homeservers before Tuwunel 1.8 end the old one: the chats are opened again with the new one then, and nothing is removed. If the answer was lost, that holds for an hour. **Every homeserver has to be on 1.9.1 or newer before this goes to anybody outside the team**, as the start can't get to its end otherwise.
3. `POST /devices/sign-out-others`, and never a `DELETE` for a single device. Only `204` counts. **Until then no pass is asked for and nothing is replaced.** The homeserver is asked nothing before it: this phone's login there can have ended, and that doesn't log it out while the question or these pages are open (an hour at most). After the `204` the chat login is got once more with the same secret. If the one from before had ended, the chats open again, the question comes again, and the user signs in a second time.
4. Then the pass and the rest as above. Identity and recovery aren't compared again, as what the other device changed until then is to be replaced. A phone that is confirmed, or has a code that works, goes on too, and so does one while yet another device has started fresh. If nobody can say what the account has, it stops before the pass, when the others are signed out already.

Without a sign-in to Witly there is no challenge. "Check it’s you" then opens "Sign in again" over the pages and asks for the challenge once more after it. The sign-in of the start itself comes after that, as it has to be newer than the challenge.

If the homeserver is too old, the server answers the challenge with `409` `homeserver_outdated`, for any start. Nothing has changed then, and the page says that it can't be done yet. Whoever takes their account back gets the button "Your devices" there, if this phone is confirmed: signing out one device works on old homeservers too. The question stays `putOff`.

| The sign-out | Outcome |
|---|---|
| `502`, other `5xx`, `408`, `429`, or nothing | Again, five times together, then `.othersStillSignedIn` |
| `409` `caller_device_unknown` | The chat login once more, then again |
| `403` `sign_in_required` or `device_signed_out`, `401` | `.signInRefused`: a new sign-in with the same challenge, or with a new one once that has run out |
| No secret on this phone, the login is another device's, any other refusal | `.othersStillSignedIn` |

Another try with the same sign-in doesn't sign out again. One with a newer sign-in does, as somebody can have signed in since.

**What the pages do, and have to keep doing:**

- **Offer to finish it outside of "Confirm your digital identity" too,** whenever `state` isn't nil. Cut off after the phone's confirmation and before the old backup is gone, the phone is confirmed, new messages aren't backed up, and no new code can be made until it is finished. So they open by themselves when Witly is opened, and "Finish" on the page Recovery code opens them too. Signing out isn't a way on: it costs what only this phone holds.
- **Call `lookAgain()` before offering it.** Otherwise they could offer to replace a backup that is in order.
- **Call `pagesOpened()` and `rememberAccount()` as they open**, and `phoneWasConfirmed()` when the phone is confirmed (above).
- **Say that the backup comes on** where the homeserver has none (`isWithoutBackup()`), as for somebody who had switched off "Back up my chats". It is on purpose, as the new code needs a backup. It can be switched off again right after.
- **"I’ve saved it" only once the code has shown** (`isCodeSeen`). Otherwise nobody would be reminded of a code that nobody saw. "Later" is always there.
- **Say why an interrupted one can't be finished**: not now, not on this phone (only after `device_unknown` or "signed out"), or not at all. "Log out" on the last two doesn't ask, as the question would be about a recovery code, and none works then.
- **A code from `goOn()` only shows to who passed Face ID or the passcode:** `goOn()` itself doesn't ask, so the pages only call it after a `run()` of their own. If the app was left meanwhile, the code is hidden until "Show my code" has asked again. The text above it says then that the code is ready, and not "This is your new recovery code".
- **`NSFaceIDUsageDescription` names this use** (`ElementX/SupportingFiles/target.yml` and `InfoPlist.strings`).

## A backup that the user switches off

"Back up my chats" switched off has the SDK delete the backup, empty the recovery and write `m.key_backup` with `enabled: false` to the account (`disableRecovery()`). The account holds the choice, so it also counts on the user's other devices. Nothing else is stored for it. The SDK asks for it before it makes a backup by itself, and so does Witly's own set-up (`WitlyOwnKeys.isBackupToBeMade`). Making a backup takes it back: "Back up my chats" switched on, or a new recovery code.

**But the SDK keeps the key and the number of the deleted backup on the phone**, and at every start of the app it reports that backup as enabled, before it asks anybody. So the switch was on again after a restart, although there was no backup. Nothing was stored: the homeserver answers an upload to a deleted backup with `M_NOT_FOUND`, or with `M_WRONG_ROOM_KEYS_VERSION` if there is another one, also Tuwunel 1.9.1, and the SDK then notices. It has to have a key to upload for that.

`SecureBackupController` therefore looks at the account's choice (`WitlyBackupChoice`) whenever a backup is enabled out of nothing, and not made or opened just now (seam #142):

| The account says | Then |
|---|---|
| Switched off | The backup counts as off everywhere in the app. The SDK writes the choice only after it has deleted the backup, so what it reports is that one |
| Not switched off, or never set | It counts as on, as the SDK says |
| Nothing, as when offline | What the last sync brought counts |

What the last sync brought is asked first, so that the switch is right at once and also offline. The homeserver has the last word. **A new recovery code never holds the key of a deleted backup.** The SDK would take that one for a working one, and the code would open nothing. So before each new code `SecureBackupController` asks the homeserver whether there is a backup, and makes one if not. The account's choice isn't enough for that: a try that is cut off has already set it to "on", while the SDK forgets the deleted backup only once the new one is made. If the choice is "off" and another device's older backup has come to light, no code is made, as nothing here can open that one.

**Nothing offers a recovery code while the backup is switched off**, as making one switches it on again, and the user was warned when they switched it off. The SDK calls recovery `disabled` then, as for an account that never had a code. So whenever it does, `SecureBackupController` asks for the same choice (`witlyIsBackupSwitchedOff`, the phone first, then the homeserver), and `WitlyRecoverySaveCheck` says `switchedOff`: no card in Chats, and no "Save recovery code" in You. While a repair of the identity isn't finished (`WitlyBackupLetGo`), "off" doesn't count as the user's choice, as the repair writes it itself for a moment and can be cut off right then. Until the app has asked, nothing is offered either, so that no card comes and goes. For an account without a code, and when nobody answers, the card "Get a recovery code" shows. It doesn't say that chats are backed up.

Switching off also ends a repair that wasn't finished (`WitlyBackupLetGo`), which would make a new backup at the next start. If the backup turns out to be off while the page that switches it off is open, the page closes.

What stays: until its first upload was refused, the SDK itself goes on believing in the deleted backup. So after each start it offers the homeserver encrypted keys once, and the homeserver refuses them. Only the SDK can end that, by forgetting the key when it deletes the backup.

## A key that the user changes or types

`SecureBackupController` hands a recovery key to `WitlyRecoveryCodeKeeper` once the SDK has accepted it: after "Change recovery key" made a new one, and after a typed key opened the recovery (in Settings, from the banner in the inbox, or on "Confirm your digital identity"). It takes the place of the saved code of this account, so the next sign-in uses it by itself, and iCloud Keychain carries it to the user's other devices, where the old one is outdated too. A key that was refused changes nothing. A typed key never replaces a backup that the homeserver has; if there surely is none, this phone makes one that the key opens (`Witly/AGENTS.md` §12). If the answer about a new key got lost, the app compares it with the homeserver's later and hands it over then (`Witly/AGENTS.md` §12). This is the only way a saved code is ever replaced. It also clears the storage-pending warning, as a working code is saved now.

Copying a new code puts it on the clipboard of this device only, for two minutes.

## The next sign-in

Every sign-in gets a new device ID, and an unconfirmed device can't read older encrypted messages. When the page "Confirm your digital identity" opens and the account has recovery set up, `WitlySavedRecoveryCode` tries what this phone holds for exactly this user ID and homeserver, in this order:

1. the recovery code;
2. staged passphrases of earlier devices, the newest first, if their attempt marker is set. They only stay at a logout while they may be the only key.

It calls the SDK's `recover`, which checks the key against the homeserver, imports the account's secrets and so confirms the device. It never calls `recoverAndFixBackup`, which can replace a key backup, and it writes, replaces or removes no Keychain entry. The code is not logged.

| | What the user sees |
|---|---|
| It worked | The page loads for a moment and the app goes on |
| The account's code, and the homeserver says that there is another one now | "Your recovery code has changed", with "Enter recovery code" first. The old one isn't offered again and stays saved until the new one has worked |
| A code that didn't work for any other reason, a homeserver that can't be reached, or no result in 30 seconds | The page says that the saved code didn't work and offers "Try the saved code again", next to the usual ways |
| A code can't be read now, as on a locked phone | The same, and the page tries by itself when the app becomes active |
| No saved code | The page as in Element. One that iCloud Keychain brings later is tried when the app becomes active |

`recover` signs the device first and stores the key of the message backup last. If the app is closed or goes offline in between, the session is verified but its recovery is incomplete, and the page never opens again. `WitlyUnfinishedRecovery` then tries the same codes for as long as the session lives: 10 seconds after it sees that state, so that a confirmation under way can finish by itself, and only while the homeserver can be reached. After a failure it waits longer each time and stops after five. Until it worked, Element's banner "Your key storage is out of sync" stays as the other way on.

The recovery code syncs through iCloud Keychain, so this also confirms another iPhone of the user that has it. If the key was replaced somewhere that doesn't share this keychain, the saved code is outdated until the user types the new one.

## Showing the code

Settings → Privacy and security → Recovery code has "Show Witly recovery code" on every confirmed device with working recovery, also after a new sign-in, if the phone holds a code of this account (`WitlyRecoveryCodeReveal`). It is behind Face ID or the passcode, and the code hides after 30 seconds, in the background, and when the page closes.

When the page opens, `WitlyRecoveryCodeCheck` compares the saved codes with the description of the account's present key on the homeserver, and does it again right before a code is shown:

| | What the user sees |
|---|---|
| A saved code opens the present recovery | The row, and that code |
| Every saved code is outdated | No row |
| Nobody can tell, as when offline | The row. Showing the code then says "Check your connection and try again" |

The check only reads. The SDK's `recover` would also sign the device again and restart the key backup, each time the page opens.

"Copy" below the code puts it on the clipboard of this device only, for two minutes (`WitlyRecoveryCodeClipboard`).

## A code that the user hasn't kept yet

Witly makes the code by itself, so the user hears of it once, from `WitlyCodeReminder`. Nothing is said during the sign-up, and there is no notification.

| | When | Until |
|---|---|---|
| The card "Keep your recovery code safe" in Chats | An app is connected and its chats are there, this phone can show the code, and the app is opened on another day than the one on which this phone first saw this code. It waits while another notice stands there | "Show my code" or × is tapped, for good |
| The row "Save recovery code" in You, or the badge in today's settings | The same moment. At once after "Later" below the code of a fresh start, and then the card comes on another day | The code is kept |
| "Keep your code safe" on the page Recovery code, and "Not saved yet" in Privacy and lock. The tile in You says nothing about the code | At once | The code is kept |

**A new code that nobody has seen** is different: the answer to it got lost, and later it turned out to count. Then the card and the row come at once, not on another day, and if there was a working code before, everything says that the old one no longer works ("You have a new recovery code", "Save your new recovery code", "Save your new code"). If the page of the new code is still open, it says so itself and there is no card.

**Kept** is a code for which "I've saved it" was tapped, or one that the user made or entered by hand. Looking at it isn't enough, nor is "Copy", as the copy is gone after two minutes. None of this shows while the backup is switched off, or while the app can't tell.

**Where that is remembered: for the account**, in its account data on the user's own homeserver, as `com.witly.recovery_code`:

```json
{"kept_key": "<ID of a key>", "card_key": "<ID of a key>"}
```

Each is the ID of the key that was the default one at the time (`m.secret_storage.default_key`). The homeserver has given out that ID itself, and nothing can be learned from it about the code. **The code, or anything made from it, never goes there.** A later code has another ID, so it starts over. The phone remembers the same in its `UserDefaults`, for the time without a connection: what couldn't be sent is sent with a later look. A log-out removes that part.

## The server has lost the backup

The code from before starts it again: the page Recovery code asks for it first, and the SDK makes a new backup that it opens, with every key of this phone. A backup that the server has is never deleted or replaced by a typed code. A right code that doesn't open the backup there says so. A new code starts the backup again too, but ends the old one, so the app asks before. The same words are on the page of a phone that doesn't use the backup the server has, as after another phone has started it again. Without a code Chats and You speak of the lost backup as the page does. See `Sources/Witly/AGENTS.md` §12.

## Checks before shipping

- On a new account: on the first day Chats has no card. On the next day there is one, and after a tap on it none, also on a second phone. "Not saved yet" goes on both phones once one of them says "I've saved it".

- Build the complete app with Xcode and exercise the fresh-account first-device path. Check whether SDK verification/backup states settle in time and whether the banner clears only when storage is confirmed.
- While the first phone's set-up is unfinished and its app is closed, do on the server what a reset on another phone does first: delete the backup, empty the default key, and make a backup signed by another session. Open the app again: it sets nothing up, and the server still has no default key.
- Interrupt after the remote setup but before the Keychain save. Relaunch the app with the original signed-in session and verify the existing key is reused. A launch may set recovery up only on the first device, and only while the homeserver has no default key and still uses this phone's identity and backup: with a new recovery credential if the set-up never started, with the staged one if it was cut off.
- Sign up with the homeserver's answers delayed, so that verification takes longer than 3 seconds: the recovery code exists afterwards, while "Connect your first app" still shows, and also after a force-quit or a log-out there. Tap an app before that: its sign-in comes only after the log says `Recovery set-up on the first device: completed`. Repeat it several times: the set-up and the SDK's own backup start at the same moment.
- Close the app after the homeserver made the message backup and before the SDK stored its key. The next start replaces the backup and finishes the set-up. With a key in the backup, or after a reset that was begun and not finished, nothing is deleted.
- Confirm healthy and failing Keychain cases on iOS, not just mocked persistence or local reads. On a verified iPhone, also after a new sign-in, open the Recovery code page, tap “Show Witly recovery code,” authenticate and check the app shows no code offline, and has no row for an outdated one, and verify the code disappears when leaving the screen, backgrounding the app, or after 30 seconds.
- Log out and sign in again without typing the code, and read the older encrypted messages. Repeat without a saved code, and offline: the page has to offer a way on.
- Get a new code and cut the connection right after the tap, so that the homeserver takes it and the answer gets lost. The page says "We’re still checking your new code", and so does the page Recovery code, without a code to show. With the connection back the open page changes to "Save your new code" by itself. The same with the app closed in between: Chats has the card at once, and the code it leads to opens the older messages after a new sign-in.
- Delete the backup on a test server. Chats and You say so. Type the old code on the page Recovery code: the page shows the usual state, the server has a backup again, and a second phone opens the older messages with the same code. A wrong code is called incorrect, and the server still has no backup.
- With a new code that nobody has seen, tap "Log out" and "Show my code": Face ID, then the code. "I’ve saved it" leads back to Account. Once more, and cancel Face ID: the page stays with "Show my code". Nothing logs out.
- Change the recovery key, log out and sign in again: the older messages can be read with nothing typed. The same after typing a key once. A wrong key leaves the saved code as it is.
- Switch "Back up my chats" off, close the app and open it again, also in airplane mode and after an update: it stays off, and the server has no backup (`GET /room_keys/version` answers 404). Switch it on: it stays on after a restart. Switch it off, restart, get a new code: the server has a backup again. The same if the connection is lost during the first try and the second one works: after signing in again with that code the older messages can be read. A new account has one without doing anything.
- Close the app right after the page confirmed the device, before the backup key arrived. Open it again: within half a minute the older messages can be read.
- Confirm subsequent devices cannot generate or replace a code by themselves. Verifying iCloud sync and restoring historical chats on a second device are separate tests.
- Reach "Confirm your digital identity" at a slow sign-up, and on a new device with no other one and no recovery: it offers "Try again" and never "Can't confirm?". Once the account is surely locked it also offers "Start fresh" and "Delete account". With a code or another device to confirm with, "I can’t find my code", "I don’t have either" or "I don’t have another device" opens a page that does.
- Do the same on a phone whose sign-up was cut off: turn the connection off during "Try again" and on again at once. The page says that Witly can't connect, never that the messages are locked. With a code to enter, and the connection off while the page opens, "I can’t find my code" names the other device too. With a saved code that failed offline the button isn't there.
- Cut the connection for two seconds when the identity is uploaded at a sign-up, and open the app again: the server has an identity, a new backup and a recovery key afterwards, and nobody was asked anything.
- Start fresh, only with a throwaway account on dev. Connect an app, save nothing, sign out, and sign in on a phone without the code. "Your messages are locked" or "I can’t find my code" leads to "Start fresh". Afterwards, in a chat that was there before: a message from the other app arrives and can be read, one from the phone arrives there, and Ask Witly knows both. Credits, connected apps and What Witly knows are as before. The new code opens the messages on a second phone. Once more on a phone without a passcode: "Set a passcode first" comes before the sign-in.
- Start fresh, cut off: once with the connection cut right after Face ID, once with the app closed there, and once with the phone locked there, which it should survive. **Don't sign out afterwards**, as the phone may hold the only keys. Open Witly again: "Starting fresh isn’t finished" comes by itself once there is a connection. In airplane mode the app opens as usual, and the page Recovery code says the same, where "Finish" says that Witly can’t connect. "Finish" asks for a new sign-in each time, also when only the code is missing. In the end the new code opens the messages on a second phone.
- Start fresh, overtaken: cut it off on one phone as above, then start fresh on another one and let it finish. When the first one is opened again, no page of "Start fresh" comes and nothing is changed there, and the code of the second one still works.
- Start fresh, two phones with the same saved code that aren't confirmed: cut it off on the first one right after Face ID, so that it says "Starting fresh isn’t finished", and leave it. Open Witly on the second one. The saved code doesn't work, the page doesn't say that the code has changed, and "I don’t have either" leads on to "Start fresh", which comes to a new code. The first one then offers nothing to finish.
- Start fresh, a used-up sign-in: turn the connection off right after Face ID. If the page says "That didn’t work. Nothing has changed.", turn it on again: one "Try again" goes on, or leads to "Sign in again to carry on. Nothing has changed yet."
- Start fresh, a way back: leave the page "Start fresh now?" open and confirm the phone from another one that is still signed in. The pages close, and Chats says "No need to start fresh" until the × is tapped. Once more with the question of Face ID open: nothing begins, whatever Face ID says. Then, with the page open again, start fresh on the other phone and let it finish: the red button leads to "Already started fresh", and the new code of the other phone still works.
- "Was this you?", with throwaway accounts on dev and two phones, A and B, both signed in. Start fresh on B. Open A again: the question comes before "Your recovery code has changed". "It was me" leads to that page, and it isn't asked again after a restart. Once more with "It wasn’t me" and "Not now": that page has "It wasn’t me" at the bottom. From there take the account back, without B's code: B is signed out, A shows a new code, and that one opens the messages on a third phone.
- The same, cut off: close A right after Face ID, and once in airplane mode from there. Either the question comes again and B's identity is untouched, or "Starting fresh isn’t finished" comes and leads to the new code. After that the question is gone.
- Start fresh, what only dev can show: **the homeserver has to give back this device's signature on the master key.** All of the comparison rests on it, and without it every own fresh start is called `overtaken`. After a fresh start, and before anything else, ask `POST /_matrix/client/v3/keys/query` with `{"device_keys": {"<user ID>": []}}`: `master_keys.<user ID>.signatures.<user ID>` must have `ed25519:<device ID>` of the phone that started fresh. Without that request: cut it off on one phone right after Face ID and finish it on the same one. It must come to the new code there.
