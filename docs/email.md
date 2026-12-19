# Email (Forgot password)

"Forgot password?" on the login page emails a 6-digit code. The backend sends
it through [Brevo](https://www.brevo.com) over HTTPS, because many hosts close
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
   the app then says password reset is not available.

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
