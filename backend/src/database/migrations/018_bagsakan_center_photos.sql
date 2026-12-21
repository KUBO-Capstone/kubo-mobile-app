-- A photo of each bagsakan center, so buyers can recognise the place on the
-- map's center cards and its pin.
--
--   * bagsakan_centers.photo_key: the S3 object key, bagsakan/<uuid>.webp,
--     like users.profile_photo_key. NULL: no photo yet, and the app shows an
--     icon. Set and cleared by the admin panel (kubo-admin), which uploads
--     the photo itself; the backend only reads it (BagsakanModel), and its
--     JSON responses swap the stored link for one the app can load.
BEGIN;

ALTER TABLE bagsakan_centers ADD COLUMN IF NOT EXISTS photo_key varchar(255);

COMMIT;
