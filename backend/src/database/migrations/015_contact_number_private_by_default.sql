-- Contact numbers are private unless the owner shows them
-- (utils/profile-visibility.ts, Account Settings > Privacy).
--   * New accounts start with show_contact_number false. The rest stays
--     visible: bio, town, follower lists. Others only ever see the town of
--     an address, never the street, barangay, ZIP code or map point; the
--     API decides that, not a setting.
--   * Existing accounts whose settings are still exactly the old default
--     never chose to show their number, so it is hidden too. Any other
--     value was saved by its owner (even a partial save) and is kept.
--   * The updated rows get every key, so running this again changes nothing.
BEGIN;

ALTER TABLE users ALTER COLUMN profile_privacy SET DEFAULT
    '{"public_profile":true,"show_bio":true,"show_contact_number":false,"show_location":true,"show_follow_lists":true}'::jsonb;

UPDATE users
SET profile_privacy = profile_privacy || '{"show_contact_number":false,"show_follow_lists":true}'::jsonb
WHERE deleted_at IS NULL
  AND profile_privacy = '{"public_profile":true,"show_bio":true,"show_contact_number":true,"show_location":true}'::jsonb;

COMMIT;
