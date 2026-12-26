# Server error reports (Sentry)

When something fails on the server, Sentry emails us. The app's own crashes go
to Firebase Crashlytics instead ([firebase.md](firebase.md)).

Code: `backend/src/services/error-report.service.ts`, the only file that talks
to Sentry. Tests: `backend/tests/error-report.test.ts`.

## Set it up

1. Create an account at <https://sentry.io>. For the data location, choose the
   **European Union**: the Privacy Policy says so, and it cannot easily be
   changed later.
2. Create a project for **Node.js / Express** and keep the default alert, which
   emails you about new issues. Skip the code it offers: ours is already there.
3. Copy the DSN (Project settings > Client Keys). For an EU project it contains
   `.de.sentry.io`.
4. Add it on Render as `SENTRY_DSN`, then **Save and deploy**. The log then says
   "Server errors are reported to Sentry." Leave it out of your own `.env`, or
   your testing sends alerts too.

## Check that the email arrives

In PowerShell, in `backend/`:

    $env:SENTRY_DSN = "<the DSN>"
    npm run error:test
    Remove-Item Env:SENTRY_DSN

A `KuboTestError` should appear in Sentry and in your email. Its message must
read `Test error for [text], [email], #`, with no name, address or number.

## What is reported

- Requests that fail with a 500 or higher.
- Crashes, and a server that cannot start.
- Failures that people do not see an error for: a password reset email or push
  not sent, an offer or order missing from its chat, a notification not saved.

The same failure is sent once every ten minutes at most, so an outage does not
use up the month's allowance. Sentry's counts are therefore lower than the real
number; Render's log has every one. Problems with the market price service are
only logged.

Nothing is sent when the whole server is down or asleep. That needs an uptime
check.

## Personal data

Sentry's library collects headers, bodies, IP addresses and variables unless
told not to. We turn all of it off, and `cleanEvent` builds each report from a
short list of fields: the kind of error, file names and line numbers, our own
fixed description, the route (`/api/users/:id/profile`, never the real id), the
status and error code, and the message without emails, numbers, links, keys and
quoted text.

When you add a report:

- The first argument of `reportError` is a fixed sentence. Never put a name, an
  id or anything a person typed in it.
- Do not put unquoted personal data in the message of an `Error` you throw:
  `cleanMessage` cannot recognise a name.
- To send anything more, change the Privacy Policy first.
