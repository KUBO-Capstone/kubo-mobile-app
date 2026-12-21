import { isRowId, pool } from "#database/pg";
import { fromMediaColumn } from "#controllers/upload.controller";
import { likePattern } from "#utils/like-pattern";

export interface BagsakanCenter {
    center_id: number;
    location_name: string;
    location_label: string;
    region_label: string;
    address_line: string;
    latitude: number | null;
    longitude: number | null;
    // The center's photo (migration 018), as its stored S3 URL: the JSON
    // response swaps it for one the app can load. Null when it has none.
    photo_url: string | null;
}

// Only centers that are not hidden (deleted_at, migration 011): this is what
// the picker, the map, fulfillment choices and new offers/orders see. Past
// deals read the center through their own joins and keep showing its name.
const centerQuery = `
    SELECT c.center_id,
           c.location_name,
           COALESCE(a.city_municipality, 'Philippines') AS location_label,
           COALESCE(a.region, 'NCR') AS region_label,
           TRIM(COALESCE(a.street_details || ', ', '') || COALESCE(a.barangay, '')) AS address_line,
           a.latitude AS latitude,
           a.longitude AS longitude,
           c.photo_key
    FROM bagsakan_centers c
    LEFT JOIN addresses a ON a.address_id = c.address_id
    WHERE c.deleted_at IS NULL
`;

function mapCenter(row: Record<string, unknown>): BagsakanCenter {
    return {
        center_id: Number(row.center_id),
        location_name: String(row.location_name),
        location_label: String(row.location_label),
        region_label: String(row.region_label),
        address_line: String(row.address_line ?? ''),
        latitude: row.latitude === null || row.latitude === undefined ? null : Number(row.latitude),
        longitude: row.longitude === null || row.longitude === undefined ? null : Number(row.longitude),
        photo_url: typeof row.photo_key === 'string' && row.photo_key !== '' ? fromMediaColumn(row.photo_key) : null,
    };
}

export const BagsakanModel = {
    async findAll(query = ''): Promise<BagsakanCenter[]> {
        const normalizedQuery = query.trim().toLowerCase();
        const { rows } = normalizedQuery
            ? await pool.query(`${centerQuery} AND (LOWER(c.location_name) LIKE $1 OR LOWER(a.city_municipality) LIKE $1) ORDER BY c.location_name`,
                [likePattern(normalizedQuery)])
            : await pool.query(`${centerQuery} ORDER BY c.location_name`);
        return rows.map(mapCenter);
    },

    async findById(centerId: number): Promise<BagsakanCenter | undefined> {
        if (!isRowId(centerId)) return undefined;
        const { rows } = await pool.query(`${centerQuery} AND c.center_id = $1`, [centerId]);
        return rows[0] ? mapCenter(rows[0]) : undefined;
    },
};
