-- Share links: https://<this server>/s/<code> for a listing or a profile
-- (controllers/share.controller.ts). The code is random, so a link cannot be
-- guessed from another or counted, unlike a /listing/6 that gives away 1 to 5.
-- One code per listing or profile, made the first time it is shared and the
-- same ever after, so every share of it is the same link.
--
-- No foreign key: a code points at a listing or a profile. A removed listing
-- or a deleted account keeps its row, and its link then says it is gone.
BEGIN;

CREATE TABLE IF NOT EXISTS share_links (
    code        varchar(16) PRIMARY KEY,
    target_type varchar(10) NOT NULL CHECK (target_type IN ('listing', 'profile')),
    target_id   integer     NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now(),
    UNIQUE (target_type, target_id)
);

-- Only this backend reads it; with no policy, Supabase's own REST API gets
-- nothing.
ALTER TABLE share_links ENABLE ROW LEVEL SECURITY;

COMMIT;
