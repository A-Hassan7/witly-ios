# Witly first-device recovery

Witly attempts encrypted backup and recovery setup only on the device that owns the AGChat first-install claim and is genuinely verified by Matrix. Signing in does not grant trust. The backend never receives the recovery passphrase.

## Initial setup and interruption

1. First persist the Matrix session and confirm it can be read back for the same device. Confirm the SDK reports disabled recovery and Matrix returns a live, authenticated `M_NOT_FOUND` for the secret-storage default key. Fail closed on all other responses.
2. Stage a random passphrase in device-only Keychain, claim a durable one-attempt marker, then set a durable storage-pending warning before calling the SDK's initial setup. Keep the marker even after success.
3. Store that same passphrase in synchronizable Keychain only after the verified device reports enabled recovery and backup. Compare the value read back before clearing the warning. Local read-back does not prove iCloud sync or that another device can recover chats. The recovery code stays after a logout, and is removed when the account is deleted. The staged passphrase goes at a logout only if the same value is saved as the recovery code, or if it was never used (`WitlySignOutCleanup`).
4. On re-entry with the same verified claimed device, existing attempt and pending markers, and a remote default key, the SDK may try to open the existing secret store with the staged passphrase. It must not re-enable setup, reset a key, fix a backup, or replace a conflicting Keychain value. If there is no remote key or the passphrase cannot open it, leave the warning.

The recovery credential is the staged high-entropy passphrase in both the initial and reconciliation paths. The SDK's returned export key is not persisted as a second app credential.

## The next sign-in

Every sign-in gets a new device ID, and an unconfirmed device can't read older encrypted messages. When the page "Confirm your digital identity" opens and the account has recovery set up, `WitlySavedRecoveryCode` tries what this phone holds for exactly this user ID and homeserver, in this order:

1. the recovery code;
2. staged passphrases of earlier devices, the newest first, if their attempt marker is set. They only stay at a logout while they may be the only key.

It calls the SDK's `recover`, which checks the key against the homeserver, imports the account's secrets and so confirms the device. It never calls `recoverAndFixBackup`, which can replace a key backup, and it writes, replaces or removes no Keychain entry. The code is not shown or logged.

| | What the user sees |
|---|---|
| It worked | The page loads for a moment and the app goes on |
| Wrong or outdated code, a homeserver that can't be reached, or no result in 30 seconds | The page says that the saved code didn't work and offers "Try the saved code again", next to the usual ways |
| No saved code, or it can't be read | The page as in Element |

The recovery code syncs through iCloud Keychain, so this also confirms another iPhone of the user that has it. A code replaced elsewhere stays as it is: the store never overwrites one.

"Show Witly recovery code" still only appears on the device that set recovery up, not after a new sign-in.

## Checks before shipping

- Build the complete app with Xcode and exercise the fresh-account first-device path. Check whether SDK verification/backup states settle in time and whether the banner clears only when storage is confirmed.
- Interrupt after the remote setup but before the Keychain save. Relaunch the app with the original signed-in session and verify the existing key is reused. A normal launch has no permission to generate a new recovery credential.
- Confirm healthy and failing Keychain cases on iOS, not just mocked persistence or local reads. On the original verified iPhone, open Encryption settings, tap “Show Witly recovery code,” authenticate and check the app refuses to show an offline or outdated code, and verify the code disappears when leaving the screen, backgrounding the app, or after 30 seconds.
- Log out and sign in again without typing the code, and read the older encrypted messages. Repeat without a saved code, and offline: the page has to offer a way on.
- Confirm subsequent devices cannot generate or replace a code. Verifying iCloud sync and restoring historical chats on a second device are separate tests.
