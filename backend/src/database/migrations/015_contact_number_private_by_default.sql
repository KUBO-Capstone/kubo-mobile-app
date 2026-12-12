-- Contact numbers are private unless the owner shows them
-- (utils/profile-visibility.ts, Account Settings > Privacy).
--   * New accounts start with show_contact_number false. The rest stays
--     visible: bio, town, follower lists. Others only ever see the town of
--     an address, never the street, barangay, ZIP code or map point; the
--     API decides that, not a setting.
--   * Existing accounts that never saved their privacy settings (their row
--     still has the old four-key default, without show_follow_lists) had
--     their number shown by default, not by choice, so it is hidden too.
--     Accounts that did save them keep what they chose.
--   * The updated rows get every key, so running this again changes nothing.
BEGIN;

ALTER TABLE users ALTER COLUMN profile_privacy SET DEFAULT
    '{"public_profile":true,"show_bio":true,"show_contact_number":false,"show_location":true,"show_follow_lists":true}'::jsonb;

UPDATE users
SET profile_privacy = profile_privacy || '{"show_contact_number":false,"show_follow_lists":true}'::jsonb
WHERE deleted_at IS NULL
  AND NOT (profile_privacy ? 'show_follow_lists');

COMMIT;
