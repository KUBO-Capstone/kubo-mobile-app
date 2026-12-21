import { isRowId, pool } from "#database/pg";
import { hasFarmPoint, sellerPlaceJoins } from "#models/product.model";

// Town-level points for the listing map and the buyer-seller trip estimate
// (place_coordinates in database/migrations/005). services/geocoding.service.ts
// fills the table; the listing query in product.model.ts and the trip
// estimate (homePoint, sellerPoint) read it.

/** A city or municipality as an address row names it. */
export interface Place {
    city: string;
    province: string;
    region: string;
}

export interface PlacePoint {
    latitude: number;
    longitude: number;
}

// How long a town OpenStreetMap could not find is left alone before it is
// asked for again (its map data, or the spelling in the address, may change).
const RETRY_MISSES_AFTER_DAYS = 30;

// An account's home address: the one they chose for deliveries, else their
// farm's. Joined as `a`.
const homeAddressJoins = `
    LEFT JOIN farmer_profiles fp ON fp.farmer_id = u.user_id
    JOIN addresses a ON a.address_id = COALESCE(u.preferred_address_id, fp.address_id)
`;

const toPoint = (row: { latitude?: unknown; longitude?: unknown } | undefined): PlacePoint | null => {
    if (!row || row.latitude === null || row.latitude === undefined || row.longitude === null || row.longitude === undefined) {
        return null;
    }
    const latitude = Number(row.latitude);
    const longitude = Number(row.longitude);
    return Number.isFinite(latitude) && Number.isFinite(longitude) ? { latitude, longitude } : null;
};

export const PlaceModel = {
    // The towns not looked up yet, or whose last lookup found nothing a
    // while ago: those of sellers with a listing up (the map), and every
    // account's home town (the trip estimate on listings and orders).
    async findUnresolved(): Promise<Place[]> {
        const { rows } = await pool.query<Place>(`
            WITH towns AS (
                SELECT a.city_municipality, a.province, a.region
                FROM products p
                JOIN users u ON u.user_id = p.seller_id
                LEFT JOIN farmer_profiles fp ON fp.farmer_id = u.user_id
                JOIN addresses a ON a.address_id = COALESCE(fp.address_id, u.preferred_address_id)
                WHERE p.status <> 'delisted'
                UNION ALL
                SELECT a.city_municipality, a.province, a.region
                FROM users u
                ${homeAddressJoins}
                WHERE u.deleted_at IS NULL
            )
            SELECT DISTINCT ON (lower(btrim(t.city_municipality)), lower(btrim(t.province)))
                   btrim(t.city_municipality) AS city,
                   btrim(t.province) AS province,
                   btrim(t.region) AS region
            FROM towns t
            LEFT JOIN place_coordinates pc ON pc.city = lower(btrim(t.city_municipality))
                                          AND pc.province = lower(btrim(t.province))
            WHERE btrim(t.city_municipality) <> ''
              AND (pc.city IS NULL
                   OR (pc.latitude IS NULL AND pc.looked_up_at < now() - make_interval(days => $1)))
        `, [RETRY_MISSES_AFTER_DAYS]);
        return rows;
    },

    // Where a buyer is, for a trip estimate: the centre of the town of the
    // address they get produce at (their farm's, when that is all they
    // have). Never their own address's coordinates, since the seller sees
    // the estimate too. Null when they have no address or the town has not
    // been found yet.
    async homePoint(userId: number): Promise<PlacePoint | null> {
        if (!isRowId(userId)) return null;
        const { rows } = await pool.query(`
            SELECT pc.latitude, pc.longitude
            FROM users u
            ${homeAddressJoins}
            JOIN place_coordinates pc ON pc.city = lower(btrim(a.city_municipality))
                                     AND pc.province = lower(btrim(a.province))
            WHERE u.user_id = $1 AND pc.latitude IS NOT NULL
        `, [userId]);
        return toPoint(rows[0]);
    },

    // Where a seller's produce leaves from: the point the map plots their
    // listings at (their verified farm, or the centre of their town).
    async sellerPoint(userId: number): Promise<PlacePoint | null> {
        if (!isRowId(userId)) return null;
        const { rows } = await pool.query(`
            SELECT CASE WHEN ${hasFarmPoint} THEN a.latitude ELSE pc.latitude END AS latitude,
                   CASE WHEN ${hasFarmPoint} THEN a.longitude ELSE pc.longitude END AS longitude
            FROM users u
            ${sellerPlaceJoins}
            WHERE u.user_id = $1
        `, [userId]);
        return toPoint(rows[0]);
    },

    // Records a finished lookup. A null point is a miss: it is kept so the
    // town is not asked for again on every start.
    async save(place: Place, point: PlacePoint | null): Promise<void> {
        await pool.query(`
            INSERT INTO place_coordinates (city, province, latitude, longitude)
            VALUES (lower(btrim($1)), lower(btrim($2)), $3, $4)
            ON CONFLICT (city, province) DO UPDATE
            SET latitude = EXCLUDED.latitude, longitude = EXCLUDED.longitude, looked_up_at = now()
        `, [place.city, place.province, point?.latitude ?? null, point?.longitude ?? null]);
    },
};
