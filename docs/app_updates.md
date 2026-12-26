# App updates (Android)

The app checks the server for a newer APK. When one is out, it shows a
popup: **Update** downloads it inside the app with a progress bar, then
opens Android's installer. **Account Settings > App Version** shows the
installed version and whether it is the latest, with an **Update** button
when it is not.

Android always asks the person to confirm the install. The first time, it
also asks them to allow installs from Kubo (a switch in Settings), then
goes back to the installer. The app updates in place: same data, still
signed in.

The check runs when the app opens, and again on returning to it once the
last check is 6 hours old. **Later** hides the popup for that version for
a day; Account Settings still offers it.

iPhone has none of this: updates there come from the App Store or
TestFlight. Account Settings only shows the version.

## Releasing an update

### 1. Raise the version

In `frontend/pubspec.yaml`, raise both parts of `version`, for example
`1.0.1+2` to `1.0.2+3`. The number after `+` (the build) is what phones
compare, so it must go up by at least 1 for every APK you send. It cannot
go back down.

### 2. Build it, on the computer with the signing key

    cd frontend
    flutter build apk --release --dart-define-from-file=dart_defines.json

The APK is `frontend/build/app/outputs/flutter-apk/app-release.apk`.

"Cannot sign a release of Kubo" means this computer is not set up with the
key: see "The signing key" below.

### 3. Upload it to S3

In the bucket the server uses for photos (`S3_BUCKET`), in a folder named
`app`, named after the version: `app/kubo-1.0.2-3.apk`. Leave it private;
the server hands out links that work for an hour.

AWS console: S3 > the bucket > `app/` > **Upload**. Or with the AWS CLI:

    aws s3 cp build/app/outputs/flutter-apk/app-release.apk s3://<bucket>/app/kubo-1.0.2-3.apk

### 4. Tell the server (Render, Environment)

| Key | Value |
| --- | --- |
| `APP_LATEST_VERSION` | The version from step 1, exactly: `1.0.2+3` |
| `APP_APK_KEY` | Where it is in the bucket: `app/kubo-1.0.2-3.apk` |
| `APP_RELEASE_NOTES` | Optional: a line or two on what changed, shown in the popup. |
| `APP_MINIMUM_BUILD` | Optional, see "Requiring an update". Usually leave it. |

Saving restarts the server. If the log says `APP_LATEST_VERSION must look
like…` or `APP_APK_KEY must be…`, fix that setting; until then the app
offers no update.

### 5. Check it

- `https://kubo-mobile-app.onrender.com/api/app/version` shows the new
  version and build.
- `https://kubo-mobile-app.onrender.com/app/download` on a phone downloads
  `kubo.apk`.
- On a phone with the older version: close Kubo fully and open it. The popup
  shows. Tap **Update** and follow it through.

Old APKs in `app/` can be deleted once nobody needs them.

## The signing key

Every release is signed with Kubo's own key. Android installs an update only
over an app signed with the **same** key: if the key or its password is lost,
no future APK installs over the app people have, and everyone has to
uninstall first. Neither is in git, and neither should ever be.

`flutter run` and debug builds use each computer's debug key and need none of
this. A phone cannot have both: uninstall Kubo when switching between a debug
build and a release.

### Making the key (once)

In PowerShell. If `keytool` is not found, use its full path, for example
`& "C:\Program Files\Java\jdk-22\bin\keytool.exe"` in its place.

    mkdir "$env:USERPROFILE\kubo-keys"
    keytool -genkeypair -v -keystore "$env:USERPROFILE\kubo-keys\kubo-release.jks" -storetype PKCS12 -alias kubo -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Kubo, C=PH"

It asks for a password twice and shows nothing while you type. Use at least
16 letters and numbers, no symbols: some do not survive in the file below.
Never make a second key once people have the app.

Keep the `.jks` file and its password in two places besides this computer,
for example a password manager and a USB drive, and let one more person on
the team know where they are.

### Setting up a computer to build releases

Create `frontend/android/key.properties` (git ignores it). Write the path with
`/`, not `\`:

    storeFile=C:/Users/<you>/kubo-keys/kubo-release.jks
    storePassword=<the password>
    keyAlias=kubo
    keyPassword=<the same password>

### Telling Google and the server about the key

    keytool -list -v -keystore "$env:USERPROFILE\kubo-keys\kubo-release.jks" -alias kubo

- **SHA1**: add an Android OAuth client for it (docs/google_sign_in.md, §2), or
  Google sign-in fails in the release.
- **SHA256**: add it to `ANDROID_CERT_SHA256` on Render (docs/share_links.md,
  step 3), or share links open the browser instead of the app.

### Checking what an APK was signed with

    & "$env:LOCALAPPDATA\Android\Sdk\build-tools\36.0.0\apksigner.bat" verify --print-certs build\app\outputs\flutter-apk\app-release.apk

It should say `CN=Kubo`, not `CN=Android Debug`.

## Requiring an update

After a change that older apps cannot work with (the server stopped
answering something they ask for), set `APP_MINIMUM_BUILD` to the first
build that works. Phones below it get a popup without **Later** that covers
every screen until they update: Back, a tapped notification or share link,
and logging out all happen underneath it. It is never above the latest
build.

## Setting it up (once)

1. **S3 access.** The server's AWS key needs to read `app/`: add the second
   statement in docs/media_storage.md ("IAM permissions for the app") to its
   policy. Without it, downloads fail with "could not be downloaded (403)".
2. **The Get the app button** on share pages (docs/share_links.md): set
   `APP_DOWNLOAD_URL` to `https://kubo-mobile-app.onrender.com/app/download`,
   so it always gives the latest APK instead of a Google Drive file.
3. **Phones on version 1.0.0 (build 1)** do not have the updater. Send them
   the first APK that has it (1.0.1+2) by hand, as before. From then on,
   updates reach them through the app.

## When something goes wrong

| What people see | Why | What to do |
| --- | --- | --- |
| No popup | The server was asleep or slow, so the check failed. | Nothing: it checks again on the next open, or tap App Version in Account Settings. |
| "The update could not be downloaded (403)" | The server cannot read `app/`, or `APP_APK_KEY` names a file that is not there. | Setup step 1, and check the key. |
| "The downloaded file is not the right Kubo update" | The uploaded APK is another app, or its build is lower than `APP_LATEST_VERSION` says. | Upload the right APK, or fix `APP_LATEST_VERSION`. |
| Android says "App not installed" | The installed app was signed with another key: a debug build, or version 1.0.2 and older. | Uninstall Kubo once, then install the latest from `/app/download`. The account is on the server; unfinished listing drafts are lost. |

## Where the code is

- Server: `backend/src/config/app-release.ts` (the settings),
  `backend/src/controllers/app-version.controller.ts`
  (`GET /api/app/version`, `GET /app/download`).
- App: `frontend/lib/shared/data/app_updates.dart` (check, download,
  install), `frontend/lib/features/app_update/widgets/` (the popup and the
  Account Settings line), and `MainActivity.kt` and `UpdateFileProvider.kt`
  in `frontend/android/app/src/main/kotlin/com/kubo/app/` (checks the APK
  and opens the installer).
- Tests: `backend/tests/app-version.test.ts`,
  `frontend/test/app_updates_test.dart`.
