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

If it cannot be delivered, the command says so and fails. Otherwise, a
`KuboTestError` should appear in Sentry and in your email. Its message must
read `Test error for [text], [email], #`, with no name, address or number.

## What is reported

- Requests that fail with a 500 or higher.
- Crashes, and a server that cannot start.
- Failures that people do not see an error for: a password reset email or push
  not sent, an offer or order missing from its chat, a notification not saved.

The same failure is sent once every ten minutes at most, so an outage does not
use up the month's allowance. "The same" means the same kind of error with the
same tags (`where`, and for a request its method, route, status and error code),
**even when the messages differ**. So one report can stand for several different
problems, and for failures from different people. This matters most for reports
that are not about a request, such as a push not sent, which have little but
`where` to tell them apart.

Sentry's counts are therefore lower than the real number. Render's log has every
failure: look there around the time of a report for ones Sentry does not show.
Problems with the market price service are only logged.

Nothing is sent when the whole server is down or asleep. That needs an uptime
check.

## Personal data

Sentry's library collects headers, bodies, IP addresses and variables unless
told not to. We turn all of it off, and `cleanEvent` builds each report from a
short list of fields: the kind of error, file names and line numbers, our own
fixed description, the route (`/api/users/:id/profile`, never the real id), the
status and error code, and a cleaned message.

`cleanMessage` replaces links, email addresses, numbers, quoted text and unbroken
runs of 24 or more letters and digits, then keeps the first 200 characters. **It
is a safety net, not a guarantee.** It cannot recognise a name, a short password
or a short key.

When you add a report:

- The first argument of `reportError` is a fixed sentence. Never put a name, an
  id or anything a person typed in it.
- Never put personal data or credentials (passwords, tokens, API keys, connection
  strings) in the message of an `Error` you throw, quoted or not. The full
  message also goes to Render's log.
- To send anything more, change the Privacy Policy first.
