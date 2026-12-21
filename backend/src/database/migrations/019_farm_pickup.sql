-- Pickup at the seller's farm, a third way for produce to change hands
-- beside a bagsakan center ('meetup') and a courier ('courier').
--
--   * delivery_method 'farm' on orders, negotiations and negotiation_offers:
--     the buyer collects the produce at the seller's farm. Only a farm an
--     admin verified, with a pin, can take it (checked when the offer is
--     made, accepted and ordered).
--   * products.allows_farm_pickup: the seller offers farm pickup on this
--     listing. False by default. Never the only method: a listing still
--     needs bagsakan pickup or courier delivery (products_deal_method_check),
--     so it can still be sold while the farm waits for a new check.
--   * orders.pickup_address / pickup_landmark / pickup_latitude /
--     pickup_longitude: the farm as it was when the order was made, so the
--     order keeps its pickup place if the farm moves later. Only farm orders
--     have them, and only the buyer and the seller of the order see them.
--     Deleting the seller's account clears them (anonymize_user, as in 009
--     plus that one UPDATE).
BEGIN;

-- The method CHECKs were written inline, so their names were chosen by
-- Postgres; find them by what they check.
DO $$
DECLARE
    r record;
BEGIN
    FOR r IN
        SELECT c.conrelid::regclass AS table_name, c.conname
        FROM pg_constraint c
        WHERE c.contype = 'c'
          AND c.conrelid IN ('orders'::regclass, 'negotiations'::regclass, 'negotiation_offers'::regclass)
          AND pg_get_constraintdef(c.oid) LIKE '%delivery_method%'
    LOOP
        EXECUTE format('ALTER TABLE %s DROP CONSTRAINT %I', r.table_name, r.conname);
    END LOOP;
END $$;

ALTER TABLE orders ADD CONSTRAINT orders_delivery_method_check
    CHECK (delivery_method IN ('courier', 'meetup', 'farm'));
ALTER TABLE negotiations ADD CONSTRAINT negotiations_delivery_method_check
    CHECK (delivery_method IS NULL OR delivery_method IN ('courier', 'meetup', 'farm'));
ALTER TABLE negotiation_offers ADD CONSTRAINT negotiation_offers_delivery_method_check
    CHECK (delivery_method IS NULL OR delivery_method IN ('courier', 'meetup', 'farm'));

ALTER TABLE products
    ADD COLUMN IF NOT EXISTS allows_farm_pickup boolean NOT NULL DEFAULT false;

ALTER TABLE orders
    ADD COLUMN IF NOT EXISTS pickup_address   varchar(400),
    ADD COLUMN IF NOT EXISTS pickup_landmark  varchar(255),
    ADD COLUMN IF NOT EXISTS pickup_latitude  double precision,
    ADD COLUMN IF NOT EXISTS pickup_longitude double precision;

CREATE OR REPLACE FUNCTION anonymize_user(p_user_id integer)
RETURNS void AS $$
DECLARE
    v_address_ids integer[];
BEGIN
    -- Capture before the UPDATE below clears preferred_address_id
    SELECT array_agg(DISTINCT a.address_id) INTO v_address_ids
    FROM (
        SELECT preferred_address_id AS address_id FROM users WHERE user_id = p_user_id
        UNION SELECT address_id FROM user_addresses  WHERE user_id = p_user_id
        UNION SELECT address_id FROM farmer_profiles WHERE farmer_id = p_user_id
    ) a
    WHERE a.address_id IS NOT NULL;

    UPDATE users
    SET first_name           = 'Deleted',
        last_name            = 'User',
        email                = 'deleted_' || user_id || '@invalid.local',
        password_hash        = '',
        google_sub           = NULL,
        contact_number       = '',
        location             = NULL,
        business_name        = NULL,
        business_type        = NULL,
        profile_privacy      = '{"public_profile":false,"show_bio":false,"show_contact_number":false,"show_location":false}'::jsonb,
        bio                  = '',
        profile_photo_key    = NULL,
        preferred_address_id = NULL,
        is_verified          = FALSE,
        deleted_at           = now()
    WHERE user_id = p_user_id
      AND deleted_at IS NULL;

    -- Personal-only data that nobody else depends on
    DELETE FROM user_addresses  WHERE user_id = p_user_id;
    DELETE FROM farmer_profiles WHERE farmer_id = p_user_id;
    DELETE FROM saved_listings  WHERE user_id = p_user_id;
    DELETE FROM notifications   WHERE recipient_id = p_user_id;
    DELETE FROM user_follows    WHERE follower_id = p_user_id OR followee_id = p_user_id;

    -- Where their farm was, kept on their farm pickup orders
    UPDATE orders
    SET pickup_address = NULL, pickup_landmark = NULL, pickup_latitude = NULL, pickup_longitude = NULL
    WHERE seller_id = p_user_id
      AND (pickup_address IS NOT NULL OR pickup_landmark IS NOT NULL OR pickup_latitude IS NOT NULL);

    -- Drop the now-unlinked addresses unless something else still uses them
    DELETE FROM addresses ad
    WHERE ad.address_id = ANY (v_address_ids)
      AND NOT EXISTS (SELECT 1 FROM users            u WHERE u.preferred_address_id = ad.address_id)
      AND NOT EXISTS (SELECT 1 FROM user_addresses  ua WHERE ua.address_id = ad.address_id)
      AND NOT EXISTS (SELECT 1 FROM farmer_profiles fp WHERE fp.address_id = ad.address_id)
      AND NOT EXISTS (SELECT 1 FROM bagsakan_centers bc WHERE bc.address_id = ad.address_id);

    -- Stop selling; existing orders are unaffected
    UPDATE products SET status = 'delisted'
    WHERE seller_id = p_user_id AND status <> 'delisted';
END;
$$ LANGUAGE plpgsql;

COMMIT;
