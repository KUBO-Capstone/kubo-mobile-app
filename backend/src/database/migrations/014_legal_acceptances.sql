-- Proof of agreement to the Terms of Service and Privacy Policy
-- (backend/legal, src/legal/legal-documents.ts).
--   * One row each time a user accepts a version: at sign-up (email or
--     Google) or when asked again after the documents change. Rows are never
--     updated or deleted while the account exists, so they show who agreed
--     to what, and when.
--   * version is backend/legal/legal.json's "version". A user whose newest
--     row is older than the current version is asked to accept again.
--   * Accounts from before this table have no row, so they are asked once.
--   * anonymize_user() leaves the rows: they name no one once the account is
--     anonymized, and record what the account had agreed to.
BEGIN;

CREATE TABLE IF NOT EXISTS legal_acceptances (
    acceptance_id  integer      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id        integer      NOT NULL REFERENCES users (user_id) ON DELETE CASCADE,
    version        varchar(32)  NOT NULL,
    context        varchar(20)  NOT NULL CHECK (context IN ('sign_up', 'google_sign_up', 'update')),
    accepted_at    timestamptz  NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_legal_acceptances_user ON legal_acceptances (user_id, accepted_at DESC);

COMMIT;
