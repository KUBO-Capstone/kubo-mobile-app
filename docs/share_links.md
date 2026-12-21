# Share links

Share on a listing or profile sends a link like

    https://kubo-mobile-app.onrender.com/s/k7Q2mX9aP3

The code is random. One code is made for each listing and each profile the
first time someone shares it, and the same code is reused after that
(table `share_links`, migration 017). The link does not contain the listing
or user id.

## What a tapped link does

| Where it is tapped | What happens |
| --- | --- |
| Android phone with Kubo installed, links verified (see below) | The app opens on the listing or profile. If nobody is signed in, or the Terms are waiting, it opens after those. |
| Android phone with Kubo installed, links not verified | Android asks whether to open the link in Kubo or the browser. The page also has an **Open in Kubo** button. |
| Android phone without Kubo, iPhone, computer | A small web page from the server: photo, name, price and place, plus **Get the app**. |
| Messenger, Facebook, Viber and similar chats | They show a preview card (title, photo, text) made from the same page. |

The page and the preview card show less than the app:

- **Listing:** crop, price, town and province, seller's name and cover photo.
- **Public profile:** name, role, and the bio, town and photo when the owner shows them.
- **Private profile:** the name only.
- **Never shown:** contact numbers, emails or addresses.

A removed listing, a deleted account or an unknown code shows "This ... is no
longer on Kubo" (404). Pages are marked `noindex`, so search engines do not
list them.

Everything else in the API needs sign-in, including `GET /api/share/:code`,
which the app uses to find out what a code opens.

## Setup

### 1. Database

Run migration 017 on the database the server uses:

    cd backend
    npm run db:migrate

### 2. Server settings (Render, Environment)

| Key | Value |
| --- | --- |
| `APP_DOWNLOAD_URL` | `https://kubo-mobile-app.onrender.com/app/download`, which gives the latest APK (docs/app_updates.md). A Google Drive link (shared as "Anyone with the link") also works. Must start with `https://`. Empty hides **Get the app**. |
| `ANDROID_CERT_SHA256` | The SHA-256 fingerprint of the key the APK is signed with (step 3). Several, comma-separated, if APKs are built on more than one computer. |
| `ANDROID_PACKAGE` | Leave unset (`com.kubo.app`). |
| `PUBLIC_BASE_URL` | Leave unset on Render. Only needed if a proxy hides the real host name. |

Check it worked by opening
`https://kubo-mobile-app.onrender.com/.well-known/assetlinks.json`. It should
list `com.kubo.app` and your fingerprint. With no fingerprint set it shows `[]`.

### 3. The signing key's fingerprint

Release builds are signed with the debug key of the computer that builds
them (`android/app/build.gradle.kts`). Each computer has its own debug key,
so links open the app straight away only for APKs built on a computer whose
fingerprint is in `ANDROID_CERT_SHA256`.

On the computer that builds the APK:

    keytool -list -v -keystore "%USERPROFILE%\.android\debug.keystore" -alias androiddebugkey -storepass android -keypass android

(`~/.android/debug.keystore` on macOS or Linux.) Copy the `SHA256:` line,
for example `AB:CD:...:EF` (32 pairs).

Or, from `frontend/android`: `gradlew signingReport`, then use the `SHA-256`
line of the `release` variant.

### 4. Build the app

The link host is part of the app (`AndroidManifest.xml`), so after this change
the APK has to be built again and installed.

The app makes its share links on the server it talks to (`API_BASE_URL`), and
opens links for the host in `kuboShareHost` (default
`kubo-mobile-app.onrender.com`). Both must name the same server. Without
`API_BASE_URL` the APK talks to the emulator's `10.0.2.2` and shares links
nobody can open.

In `frontend/dart_defines.json` (see docs/google_sign_in.md), set:

    "API_BASE_URL": "https://kubo-mobile-app.onrender.com/api"

Then build with that file:

    cd frontend
    flutter build apk --release --dart-define-from-file=dart_defines.json

To build for a different server, set `API_BASE_URL` in that file to
`https://<host>/api`, and pass the same host:

    flutter build apk --release --dart-define-from-file=dart_defines.json -P kuboShareHost=<host>

The server named there has to have steps 1 and 2 done.

Android checks `assetlinks.json` when the app is installed. If the fingerprint
was added after installing, reinstall the app, or check it under
Settings > Apps > Kubo > Open by default.

## Testing it

1. Share a listing from the app into Messenger and check the preview card.
2. On a phone with the new APK, tap the link: the listing opens in Kubo.
3. Log out, tap a link, and log in: the listing opens after sign-in.
4. On a phone without Kubo, or an iPhone, tap the link: the page shows with
   **Get the app**.
5. Remove the listing and tap the link again: it says the listing is no
   longer on Kubo.

The hosted server sleeps when idle, so the first link of the day can take a
while to load and the preview card may not appear. Tapping it again works
once the server is awake.

## Where the code is

- Server: `backend/src/controllers/share.controller.ts`,
  `backend/src/share/` (page, codes, settings) and
  `backend/src/models/share-link.model.ts`.
  Routes: `POST /api/share`, `GET /api/share/:code`, `GET /s/:code`,
  `GET /s/:code/image`, `GET /.well-known/assetlinks.json`.
- App: `frontend/lib/shared/data/share_service.dart` (makes links, reads
  codes) and `frontend/lib/features/share/share_link_router.dart` (opens a
  tapped link).
- Tests: `backend/tests/share-page.test.ts` and
  `frontend/test/share_links_test.dart`.
