# Security

## Report a problem

Please don't open a public issue. Use **Security → Report a vulnerability** on this repository's GitHub page. If that button isn't there, open an issue that says only "security contact needed", with no details.

Include the version or commit, what an attacker could do, and the steps. **Leave out your own health data, API keys, connector links and backups.** This is a small volunteer project, so there's no guaranteed response time and no bounty.

Only the latest commit on `main` is looked after.

## Worth knowing

- API keys are kept in the iPhone's Keychain, on this device only. On Android they're encrypted with a key from the Android Keystore.
- Backups are unencrypted zip files.
- The optional Claude connector link contains a private key. Anyone who has the link can read the last 90 days you synced. Change the key if it leaks.
- The band protocol is unofficial.
