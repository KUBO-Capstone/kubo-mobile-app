-- Revoking sign-in tokens before they expire (services/session.service.ts).
--   * users.token_version: every token carries the version it was issued
--     under, and only tokens with the current one are accepted. Changing
--     the password raises it, which signs out every device; the device that
--     made the change gets a new token in the response.
--   * Tokens issued before this column existed carry no version and count
--     as 0, so nobody is signed out by the migration itself.
BEGIN;

ALTER TABLE users ADD COLUMN IF NOT EXISTS token_version integer NOT NULL DEFAULT 0;

COMMIT;
