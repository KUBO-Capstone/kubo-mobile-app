import { pool, Queryable } from "#database/pg";
import { LEGAL_VERSION } from "#legal/legal-documents";

export type AcceptanceContext = 'sign_up' | 'google_sign_up' | 'update';

// legal_acceptances (migration 014): who agreed to which version of the
// Terms and Privacy Policy, and when.
export const LegalModel = {
    /** Records that the user accepted the current documents. Pass the transaction that creates the account, if any. */
    async recordAcceptance(userId: number, context: AcceptanceContext, q: Queryable = pool): Promise<void> {
        await q.query('INSERT INTO legal_acceptances (user_id, version, context) VALUES ($1, $2, $3)',
            [userId, LEGAL_VERSION, context]);
    },

    /** Whether the user has yet to accept the current version. */
    async needsAcceptance(userId: number): Promise<boolean> {
        const { rowCount } = await pool.query(
            'SELECT 1 FROM legal_acceptances WHERE user_id = $1 AND version = $2 LIMIT 1', [userId, LEGAL_VERSION]);
        return (rowCount ?? 0) === 0;
    },
};
