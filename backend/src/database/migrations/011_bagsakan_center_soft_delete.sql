-- Soft delete for bagsakan centers, the same idea as users.deleted_at.
--   * A center is never DELETEd: orders and offers point at it with
--     ON DELETE RESTRICT, and old orders must keep showing where the drop-off
--     was. Setting deleted_at hides it instead.
--   * BagsakanModel.findAll / findById skip hidden centers, so they leave the
--     picker, the Explore map, seller and listing choices, and can't be
--     picked for a new offer or order. Joins that show past deals are not
--     filtered.
--   * Set by the admin panel (kubo-admin), which also removes the center from
--     seller_bagsakan_centers / product_bagsakan_centers and refuses while
--     open offers or orders still use it.
BEGIN;

ALTER TABLE bagsakan_centers ADD COLUMN IF NOT EXISTS deleted_at timestamptz;

COMMIT;
