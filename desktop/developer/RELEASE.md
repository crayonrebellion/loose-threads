# Release setup

You do this setup one time. `CLAUDE.md` contains the steps for each release.

## What you can use again from Screen Snipe

The certificates and the API key belong to the Apple team `8594MRU6A8`, so both apps can use them. GitHub does not show a stored secret, so you must store each value again in this repo.

| Item | New for this game? |
| --- | --- |
| Developer ID Application certificate | No |
| Apple Distribution certificate | No |
| 3rd Party Mac Developer Installer certificate | No |
| App Store Connect API key | No, if you still have the `.p8` file |
| App ID `us.vucetic.loosethreads` | Yes |
| Mac App Store profile | Yes |
| App record in App Store Connect | Yes |

## 1. Make the App ID

1. Open [Identifiers](https://developer.apple.com/account/resources/identifiers/list) and click **+**.
2. Select **App IDs**, and then **App**.
3. Write the description `Loose Threads` and the explicit bundle ID `us.vucetic.loosethreads`.
4. Do not select a capability. Click **Register**.

## 2. Make the profile

1. Open [Profiles](https://developer.apple.com/account/resources/profiles/list) and click **+**.
2. Select **Mac App Store Connect** in the Distribution group.
3. Select the App ID `us.vucetic.loosethreads` and the **Apple Distribution** certificate.
4. Give it the name `Loose Threads App Store`, and then download it.

The Developer ID build needs no profile, because the game uses no special capability.

## 3. Export the certificates

1. Open Keychain Access and select **login**, and then **My Certificates**.
2. Export each of these certificates as a `.p12` file with a password:
   - `Developer ID Application: Aleksandar Vucetic (8594MRU6A8)`
   - `Apple Distribution: Aleksandar Vucetic (8594MRU6A8)`
   - `3rd Party Mac Developer Installer: Aleksandar Vucetic (8594MRU6A8)`

## 4. Find the API key

Use the `AuthKey_XXXX.p8` file from Screen Snipe. The key ID is the part of the file name after `AuthKey_`. The issuer ID is on the page [App Store Connect API](https://appstoreconnect.apple.com/access/integrations/api).

Apple lets you download a key only one time. If you do not have the file, make a new key with the role **App Manager**.

## 5. Store the secrets

```bash
./desktop/scripts/set-secrets.sh
```

The script asks for each file and password. It checks each value before it stores it. It uses the account `vucetica`. Delete the `.p12` files after that.

| Name | Content |
| --- | --- |
| `TEAM_ID` (variable) | `8594MRU6A8` |
| `KEYCHAIN_PASSWORD` | A random value for the temporary keychain in CI |
| `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_BASE64` | The App Store Connect API key |
| `DEVID_CERT_BASE64`, `DEVID_CERT_PASSWORD` | Developer ID Application certificate |
| `DIST_CERT_BASE64`, `DIST_CERT_PASSWORD` | Apple Distribution certificate |
| `INSTALLER_CERT_BASE64`, `INSTALLER_CERT_PASSWORD` | 3rd Party Mac Developer Installer certificate |
| `PROVISIONING_PROFILE_BASE64` | Mac App Store profile |

## Windows and Linux

The workflow makes these programs without a secret. The Windows program has no signature, so Windows shows a warning at the first start. A certificate for Windows programs costs money each year.

## Dates when the certificates end

| Certificate | End date |
| --- | --- |
| Developer ID Application | 2027-02-01 |
| Apple Distribution | 2027-07-23 |
| 3rd Party Mac Developer Installer | 2027-07-23 |

Make a new certificate before the end date, export it, and run the script again. Press Return for each value that did not change. A new Apple Distribution certificate also needs a new profile.

## Problems

| Message | Solution |
| --- | --- |
| `The tag is vX, but Cargo.toml has the version Y` | Delete the tag, correct the version in a pull request, and tag the new merge commit. |
| `No signing certificate found` | The certificate is not correct or its date is past. Export it again and run the script. |
| `Provisioning profile doesn't include signing certificate` | Make the profile again with the present Apple Distribution certificate. |
| `No suitable application records were found` | Make the app record in App Store Connect first. |
| `The bundle version must be higher` | Start the workflow again as a new run, so that the build number increases. |
| `the program imports private functions` | A new version of a library uses a private function of macOS. Look at the end of `app/src/mac.rs` for the solution. |
| Notarization has the status `Invalid` | Run `xcrun notarytool log <id>` with the API key to see the reason. |
