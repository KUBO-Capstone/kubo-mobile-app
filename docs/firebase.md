# Firebase (crash reports and push notifications)

One Firebase project does both:

- **Crashlytics** collects crashes and errors from the app.
- **Cloud Messaging** shows messages, offers and orders while the app is closed.

Both are off until the files below are in place. The app builds and runs
without them.

## 1. Create the project

1. [console.firebase.google.com](https://console.firebase.google.com) → **Add
   project**. To keep one project, pick the Google Cloud project already used
   for Sign in with Google. Google Analytics is not needed: turn it off.
2. **Add app → Android.** Package name: `com.kubo.app` (the
   `applicationId` in `frontend/android/app/build.gradle.kts`). If that name
   ever changes, add the app again. The SHA-1 field can stay empty: neither
   push nor crash reports need it.
3. Download `google-services.json` and put it at
   `frontend/android/app/google-services.json`. It holds no secrets, so it can
   be committed. Everyone who builds the app needs it.

## 2. Crash reports

1. In the console: **Crashlytics → Enable**.
2. Build a release and install it. Debug builds do not send reports.
3. To see one arrive, build once with a test crash:

   ```
   flutter run --release --dart-define=KUBO_TEST_CRASH=true
   ```

   That build crashes a few seconds after opening. Open it again, so it can
   send the report, and look in the console after a few minutes.

## 3. Push notifications

1. **Project settings → Cloud Messaging**: check that *Firebase Cloud
   Messaging API (V1)* is enabled.
2. **Project settings → Service accounts → Generate new private key.** This
   file is a secret: never commit it, never put it in the app.
3. Set its contents as `FIREBASE_SERVICE_ACCOUNT` on every server that runs
   the backend. Base64 avoids trouble with quotes and line breaks:

   ```
   node -e "console.log(require('fs').readFileSync(process.argv[1]).toString('base64'))" key.json
   ```

4. Restart the backend. It warns at startup while this is missing.

To test: sign in on a phone, allow notifications, close the app, and send that
account a chat message from another one.

## How it works

- After sign-in the app asks for permission, then sends the phone's token to
  `POST /api/notifications/devices`. Signing out removes it. Changing or
  resetting the password stops pushes to every other phone.
- `NotificationModel.create` pushes each notification the app would show.
  Tapping it opens the chat, offer or order.
- While the app is open it shows its own banner instead.

## iPhone

Not set up. Push on iOS needs a paid Apple Developer account, an APNs key
uploaded to Firebase, `GoogleService-Info.plist`, and a Mac to build on.
