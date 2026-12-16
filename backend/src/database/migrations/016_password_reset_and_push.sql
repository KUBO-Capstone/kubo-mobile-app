-- Forgot password, and push notifications while the app is closed.
--   * password_reset_codes: the one live reset code per account
--     (services/password-reset.service.ts). Only a keyed hash of the code is
--     kept. `attempts` counts tries at it, right or wrong.
--   * device_tokens: where to push to (services/push.service.ts). A token
--     belongs to one phone and to whoever signed in on it last. It carries
--     the session version it was registered under, so a password change,
--     which signs every device out, also stops the pushes to them.
BEGIN;

CREATE TABLE IF NOT EXISTS password_reset_codes (
    user_id    integer PRIMARY KEY REFERENCES users(user_id) ON DELETE CASCADE,
    code_hash  text NOT NULL,
    expires_at timestamptz NOT NULL,
    attempts   integer NOT NULL DEFAULT 0,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS device_tokens (
    token         text PRIMARY KEY,
    user_id       integer NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    token_version integer NOT NULL,
    platform      varchar(10) NOT NULL CHECK (platform IN ('android', 'ios')),
    language      varchar(5) NOT NULL DEFAULT 'en',
    updated_at    timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_device_tokens_user ON device_tokens (user_id);

-- Only this backend, which owns the tables, reads them; with no policy,
-- Supabase's own REST API gets nothing.
ALTER TABLE password_reset_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_tokens ENABLE ROW LEVEL SECURITY;

COMMIT;
