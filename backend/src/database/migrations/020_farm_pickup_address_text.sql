-- orders.pickup_address (migration 019) was varchar(400), but the farm's
-- address it copies can be longer: street_details (255), barangay,
-- city_municipality and province (100 each) and the ', ' between them come
-- to 561 characters, and a longer one would make the farm order fail.
BEGIN;

ALTER TABLE orders ALTER COLUMN pickup_address TYPE text;

COMMIT;
