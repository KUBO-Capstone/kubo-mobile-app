import { pool } from "#database/pg";

// Trust signals under "Sold By" on a listing: how long the seller has been
// on Kubo, how many deals they have seen through, and how quickly they
// usually answer an offer.
export interface SellerStats {
    // ISO date the account was made.
    member_since: string | null;
    // Orders the buyer confirmed receiving.
    completed_deals: number;
    // Median minutes from a buyer's offer to the seller accepting,
    // declining or countering it, over their latest answered offers; null
    // until there are enough of them to say.
    typical_offer_reply_minutes: number | null;
}

// Offers looked at for the reply time, newest first, and the fewest that
// make a "usually".
const REPLY_SAMPLE = 20;
const MIN_REPLY_SAMPLES = 2;

// The migration that started the offer history (and backfilled it).
const OFFER_HISTORY_MIGRATION = '012_offer_history_notification_targets_and_name_case.sql';

export const SellerStatsModel = {
    // Chat messages are in DynamoDB and carry no reply links, so the reply
    // time comes from the offer history (negotiation_offers): a buyer's
    // offer closed as accepted, declined or superseded was closed by the
    // seller's answer (a counter supersedes it; the buyer cannot counter
    // their own offer). Withdrawn ones are left out. So are offers from
    // before the history existed: migration 012 filled those in with the
    // negotiation's start and the migration's own time, which say nothing
    // about how fast anyone answered.
    async forSeller(sellerId: number): Promise<SellerStats | undefined> {
        const { rows } = await pool.query(`
            WITH history_start AS (
                SELECT COALESCE(
                    (SELECT applied_at FROM schema_migrations WHERE filename = $3),
                    '-infinity'::timestamptz
                ) AS at
            ),
            answered AS (
                SELECT EXTRACT(EPOCH FROM (o.closed_at - o.created_at)) / 60 AS minutes
                FROM negotiation_offers o
                JOIN negotiations n ON n.negotiation_id = o.negotiation_id
                CROSS JOIN history_start h
                WHERE n.seller_id = $1
                  AND o.actor_role = 'buyer'
                  AND o.status IN ('accepted', 'declined', 'superseded')
                  AND o.closed_at IS NOT NULL
                  AND o.created_at > h.at
                ORDER BY o.closed_at DESC
                LIMIT $2
            )
            SELECT u.created_at AS member_since,
                   (SELECT COUNT(*) FROM orders od
                    WHERE od.seller_id = u.user_id AND od.order_status = 'delivered') AS completed_deals,
                   (SELECT COUNT(*) FROM answered) AS reply_samples,
                   (SELECT percentile_cont(0.5) WITHIN GROUP (ORDER BY minutes) FROM answered) AS reply_minutes
            FROM users u
            WHERE u.user_id = $1
        `, [sellerId, REPLY_SAMPLE, OFFER_HISTORY_MIGRATION]);
        const row = rows[0];
        if (!row) return undefined;
        const samples = Number(row.reply_samples ?? 0);
        return {
            member_since: row.member_since instanceof Date ? row.member_since.toISOString() : row.member_since ? String(row.member_since) : null,
            completed_deals: Number(row.completed_deals ?? 0),
            typical_offer_reply_minutes: samples >= MIN_REPLY_SAMPLES && row.reply_minutes !== null
                ? Math.max(1, Math.round(Number(row.reply_minutes)))
                : null,
        };
    },
};
