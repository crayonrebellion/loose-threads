# Release setup

You do this setup one time. `CLAUDE.md` contains the steps for each release.

GitHub needs your certificate and your key from Apple to sign the Mac app. Both belong to the Apple team `8594MRU6A8`, so all your apps can use them. GitHub does not show a stored secret, so you must store each value again in this repo.

## 1. Export the certificate

1. Open Keychain Access and select **login**, and then **My Certificates**.
2. Export `Developer ID Application: Aleksandar Vucetic (8594MRU6A8)` as a `.p12` file with a password.

## 2. Find the API key

Apple uses this key to know who sends the app for the notarization. Use the `AuthKey_XXXX.p8` file that you already have. The key ID is the part of the file name after `AuthKey_`. The issuer ID is on the page [App Store Connect API](https://appstoreconnect.apple.com/access/integrations/api).

Apple lets you download a key only one time. If you do not have the file, make a new key with the role **App Manager**.

## 3. Store the secrets

```bash
./scripts/set-secrets.sh
```

The script asks for each file and password. It checks each value before it stores it. It uses the account `vucetica`. Delete the `.p12` file after that.

| Name | Content |
| --- | --- |
| `TEAM_ID` (variable) | `8594MRU6A8` |
| `KEYCHAIN_PASSWORD` | A random value for the temporary keychain in CI |
| `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_BASE64` | The API key |
| `DEVID_CERT_BASE64`, `DEVID_CERT_PASSWORD` | Developer ID Application certificate |

## Windows and Linux

The workflow makes these programs without a secret. The Windows program has no signature, so Windows shows a warning at the first start. A certificate for Windows programs costs money each year.

## Date when the certificate ends

The Developer ID Application certificate ends on 2027-02-01. Make a new certificate before this date, export it, and run the script again. Press Return for each value that did not change.

## Problems

| Message | Solution |
| --- | --- |
| `The tag is vX, but Cargo.toml has the version Y` | Delete the tag, correct the version in a pull request, and tag the new merge commit. |
| `No signing certificate found` | The certificate is not correct or its date is past. Export it again and run the script. |
| `the program imports private functions` | A new version of a library uses a private function of macOS. Look at the end of `crates/app/src/mac.rs` for the solution. |
| Notarization has the status `Invalid` | Run `xcrun notarytool log <id>` with the API key to see the reason. |
