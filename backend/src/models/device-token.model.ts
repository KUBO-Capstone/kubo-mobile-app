import { pool } from "#database/pg";

export type DevicePlatform = 'android' | 'ios';
export interface PushDevice { token: string; language: string }

// A person's phones; the oldest are dropped past this many.
const MAX_DEVICES_PER_USER = 10;

/** The phones push notifications go to (migration 016). */
export const DeviceTokenModel = {
    /** Registers a phone for the account, taking it over from whoever used it before. */
    async register(input: { userId: number; tokenVersion: number; token: string; platform: DevicePlatform; language: string }): Promise<void> {
        await pool.query(`
            INSERT INTO device_tokens (token, user_id, token_version, platform, language)
            VALUES ($1, $2, $3, $4, $5)
            ON CONFLICT (token) DO UPDATE
            SET user_id = EXCLUDED.user_id, token_version = EXCLUDED.token_version,
                platform = EXCLUDED.platform, language = EXCLUDED.language, updated_at = now()
        `, [input.token, input.userId, input.tokenVersion, input.platform, input.language]);
        await pool.query(`
            DELETE FROM device_tokens
            WHERE user_id = $1 AND token NOT IN (
                SELECT token FROM device_tokens WHERE user_id = $1 ORDER BY updated_at DESC LIMIT $2)
        `, [input.userId, MAX_DEVICES_PER_USER]);
    },

    /** Signing out on a phone. Only the account's own phones. */
    async remove(userId: number, token: string): Promise<void> {
        await pool.query('DELETE FROM device_tokens WHERE user_id = $1 AND token = $2', [userId, token]);
    },

    /** Phones the push service says are gone (app uninstalled). */
    async forget(tokens: string[]): Promise<void> {
        if (tokens.length > 0) await pool.query('DELETE FROM device_tokens WHERE token = ANY($1::text[])', [tokens]);
    },

    /** Phones the account is still signed in on. */
    async findForUser(userId: number): Promise<PushDevice[]> {
        const { rows } = await pool.query<PushDevice>(`
            SELECT d.token, d.language FROM device_tokens d
            JOIN users u ON u.user_id = d.user_id
            WHERE d.user_id = $1 AND u.deleted_at IS NULL AND d.token_version = u.token_version
        `, [userId]);
        return rows;
    },
};
