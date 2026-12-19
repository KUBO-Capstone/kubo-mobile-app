import { pool, withTransaction } from "#database/pg";
import type { PasswordResetStore } from "#services/password-reset.service";

// The live reset code of each account; the rules are in
// services/password-reset.service.ts.
export const PasswordResetModel: PasswordResetStore = {
    async save(userId, codeHash, ttlSeconds) {
        await pool.query(`
            INSERT INTO password_reset_codes (user_id, code_hash, expires_at)
            VALUES ($1, $2, now() + make_interval(secs => $3))
            ON CONFLICT (user_id) DO UPDATE
            SET code_hash = EXCLUDED.code_hash, expires_at = EXCLUDED.expires_at, attempts = 0, created_at = now()
        `, [userId, codeHash, ttlSeconds]);
    },

    // Compared and counted in one statement, on the row as it is at that
    // moment: wrong guesses sent together cannot get past the limit, right
    // ones sent together all pass, and a code that has just been replaced is
    // never the one compared or counted.
    async tryCode(userId, codeHash, maxAttempts) {
        const { rows } = await pool.query<{ matches: boolean }>(`
            UPDATE password_reset_codes
            SET attempts = attempts + CASE WHEN code_hash = $2 THEN 0 ELSE 1 END
            WHERE user_id = $1 AND attempts < $3 AND expires_at > now()
            RETURNING code_hash = $2 AS matches
        `, [userId, codeHash, maxAttempts]);
        return rows[0]?.matches === true;
    },

    // Deleting the code is what claims it: of two requests with the same
    // right code, one sets the password. Raising token_version signs the
    // account out on every device (services/session.service.ts).
    async setPassword(userId, codeHash, passwordHash) {
        return withTransaction(async (client) => {
            const { rowCount } = await client.query(
                'DELETE FROM password_reset_codes WHERE user_id = $1 AND code_hash = $2', [userId, codeHash]);
            if (!rowCount) return false;
            const updated = await client.query(`
                UPDATE users SET password_hash = $2, token_version = token_version + 1
                WHERE user_id = $1 AND deleted_at IS NULL
            `, [userId, passwordHash]);
            return (updated.rowCount ?? 0) > 0;
        });
    },
};
