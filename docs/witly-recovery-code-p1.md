# Witly first-device recovery

Witly attempts encrypted backup and recovery setup only on the device that owns the AGChat first-install claim and is genuinely verified by Matrix. Signing in does not grant trust. The backend never receives the recovery passphrase.

## Initial setup and interruption

1. First persist the Matrix session and confirm it can be read back for the same device. Confirm the SDK reports disabled recovery and Matrix returns a live, authenticated `M_NOT_FOUND` for the secret-storage default key. Fail closed on all other responses.
2. Stage a random passphrase in device-only Keychain, claim a durable one-attempt marker, then set a durable storage-pending warning before calling the SDK's initial setup. Keep the marker even after success.
3. Store that same passphrase in synchronizable Keychain only after the verified device reports enabled recovery and backup. Compare the value read back before clearing the warning. Local read-back does not prove iCloud sync or that another device can recover chats. The recovery code stays after a logout, and is removed when the account is deleted. The staged passphrase goes at a logout only if the same value is saved as the recovery code, or if it was never used (`WitlySignOutCleanup`).
4. On re-entry with the same verified claimed device, existing attempt and pending markers, and a remote default key, the SDK may try to open the existing secret store with the staged passphrase. It must not re-enable setup, reset a key, fix a backup, or replace a conflicting Keychain value. If there is no remote key or the passphrase cannot open it, leave the warning.

The recovery credential is the staged high-entropy passphrase in both the initial and reconciliation paths. The SDK's returned export key is not persisted as a second app credential.

## A key that the user changes or types

`SecureBackupController` hands a recovery key to `WitlyRecoveryCodeKeeper` once the SDK has accepted it: after "Change recovery key" made a new one, and after a typed key opened the recovery (in Settings, from the banner in the inbox, or on "Confirm your digital identity"). It takes the place of the saved code of this account, so the next sign-in uses it by itself, and iCloud Keychain carries it to the user's other devices, where the old one is outdated too. A key that was refused changes nothing. This is the only way a saved code is ever replaced. It also clears the storage-pending warning, as a working code is saved now.

## The next sign-in

Every sign-in gets a new device ID, and an unconfirmed device can't read older encrypted messages. When the page "Confirm your digital identity" opens and the account has recovery set up, `WitlySavedRecoveryCode` tries what this phone holds for exactly this user ID and homeserver, in this order:

1. the recovery code;
2. staged passphrases of earlier devices, the newest first, if their attempt marker is set. They only stay at a logout while they may be the only key.

It calls the SDK's `recover`, which checks the key against the homeserver, imports the account's secrets and so confirms the device. It never calls `recoverAndFixBackup`, which can replace a key backup, and it writes, replaces or removes no Keychain entry. The code is not logged.

| | What the user sees |
|---|---|
| It worked | The page loads for a moment and the app goes on |
| Wrong or outdated code, a homeserver that can't be reached, or no result in 30 seconds | The page says that the saved code didn't work and offers "Try the saved code again", next to the usual ways |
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

## Checks before shipping

- Build the complete app with Xcode and exercise the fresh-account first-device path. Check whether SDK verification/backup states settle in time and whether the banner clears only when storage is confirmed.
- Interrupt after the remote setup but before the Keychain save. Relaunch the app with the original signed-in session and verify the existing key is reused. A normal launch has no permission to generate a new recovery credential.
- Confirm healthy and failing Keychain cases on iOS, not just mocked persistence or local reads. On a verified iPhone, also after a new sign-in, open the Recovery code page, tap “Show Witly recovery code,” authenticate and check the app shows no code offline, and has no row for an outdated one, and verify the code disappears when leaving the screen, backgrounding the app, or after 30 seconds.
- Log out and sign in again without typing the code, and read the older encrypted messages. Repeat without a saved code, and offline: the page has to offer a way on.
- Change the recovery key, log out and sign in again: the older messages can be read with nothing typed. The same after typing a key once. A wrong key leaves the saved code as it is.
- Close the app right after the page confirmed the device, before the backup key arrived. Open it again: within half a minute the older messages can be read.
- Confirm subsequent devices cannot generate or replace a code by themselves. Verifying iCloud sync and restoring historical chats on a second device are separate tests.
