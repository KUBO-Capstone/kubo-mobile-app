# Email (Forgot password and sign-up)

"Forgot password?" on the login page emails a 6-digit code, and so does signing
up with an email once `SIGNUP_EMAIL_CODE` is on. The backend sends
them through [Brevo](https://www.brevo.com) over HTTPS, because many hosts close
the ports normal email (SMTP) needs. Brevo's free plan covers testing, and it
lets you verify a single address, so no domain is needed.

## Setup

1. Make a Brevo account.
2. **Senders, Domains & Dedicated IPs → Senders → Add a sender.** Use an
   address you can open, and confirm the code Brevo sends to it.
3. **SMTP & API → API Keys → Generate a new API key.** Use an API key, not an
   SMTP key.
4. Set both on every server that runs the backend (`backend/.env`, and the
   host's environment settings):

   ```
   BREVO_API_KEY=...
   MAIL_FROM=the address you verified
   ```

5. Restart the backend. It warns at startup while either one is missing, and
   the app then says password reset is not available. Signing up with an email
   does not work either while `SIGNUP_EMAIL_CODE` is on.

Emails sent from a free address such as `@gmail.com` often land in Spam. A
domain of your own, verified in Brevo, fixes that. The app already tells
people to check Spam.

On your own machine you can skip all this: `MAIL_LOG_ONLY=true` prints the
email, code included, to the server's log instead of sending it. Never set it
on a hosted server.

## How it works

- `POST /api/auth/password-reset` `{ email, language }` answers the same
  whether or not the email has an account.
- `POST /api/auth/password-reset/verify` `{ email, code }` checks the code
  before the app asks for the new password. A wrong code uses up a try; a
  right one stays live for the next step.
- `POST /api/auth/password-reset/confirm` `{ email, code, new_password }` sets
  the password, signs every other device out, and answers like login.
- A code lasts 15 minutes and takes 5 tries. A new code replaces the old one.
  An email can ask for 3 codes an hour (`RATE_LIMIT_RESET_PER_ACCOUNT`).
- An account made with Google can use it too, to get a password.

## Codes at sign-up

With `SIGNUP_EMAIL_CODE=true` on the server, an account made with an email needs
a code sent to that address first. Google sign-up never does: Google has checked
the email. Accounts from before are not asked.

**Turn it on only once everyone has app 1.0.4 or newer.** Older apps have no page
for the code; they are told to update or continue with Google. **If emails stop
arriving, turn it off** (`false`, then Save and deploy): sign-up works without a
code again, with no new APK.

- The app sends the sign-up form to `POST /api/auth/register` with an empty
  `email_code`. The server checks the form, emails a code and answers 403 with
  `code: "email_code_required"`. The app shows the code page and sends the same
  form again with the code. Only then is the account made.
- A code lasts 15 minutes and takes 5 wrong tries. A new one replaces it.
- An address gets 3 codes an hour (`RATE_LIMIT_SIGNUP_CODES_PER_EMAIL`) and a
  network 40 (`RATE_LIMIT_SIGNUP_CODES_PER_IP`). For more than about 30 people
  signing up on one Wi-Fi within an hour, raise that one and
  `RATE_LIMIT_REGISTER_PER_IP`. Brevo's free plan sends 300 emails a day in all.
- Codes are kept in the server's memory, not the database. After a restart or
  deploy, people waiting with a code have to ask for a new one.

Code: `backend/src/services/signup-code.service.ts` and
`frontend/lib/features/login/screens/verify_email_page.dart`.
