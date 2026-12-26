# App Store steps

Complete `desktop/developer/RELEASE.md` first.

## 1. Publish the web pages

The store needs a support page and a privacy policy. They are in the folder `docs/` of the repo.

1. Open **Settings**, and then **Pages**, in the GitHub repo.
2. Select **Deploy from a branch**, the branch `main`, and the folder `/docs`.
3. Make sure that <https://vucetica.github.io/loose-threads/privacy.html> opens.

## 2. Make the app record

Open [App Store Connect](https://appstoreconnect.apple.com/apps), click **+**, and select **New App**.

| Field | Value |
| --- | --- |
| Platform | macOS |
| Name | Loose Threads |
| Primary language | English (U.S.) |
| Bundle ID | `us.vucetic.loosethreads` |
| SKU | `loosethreads-macos` |
| User access | Full Access |

App Store Connect shows immediately if a different developer has the name. In that case, use `Loose Threads: Needle Arcade`.

## 3. Fill in the store page

1. Copy the text from `metadata.md`.
2. Upload the images from `desktop/distribution/screenshots/`.
3. Set the price to free, or select a price.
4. Answer the age rating questions. The game contains no violence, no gambling, and no web access.
5. In **App Privacy**, select **Data Not Collected**.
6. Copy the text from `review-notes.md` to the notes for the reviewer.

## 4. Submit the build

1. Push the release tag. `CLAUDE.md` contains the steps.
2. Wait until App Store Connect shows the build.
3. Select the build, and then click **Submit for Review**.
