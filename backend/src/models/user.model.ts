import { isRowId, isUniqueViolation, pool, Queryable, withTransaction } from "#database/pg";
import { fromMediaColumn, toMediaColumn } from "#controllers/upload.controller";
import { hashPassword } from "#utils/password";
import { LegalModel } from "#models/legal.model";
import type { GoogleIdentity, GoogleUserStore } from "#services/google-auth.service";
import { sameFarmAddress } from "#utils/farm-address";

export type UserRole = 'farmer' | 'consumer' | 'admin';

export interface ProfilePrivacy {
    public_profile: boolean;
    show_bio: boolean;
    show_contact_number: boolean;
    show_location: boolean;
    // Whether others can open this account's Followers and Following lists.
    // Settings saved before it existed have no key: the lists are shown.
    // A missing key takes its value from defaultPrivacy
    // (utils/profile-visibility.ts).
    show_follow_lists: boolean;
}

export interface User {
    user_id: number;
    first_name: string;
    last_name: string;
    email: string;
    password_hash: string;
    contact_number: string;
    location: string | null;
    business_name: string | null;
    business_type: string | null;
    // jsonb: node-postgres hands it over already parsed.
    profile_privacy: ProfilePrivacy;
    role: UserRole;
    preferred_address_id?: number | null;
    is_verified: boolean;
    profile_photo_url: string | null;
    bio: string;
    created_at: string;
}

export interface AddressInput {
    region: string;
    province: string;
    city_municipality: string;
    barangay: string;
    zip_code: string;
    street_details: string | null;
    landmark: string | null;
    latitude: number | null;
    longitude: number | null;
}

export interface Address extends AddressInput {
    address_id: number;
}

// farmer_profiles.verification_status: set by an admin in kubo-admin. Only
// a verified farm is plotted at its own pin (hasFarmPoint in product.model).
export type FarmStatus = 'pending' | 'verified' | 'rejected';

// A farmer's farm, for the farmer's own Farm Location screen.
export interface FarmAddress extends Address {
    verification_status: FarmStatus;
}

const farmQuery = `
    SELECT a.address_id, a.region, a.province, a.city_municipality, a.barangay, a.zip_code,
           a.street_details, a.landmark, a.latitude, a.longitude, fp.verification_status
    FROM farmer_profiles fp
    JOIN addresses a ON a.address_id = fp.address_id
    WHERE fp.farmer_id = $1
`;

const mapFarm = (row: Record<string, unknown>): FarmAddress => ({
    ...(row as unknown as FarmAddress),
    address_id: Number(row.address_id),
    latitude: row.latitude === null || row.latitude === undefined ? null : Number(row.latitude),
    longitude: row.longitude === null || row.longitude === undefined ? null : Number(row.longitude),
});

type NewUser = Omit<User, "user_id" | "created_at" | "is_verified" | "password_hash" | "role" | "profile_photo_url" | "bio" | "location" | "business_name" | "business_type" | "profile_privacy"> & {
    password: string;
    role?: UserRole;
};

// users.profile_photo_key holds the S3 object key; the API and the rest of
// the app work with the photo's stored URL. google_sub and token_version
// never leave the database: only the Google sign-in queries and tokenVersion
// below read them.
const mapUser = ({ profile_photo_key, google_sub: _googleSub, token_version: _tokenVersion, ...row }: Record<string, unknown>): User => ({
    ...row,
    profile_photo_url: typeof profile_photo_key === 'string' ? fromMediaColumn(profile_photo_key) : null,
} as User);

// profile_privacy takes the column default: contact number hidden, the rest
// shown (migration 015, utils/profile-visibility.ts).
async function insertUser(user: NewUser, passwordHash: string, q: Queryable): Promise<User> {
    const { first_name, last_name, email, contact_number } = user;
    const role: UserRole = user.role ?? 'consumer';
    const { rows } = await q.query(`
        INSERT INTO users (first_name, last_name, email, password_hash, contact_number, role, location, business_name, business_type)
        VALUES ($1, $2, $3, $4, $5, $6, '', '', '')
        RETURNING *
    `, [first_name, last_name, email, passwordHash, contact_number, role]);
    return mapUser(rows[0]);
}

const insertAddress = `
    INSERT INTO addresses (region, province, city_municipality, barangay, zip_code, street_details, landmark, latitude, longitude)
    VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
    RETURNING address_id
`;

// Locks the account row for the rest of the transaction, if the account has
// not been deleted. Against deleteAccount's FOR UPDATE: a deletion under way
// finishes first and this sees it, or waits and then removes what was added.
// NO KEY, so rows that only refer to the account (messages) are not held up.
const lockActive = async (q: Queryable, userId: string | number): Promise<boolean> => {
    const { rowCount } = await q.query('SELECT 1 FROM users WHERE user_id = $1 AND deleted_at IS NULL FOR NO KEY UPDATE', [userId]);
    return (rowCount ?? 0) > 0;
};

const addressValues = (address: AddressInput): unknown[] => [
    address.region, address.province, address.city_municipality, address.barangay, address.zip_code,
    address.street_details, address.landmark, address.latitude, address.longitude,
];

export const UserModel = {
    // to select multiple row
    findAll: async (): Promise<User[]> => {
        const { rows } = await pool.query("SELECT * FROM users");
        return rows.map(mapUser);
    },

    // to find specific user by id
    findById: async (id: number, q: Queryable = pool): Promise<User | undefined> => {
        if (!isRowId(id)) return undefined;
        const { rows } = await q.query('SELECT * FROM users WHERE user_id = $1', [id]);
        return rows[0] ? mapUser(rows[0]) : undefined;
    },

    // "First Last" for each of [ids] that exists, in one query. A deleted
    // account's row already reads "Deleted User" (anonymize_user).
    displayNames: async (ids: number[]): Promise<Map<number, string>> => {
        const wanted = [...new Set(ids)].filter(isRowId);
        if (wanted.length === 0) return new Map();
        const { rows } = await pool.query<{ user_id: number; first_name: string; last_name: string }>(
            'SELECT user_id, first_name, last_name FROM users WHERE user_id = ANY($1::int[])', [wanted]);
        return new Map(rows.map((row) => [Number(row.user_id), `${row.first_name} ${row.last_name}`]));
    },

    // Whether the account exists and has not been deleted (anonymized).
    isActive: async (id: number): Promise<boolean> => {
        if (!isRowId(id)) return false;
        const { rowCount } = await pool.query('SELECT 1 FROM users WHERE user_id = $1 AND deleted_at IS NULL', [id]);
        return (rowCount ?? 0) > 0;
    },

    // The version a token must carry to be accepted (services/session.service.ts);
    // undefined for a deleted or unknown account, whose tokens are all dead.
    tokenVersion: async (id: number): Promise<number | undefined> => {
        if (!isRowId(id)) return undefined;
        const { rows } = await pool.query<{ token_version: number }>(
            'SELECT token_version FROM users WHERE user_id = $1 AND deleted_at IS NULL', [id]);
        return rows[0]?.token_version;
    },

    // For login: the account and its session version, read in the same row
    // as the password hash that is about to be checked
    // (session.service.ts signedInAnswer).
    findLoginByEmail: async (email: string): Promise<{ user: User; tokenVersion: number } | undefined> => {
        const { rows } = await pool.query('SELECT * FROM users WHERE lower(email) = lower($1)', [email]);
        return rows[0] ? { user: mapUser(rows[0]), tokenVersion: Number(rows[0].token_version) } : undefined;
    },

    // Matches uq_users_email_lower: emails are unique ignoring case.
    findByEmail: async (email: string): Promise<User | undefined> => {
        const { rows } = await pool.query('SELECT * FROM users WHERE lower(email) = lower($1)', [email]);
        return rows[0] ? mapUser(rows[0]) : undefined;
    },

    findProfile: async (userId: number) => {
        const user = await UserModel.findById(userId);
        if (!user) return undefined;
        const preferred = user.preferred_address_id;
        const { rows: addresses } = await pool.query<Address>(`
            SELECT DISTINCT
                a.address_id,
                a.region,
                a.province,
                a.city_municipality,
                a.barangay,
                a.zip_code,
                NULL AS street_details,
                NULL AS landmark,
                NULL AS latitude,
                NULL AS longitude
            FROM addresses a
            LEFT JOIN user_addresses ua ON ua.address_id = a.address_id
            WHERE ua.user_id = $1 OR a.address_id = $2
            ORDER BY a.address_id
        `, [userId, preferred ?? -1]);
        return { ...user, addresses };
    },

    // Undefined, with nothing written, for a deleted account: a request let
    // in just before the deletion must not put the details back.
    updateProfile: async (userId: number, input: { first_name: string; last_name: string; contact_number: string; bio: string; location?: string; business_name?: string; business_type?: string; profile_privacy?: Partial<ProfilePrivacy> }): Promise<User | undefined> => {
        const { rowCount } = await pool.query(`
            UPDATE users
            SET first_name = $2,
                last_name = $3,
                contact_number = $4,
                bio = $5,
                location = $6,
                business_name = $7,
                business_type = $8,
                profile_privacy = COALESCE(profile_privacy, '{}'::jsonb) || COALESCE($9::jsonb, '{}'::jsonb)
            WHERE user_id = $1 AND deleted_at IS NULL
        `, [userId, input.first_name, input.last_name, input.contact_number, input.bio,
            input.location, input.business_name, input.business_type,
            input.profile_privacy === undefined ? null : JSON.stringify(input.profile_privacy)]);
        return rowCount ? UserModel.findById(userId) : undefined;
    },

    // Undefined, with nothing written, for a deleted account (as updateProfile).
    setProfilePhoto: async (userId: number, profilePhotoUrl: string | null): Promise<User | undefined> => {
        const { rowCount } = await pool.query('UPDATE users SET profile_photo_key = $1 WHERE user_id = $2 AND deleted_at IS NULL',
            [profilePhotoUrl === null ? null : toMediaColumn(profilePhotoUrl), userId]);
        return rowCount ? UserModel.findById(userId) : undefined;
    },

    // to insert a new user; the plaintext password is hashed before storage.
    async create(user: NewUser, q: Queryable = pool): Promise<User> {
        return insertUser(user, await hashPassword(user.password), q);
    },

    async createWithAddress(
        user: NewUser,
        address: Pick<AddressInput, 'region' | 'province' | 'city_municipality' | 'zip_code'>,
    ): Promise<User> {
        // Hashed before the transaction opens: in a burst of sign-ups the
        // hash waits its turn (utils/password.ts), and a transaction would
        // hold one of the pool's few connections all that time.
        const passwordHash = await hashPassword(user.password);
        return withTransaction(async (client) => {
            const createdUser = await insertUser(user, passwordHash, client);
            const { rows: [{ address_id }] } = await client.query(`
                INSERT INTO addresses (region, province, city_municipality, barangay, zip_code)
                VALUES ($1, $2, $3, '', $4)
                RETURNING address_id
            `, [address.region, address.province, address.city_municipality, address.zip_code]);

            await client.query('INSERT INTO user_addresses (user_id, address_id) VALUES ($1, $2) ON CONFLICT DO NOTHING',
                [createdUser.user_id, address_id]);
            const { rows } = await client.query('UPDATE users SET preferred_address_id = $1 WHERE user_id = $2 RETURNING *',
                [address_id, createdUser.user_id]);
            // The sign-up form's required "I agree" box; createUser refuses without it.
            await LegalModel.recordAcceptance(createdUser.user_id, 'sign_up', client);
            return mapUser(rows[0]);
        });
    },

    // Orders still to be handed over or received. An account is not deleted
    // while it has any: the other side of the deal would be left waiting.
    openOrderCount: async (userId: number, q: Queryable = pool): Promise<number> => {
        const { rows } = await q.query<{ total: number }>(`
            SELECT COUNT(*) AS total FROM orders
            WHERE (buyer_id = $1 OR seller_id = $1) AND order_status IN ('pending', 'in transit')
        `, [userId]);
        return Number(rows[0].total);
    },

    // Deleting an account: anonymize_user() (database/migrations) removes
    // everything personal and keeps the records other people rely on, as
    // the Privacy Policy describes (backend/legal/privacy-policy.md, section
    // 8). Returns the profile photo it unlinked, for the caller to remove
    // from S3; 'open_orders', with nothing changed, while an order is still
    // in progress; undefined if there was no such account. The open orders
    // are counted after the account row is locked, so an order being placed
    // now (OrderModel.participantsActive) is either counted or refused.
    deleteAccount: async (userId: number): Promise<{ profilePhotoUrl: string | null } | 'open_orders' | undefined> => {
        return withTransaction(async (client) => {
            const { rows } = await client.query<{ profile_photo_key: string | null }>(
                'SELECT profile_photo_key FROM users WHERE user_id = $1 AND deleted_at IS NULL FOR UPDATE', [userId]);
            if (!rows[0]) return undefined;
            if (await UserModel.openOrderCount(userId, client) > 0) return 'open_orders';
            await client.query('SELECT anonymize_user($1)', [userId]);
            // The row itself stays, so nothing cascades.
            await client.query('DELETE FROM device_tokens WHERE user_id = $1', [userId]);
            await client.query('DELETE FROM password_reset_codes WHERE user_id = $1', [userId]);
            const key = rows[0].profile_photo_key;
            return { profilePhotoUrl: typeof key === 'string' ? fromMediaColumn(key) : null };
        });
    },

    // Sign in with Google (services/google-auth.service.ts decides which of
    // these runs). Deleted accounts never match: anonymize_user() clears
    // google_sub and rewrites the email.
    google: {
        findByGoogleSub: async (sub: string): Promise<User | undefined> => {
            const { rows } = await pool.query('SELECT * FROM users WHERE google_sub = $1 AND deleted_at IS NULL', [sub]);
            return rows[0] ? mapUser(rows[0]) : undefined;
        },

        findByEmail: (email: string): Promise<User | undefined> => UserModel.findByEmail(email),

        // Also clears the password and raises token_version: whoever made the
        // account never proved the email was theirs (resolveGoogleUser).
        linkGoogleSub: async (userId: number, sub: string): Promise<User | undefined> => {
            try {
                const { rows } = await pool.query(`
                    UPDATE users SET google_sub = $2, password_hash = '', token_version = token_version + 1
                    WHERE user_id = $1 AND google_sub IS NULL AND deleted_at IS NULL
                    RETURNING *
                `, [userId, sub]);
                return rows[0] ? mapUser(rows[0]) : undefined;
            } catch (error) {
                if (isUniqueViolation(error, 'uq_users_google_sub')) return undefined;
                throw error;
            }
        },

        // No password (an empty hash, which verifyPassword always rejects)
        // and no contact number or address yet: the user adds those from
        // Edit Profile, which asks for a contact number on save.
        // resolveGoogleUser only creates one once the person has agreed to the
        // Terms and Privacy Policy, which is recorded with the account.
        createGoogleUser: async (identity: GoogleIdentity): Promise<User | undefined> => {
            try {
                return await withTransaction(async (client) => {
                    const { rows } = await client.query(`
                        INSERT INTO users (first_name, last_name, email, password_hash, contact_number, role, location, business_name, business_type, google_sub)
                        VALUES ($1, $2, $3, '', '', 'consumer', '', '', '', $4)
                        RETURNING *
                    `, [identity.firstName, identity.lastName, identity.email, identity.sub]);
                    await LegalModel.recordAcceptance(rows[0].user_id as number, 'google_sign_up', client);
                    return mapUser(rows[0]);
                });
            } catch (error) {
                // Same email or Google account created by a request alongside this one.
                if (isUniqueViolation(error)) return undefined;
                throw error;
            }
        },
    } satisfies GoogleUserStore,

    // to delete a row
    delete: async (id: number): Promise<boolean> => {
        const { rowCount } = await pool.query('DELETE FROM users WHERE user_id = $1', [id]);
        return (rowCount ?? 0) > 0;
    },

    // Consumer-side pickup area. This is NOT a farm location: a farmer's farm
    // address lives in farmer_profiles.address_id. Undefined, with nothing
    // written, for a deleted account (lockActive).
    setPreferredAddress: (userId: string | number, addressData: AddressInput): Promise<number | undefined> => {
        return withTransaction(async (client) => {
            if (!(await lockActive(client, userId))) return undefined;
            const { rows: [{ address_id }] } = await client.query(insertAddress, addressValues(addressData));
            await client.query('INSERT INTO user_addresses (user_id, address_id) VALUES ($1, $2) ON CONFLICT DO NOTHING',
                [userId, address_id]);
            await client.query('UPDATE users SET preferred_address_id = $1 WHERE user_id = $2', [address_id, userId]);
            return Number(address_id);
        });
    },

    updateAddress: async (userId: number, addressId: number, addressData: AddressInput): Promise<boolean> => {
        const { rowCount } = await pool.query(`
            UPDATE addresses
            SET region = $1, province = $2, city_municipality = $3,
                barangay = $4, zip_code = $5, street_details = $6,
                landmark = $7, latitude = $8, longitude = $9
            WHERE address_id = $10
              AND EXISTS (
                SELECT 1 FROM user_addresses
                WHERE user_id = $11 AND address_id = $10
              )
        `, [...addressValues(addressData), addressId, userId]);
        return (rowCount ?? 0) > 0;
    },

    choosePreferredAddress: async (userId: number, addressId: number): Promise<boolean> => {
        const { rowCount } = await pool.query(`
            UPDATE users SET preferred_address_id = $2
            WHERE user_id = $1
              AND EXISTS (SELECT 1 FROM user_addresses WHERE user_id = $1 AND address_id = $2)
        `, [userId, addressId]);
        return (rowCount ?? 0) > 0;
    },

    // Also raises token_version, which signs the account out on every
    // device (services/session.service.ts). Returns the new version, for the
    // token of the device that made the change. Only while the session that
    // asked, at `tokenVersion`, is still good: undefined, with nothing
    // changed, once the account was signed out (another password change, a
    // first Google sign-in) or deleted meanwhile.
    updatePassword: async (userId: number, password: string, tokenVersion: number): Promise<number | undefined> => {
        const passwordHash = await hashPassword(password);
        const { rows } = await pool.query<{ token_version: number }>(`
            UPDATE users SET password_hash = $1, token_version = token_version + 1
            WHERE user_id = $2 AND token_version = $3 AND deleted_at IS NULL
            RETURNING token_version
        `, [passwordHash, userId, tokenVersion]);
        return rows[0]?.token_version;
    },

    // The account's farm, or null when they have not added one.
    findFarm: async (userId: number): Promise<FarmAddress | null> => {
        if (!isRowId(userId)) return null;
        const { rows } = await pool.query(farmQuery, [userId]);
        return rows[0] ? mapFarm(rows[0]) : null;
    },

    // Adds or moves the account's farm, and makes a buyer a farmer (an admin
    // stays an admin). A new or moved farm waits for an admin to check it
    // ('pending'); until it is verified the map shows the farmer's listings
    // at their town, never at the pin. Saving the farm unchanged keeps its
    // status. Undefined, with nothing written, for a deleted account
    // (lockActive).
    setFarmAddress: (userId: number, addressData: AddressInput): Promise<FarmAddress | undefined> => {
        return withTransaction(async (client) => {
            if (!(await lockActive(client, userId))) return undefined;
            await client.query(`UPDATE users SET role = 'farmer' WHERE user_id = $1 AND role = 'consumer'`, [userId]);
            const { rows: [saved] } = await client.query(`${farmQuery} FOR UPDATE OF fp`, [userId]);
            if (saved && sameFarmAddress(mapFarm(saved), addressData)) return mapFarm(saved);

            const { rows: [{ address_id }] } = await client.query(insertAddress, addressValues(addressData));
            await client.query(`
                INSERT INTO farmer_profiles (farmer_id, address_id) VALUES ($1, $2)
                ON CONFLICT (farmer_id) DO UPDATE SET address_id = EXCLUDED.address_id, verification_status = 'pending'
            `, [userId, address_id]);
            if (saved) {
                // The old farm's address, unless something else still uses it.
                await client.query(`
                    DELETE FROM addresses ad
                    WHERE ad.address_id = $1
                      AND NOT EXISTS (SELECT 1 FROM user_addresses ua WHERE ua.address_id = ad.address_id)
                      AND NOT EXISTS (SELECT 1 FROM users u WHERE u.preferred_address_id = ad.address_id)
                      AND NOT EXISTS (SELECT 1 FROM farmer_profiles fp WHERE fp.address_id = ad.address_id)
                      AND NOT EXISTS (SELECT 1 FROM bagsakan_centers bc WHERE bc.address_id = ad.address_id)
                `, [saved.address_id]);
            }
            const { rows: [farm] } = await client.query(farmQuery, [userId]);
            return mapFarm(farm);
        });
    },
}
