import { isRowId, isUniqueViolation, pool } from "#database/pg";
import { fromMediaColumn } from "#controllers/upload.controller";
import { sellerPlaceJoins } from "#models/product.model";
import type { ProfilePrivacy } from "#models/user.model";
import { readPrivacy } from "#utils/profile-visibility";
import { isShareCode, isShareTargetType, newShareCode, ShareTarget } from "#share/share-code";

// Share links (database/migrations/017_share_links.sql): a random code for a
// listing or a profile, and what its public page may show.

/** What a shared listing's page shows: never its description or anything about the seller beyond their name. */
export interface SharedListing {
    crop_name: string;
    base_price: number;
    unit_measurement: string;
    status: string;
    seller_name: string;
    seller_deleted: boolean;
    town: string | null;
    province: string | null;
    /** Stored URL of the cover photo; null without one. */
    cover_photo: string | null;
}

/** What a shared profile's page may show, before its privacy settings are applied. */
export interface SharedProfile {
    first_name: string;
    last_name: string;
    role: string;
    bio: string | null;
    location: string | null;
    /** Stored URL of the profile photo; null without one. */
    photo: string | null;
    privacy: ProfilePrivacy;
    deleted: boolean;
}

export const ShareLinkModel = {
    // The code for [target], made now if it has none. Two first shares at
    // once both get the one that was stored first: on a clash over the
    // target, the upsert returns the existing row's code. A clash over the
    // code itself (vanishingly rare) is tried again with a fresh one.
    async codeFor(target: ShareTarget, makeCode: () => string = newShareCode): Promise<string> {
        for (let attempt = 0; ; attempt++) {
            try {
                const { rows } = await pool.query(`
                    INSERT INTO share_links (code, target_type, target_id) VALUES ($1, $2, $3)
                    ON CONFLICT (target_type, target_id) DO UPDATE SET target_type = EXCLUDED.target_type
                    RETURNING code
                `, [makeCode(), target.type, target.id]);
                return String(rows[0].code);
            } catch (error) {
                if (attempt < 3 && isUniqueViolation(error, 'share_links_pkey')) continue;
                throw error;
            }
        }
    },

    async find(code: string): Promise<ShareTarget | undefined> {
        if (!isShareCode(code)) return undefined;
        const { rows } = await pool.query('SELECT target_type, target_id FROM share_links WHERE code = $1', [code]);
        const row = rows[0];
        return row && isShareTargetType(row.target_type) ? { type: row.target_type, id: Number(row.target_id) } : undefined;
    },

    async listing(productId: number): Promise<SharedListing | undefined> {
        if (!isRowId(productId)) return undefined;
        const { rows } = await pool.query(`
            SELECT p.crop_name, p.base_price, p.unit_measurement, p.status,
                   u.first_name || ' ' || u.last_name AS seller_name,
                   u.deleted_at IS NOT NULL AS seller_deleted,
                   a.city_municipality AS town, a.province,
                   (SELECT pi.image_key FROM product_images pi
                    WHERE pi.product_id = p.product_id ORDER BY pi.display_order LIMIT 1) AS cover_key
            FROM products p
            JOIN users u ON u.user_id = p.seller_id
            ${sellerPlaceJoins}
            WHERE p.product_id = $1
        `, [productId]);
        const row = rows[0];
        if (!row) return undefined;
        return {
            crop_name: String(row.crop_name),
            base_price: Number(row.base_price),
            unit_measurement: String(row.unit_measurement),
            status: String(row.status),
            seller_name: String(row.seller_name),
            seller_deleted: row.seller_deleted === true,
            town: row.town === null ? null : String(row.town),
            province: row.province === null ? null : String(row.province),
            cover_photo: typeof row.cover_key === 'string' ? fromMediaColumn(row.cover_key) : null,
        };
    },

    // The place is the one the app labels the profile with
    // (profile_page_controller.dart): the preferred address's town, then its
    // province (its region in NCR), else the location typed on the profile.
    async profile(userId: number): Promise<SharedProfile | undefined> {
        if (!isRowId(userId)) return undefined;
        const { rows } = await pool.query(`
            SELECT u.first_name, u.last_name, u.role, u.bio, u.location, u.profile_photo_key, u.profile_privacy,
                   u.deleted_at IS NOT NULL AS deleted,
                   a.city_municipality AS town, a.province, a.region
            FROM users u
            LEFT JOIN addresses a ON a.address_id = u.preferred_address_id
            WHERE u.user_id = $1
        `, [userId]);
        const row = rows[0];
        if (!row) return undefined;
        const text = (value: unknown) => (typeof value === 'string' ? value.trim() : '');
        const town = text(row.town);
        const area = text(row.region).toUpperCase() === 'NCR' ? text(row.region) : text(row.province);
        const typed = text(row.location);
        return {
            first_name: String(row.first_name),
            last_name: String(row.last_name),
            role: String(row.role),
            bio: typeof row.bio === 'string' ? row.bio : null,
            location: town ? (area ? `${town}, ${area}` : town) : typed || null,
            photo: typeof row.profile_photo_key === 'string' ? fromMediaColumn(row.profile_photo_key) : null,
            privacy: readPrivacy(row.profile_privacy),
            deleted: row.deleted === true,
        };
    },
};
