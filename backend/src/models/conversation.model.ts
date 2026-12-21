import { isRowId, pool, Queryable, withTransaction } from "#database/pg";
import { fromMediaColumn } from "#controllers/upload.controller";
import { maxOfferWithdrawals } from "#config/offers";
import { farmPickupOpen } from "#models/product.model";

// Conversation metadata only. The messages themselves are in DynamoDB (see
// models/message.model.ts). The inbox reads the denormalized last-message
// and read-cursor columns on conversations (database/migrations/001_init.sql),
// so listing threads never touches DynamoDB.

// One inbox row: the thread plus everything the list and the chat header
// need without a second request.
export interface ConversationSummary {
    conversation_id: number;
    buyer_id: number;
    seller_id: number;
    buyer_name: string;
    seller_name: string;
    // Profile photos, for the chat's avatars; null when there is none.
    buyer_photo: string | null;
    seller_photo: string | null;
    product_id: number;
    crop_name: string;
    base_price: number;
    unit_measurement: string;
    product_status: string;
    // The listing's deal methods, so the order page only offers those.
    allows_meetup: boolean;
    allows_delivery: boolean;
    // Pickup at the seller's farm can be offered now (ProductListing.farm_pickup_available).
    farm_pickup_available: boolean;
    product_image: string | null;
    seller_location: string;
    created_at: string;
    last_message: string | null;
    last_message_at: string | null;
    // The other party sent something after the caller's read cursor.
    is_unread: boolean;
    // Latest negotiation on this thread, open or closed; null before any offer.
    negotiation_id: number | null;
    negotiation_status: string | null;
    offered_price: number | null;
    offered_quantity: number | null;
    // How that offer says the produce changes hands; null on offers from
    // before migration 006.
    delivery_method: string | null;
    drop_off_center_id: number | null;
    center_name: string | null;
    courier_name: string | null;
    // Why the seller turned it down, when they said.
    decline_reason: string | null;
    // Who withdrew it, when a withdrawal closed it (no earlier offer to go
    // back to); the app says "Offer withdrawn" rather than "declined".
    withdrawn_by: number | null;
    // The caller's withdrawals in this thread so far, and how many they get
    // (config/offers.ts), so Withdraw can say how many are left first.
    my_withdrawals_used: number;
    withdrawal_limit: number;
    // Every offer and counter in the thread with what became of it, oldest
    // first. Only on a single thread (findById), not the inbox list.
    offer_history?: OfferHistoryEntry[];
    // Who accepted that negotiation, and whether the caller has yet to see
    // the "deal closed" screen, which comes once the buyer confirms receipt.
    accepted_by: number | null;
    celebration_pending: boolean;
    // The order placed on that latest negotiation, if any.
    order_id: number | null;
    order_status: string | null;
    // The caller's rating of that order, null until they review it.
    my_review_rating: number | null;
    // Both parties' rating summaries, for the block under the listing card:
    // the buyer's from every review they received, the seller's from buyers.
    buyer_rating: number | null;
    buyer_review_count: number;
    seller_rating: number | null;
    seller_review_count: number;
    // When the caller deleted this chat (ISO), or null. Deleting is soft and
    // only for them: the messages stay stored and the other person still
    // sees everything, but the caller is shown none sent up to this moment
    // (chat-thread-filter.ts). See ConversationModel.hideFor.
    hidden_before: string | null;
}

// One negotiation_offers row as the chat needs it (see negotiation.model.ts).
export interface OfferHistoryEntry {
    offer_id: number;
    negotiation_id: number;
    actor_role: 'buyer' | 'seller';
    offered_price: number;
    offered_quantity: number;
    status: string;
}

// Same length as conversations.last_message_preview in the RDS schema.
const PREVIEW_LENGTH = 200;

// The caller's own "deleted this chat" time; $1 is the caller.
const callerHiddenAt = 'CASE WHEN c.buyer_id = $1 THEN c.buyer_hidden_at ELSE c.seller_hidden_at END';

// The thread's latest negotiation, open or closed: the one a thread shows.
const latestNegotiation =
    '(SELECT negotiation_id FROM negotiations WHERE conversation_id = c.conversation_id ORDER BY negotiation_id DESC LIMIT 1)';

// $1 is the caller: it drives is_unread, celebration_pending,
// my_review_rating and my_hidden_at; every other column is the same for
// both parties. [negotiation] picks the negotiation shown: the latest
// unless findById is given one.
const conversationQuery = (negotiation: string = latestNegotiation) => `
    SELECT c.*,
           ${callerHiddenAt} AS my_hidden_at,
           b.first_name || ' ' || b.last_name AS buyer_name,
           s.first_name || ' ' || s.last_name AS seller_name,
           b.profile_photo_key AS buyer_photo, s.profile_photo_key AS seller_photo,
           p.crop_name, p.base_price, p.unit_measurement, p.status AS product_status,
           p.allows_meetup, p.allows_delivery,
           ${farmPickupOpen('p')} AS farm_pickup_available,
           (SELECT pi.image_key FROM product_images pi WHERE pi.product_id = p.product_id ORDER BY pi.display_order LIMIT 1) AS product_image,
           COALESCE(a.city_municipality, 'Philippines') AS seller_location,
           c.last_message_preview AS last_message,
           CASE WHEN c.last_message_at IS NOT NULL
                 AND c.last_message_sender_id <> $1
                 AND c.last_message_at > COALESCE(
                     CASE WHEN c.buyer_id = $1 THEN c.buyer_last_read_at ELSE c.seller_last_read_at END, '-infinity')
                THEN 1 ELSE 0 END AS is_unread,
           n.negotiation_id, n.status AS negotiation_status, n.offered_price, n.offered_quantity,
           n.delivery_method, n.drop_off_center_id, bc.location_name AS center_name, n.courier_name, n.decline_reason,
           n.accepted_by, n.withdrawn_by,
           (SELECT COUNT(*) FROM negotiation_offers wo
            JOIN negotiations wn ON wn.negotiation_id = wo.negotiation_id
            WHERE wn.conversation_id = c.conversation_id AND wo.actor_id = $1 AND wo.status = 'withdrawn') AS my_withdrawals_used,
           CASE WHEN o.order_status = 'delivered'
                 AND (CASE WHEN c.buyer_id = $1 THEN n.buyer_celebrated_at ELSE n.seller_celebrated_at END) IS NULL
                THEN 1 ELSE 0 END AS celebration_pending,
           o.order_id, o.order_status,
           (SELECT r.rating FROM reviews r WHERE r.order_id = o.order_id AND r.reviewer_id = $1) AS my_review_rating,
           (SELECT ROUND(AVG(r.rating), 1) FROM reviews r WHERE r.reviewee_id = c.buyer_id) AS buyer_rating,
           (SELECT COUNT(*) FROM reviews r WHERE r.reviewee_id = c.buyer_id) AS buyer_review_count,
           -- From buyers of their produce only, the same as on the listing
           -- (listingQuery in product.model.ts).
           (SELECT ROUND(AVG(r.rating), 1) FROM reviews r JOIN orders ro ON ro.order_id = r.order_id
            WHERE r.reviewee_id = c.seller_id AND ro.seller_id = c.seller_id AND ro.buyer_id = r.reviewer_id) AS seller_rating,
           (SELECT COUNT(*) FROM reviews r JOIN orders ro ON ro.order_id = r.order_id
            WHERE r.reviewee_id = c.seller_id AND ro.seller_id = c.seller_id AND ro.buyer_id = r.reviewer_id) AS seller_review_count
    FROM conversations c
    JOIN users b ON b.user_id = c.buyer_id
    JOIN users s ON s.user_id = c.seller_id
    JOIN products p ON p.product_id = c.product_id
    -- The seller's farm address, or the one they registered with: the same
    -- place the listing shows (sellerPlaceJoins in product.model.ts).
    LEFT JOIN farmer_profiles fp ON fp.farmer_id = c.seller_id
    LEFT JOIN addresses a ON a.address_id = COALESCE(fp.address_id, s.preferred_address_id)
    LEFT JOIN negotiations n ON n.negotiation_id = ${negotiation} AND n.conversation_id = c.conversation_id
    LEFT JOIN orders o ON o.negotiation_id = n.negotiation_id
    LEFT JOIN bagsakan_centers bc ON bc.center_id = n.drop_off_center_id
`;

function mapConversation(row: Record<string, unknown>): ConversationSummary {
    const num = (value: unknown) => (value === null || value === undefined ? null : Number(value));
    const str = (value: unknown) => (value === null || value === undefined ? null : String(value));
    return {
        conversation_id: Number(row.conversation_id),
        buyer_id: Number(row.buyer_id),
        seller_id: Number(row.seller_id),
        buyer_name: String(row.buyer_name),
        seller_name: String(row.seller_name),
        buyer_photo: typeof row.buyer_photo === 'string' && row.buyer_photo ? fromMediaColumn(row.buyer_photo) : null,
        seller_photo: typeof row.seller_photo === 'string' && row.seller_photo ? fromMediaColumn(row.seller_photo) : null,
        product_id: Number(row.product_id),
        crop_name: String(row.crop_name),
        base_price: Number(row.base_price),
        unit_measurement: String(row.unit_measurement),
        product_status: String(row.product_status),
        allows_meetup: row.allows_meetup !== false,
        allows_delivery: row.allows_delivery !== false,
        farm_pickup_available: row.farm_pickup_available === true,
        product_image: row.product_image === null || row.product_image === undefined ? null : fromMediaColumn(String(row.product_image)),
        seller_location: String(row.seller_location),
        created_at: String(row.created_at),
        last_message: str(row.last_message),
        last_message_at: str(row.last_message_at),
        is_unread: Number(row.is_unread) === 1,
        negotiation_id: num(row.negotiation_id),
        negotiation_status: str(row.negotiation_status),
        offered_price: num(row.offered_price),
        offered_quantity: num(row.offered_quantity),
        delivery_method: str(row.delivery_method),
        drop_off_center_id: num(row.drop_off_center_id),
        center_name: str(row.center_name),
        courier_name: str(row.courier_name),
        decline_reason: str(row.decline_reason),
        withdrawn_by: num(row.withdrawn_by),
        my_withdrawals_used: Number(row.my_withdrawals_used ?? 0),
        withdrawal_limit: maxOfferWithdrawals(),
        accepted_by: num(row.accepted_by),
        celebration_pending: Number(row.celebration_pending) === 1,
        order_id: num(row.order_id),
        order_status: str(row.order_status),
        my_review_rating: num(row.my_review_rating),
        buyer_rating: num(row.buyer_rating),
        buyer_review_count: Number(row.buyer_review_count ?? 0),
        seller_rating: num(row.seller_rating),
        seller_review_count: Number(row.seller_review_count ?? 0),
        // ISO keeps the milliseconds the message cut-off compares on.
        hidden_before: row.my_hidden_at instanceof Date
            ? row.my_hidden_at.toISOString()
            : str(row.my_hidden_at),
    };
}

export const ConversationModel = {
    // [negotiationId], one of this thread's, is shown in place of the latest
    // (the listing page's unfinished deal).
    async findById(conversationId: number, userId: number, negotiationId?: number): Promise<ConversationSummary | undefined> {
        if (!isRowId(conversationId)) return undefined;
        const pinned = negotiationId !== undefined && isRowId(negotiationId);
        // One snapshot for both reads, so the history always matches the
        // status and terms (a withdrawal between them would not).
        const read = await withTransaction(async (client) => {
            const { rows } = await client.query(
                `${conversationQuery(pinned ? '$3::integer' : undefined)} WHERE c.conversation_id = $2`,
                pinned ? [userId, conversationId, negotiationId] : [userId, conversationId],
            );
            if (!rows[0]) return undefined;
            const { rows: history } = await client.query(`
                SELECT o.offer_id, o.negotiation_id, o.actor_role, o.offered_price, o.offered_quantity, o.status
                FROM negotiation_offers o
                JOIN negotiations n ON n.negotiation_id = o.negotiation_id
                WHERE n.conversation_id = $1
                ORDER BY o.offer_id
            `, [conversationId]);
            return { rows, history };
        }, { snapshot: true });
        if (!read) return undefined;
        const { rows, history } = read;
        return {
            ...mapConversation(rows[0]),
            offer_history: history.map((entry) => ({
                offer_id: Number(entry.offer_id),
                negotiation_id: Number(entry.negotiation_id),
                actor_role: entry.actor_role === 'seller' ? 'seller' : 'buyer',
                offered_price: Number(entry.offered_price),
                offered_quantity: Number(entry.offered_quantity),
                status: String(entry.status),
            })),
        };
    },

    // Inbox: every thread the user is on, most recently active first. Threads
    // with no messages yet (created by the Message button, never written to)
    // sort by creation so they still show up. A thread the user deleted is
    // left out until someone writes in it again, the way messaging apps do;
    // one with no messages stays out (created_at is the database's clock, so
    // it is not compared with the app-clock cut-off).
    async findForUser(userId: number): Promise<ConversationSummary[]> {
        const { rows } = await pool.query(`
            ${conversationQuery()}
            WHERE (c.buyer_id = $1 OR c.seller_id = $1)
              AND (${callerHiddenAt} IS NULL OR c.last_message_at > ${callerHiddenAt})
            ORDER BY COALESCE(c.last_message_at, c.created_at) DESC, c.conversation_id DESC
        `, [userId]);
        return rows.map(mapConversation);
    },

    // "Delete chat" for one of the two people: a soft delete. Nothing is
    // removed (the messages stay in DynamoDB, the row and its offers and
    // orders stay here) and the other person still sees the whole thread.
    // The caller's buyer_hidden_at / seller_hidden_at (001_init.sql) is set
    // to now, or to the last message if that is stamped later, so every
    // message so far is behind it. "Now" is the app server's clock, the one
    // that stamps sent_at and last_message_at, not the database's: a
    // database clock running ahead would hide a message sent just after the
    // delete. The inbox then skips the thread until a newer message, and the
    // chat only shows the caller messages after it. Deleting again moves the
    // cut-off up.
    async hideFor(conversationId: number, userId: number): Promise<boolean> {
        const { rowCount } = await pool.query(`
            UPDATE conversations
            SET buyer_hidden_at  = CASE WHEN buyer_id  = $2 THEN GREATEST($3::timestamptz, last_message_at) ELSE buyer_hidden_at END,
                seller_hidden_at = CASE WHEN seller_id = $2 THEN GREATEST($3::timestamptz, last_message_at) ELSE seller_hidden_at END
            WHERE conversation_id = $1 AND (buyer_id = $2 OR seller_id = $2)
        `, [conversationId, userId, new Date().toISOString()]);
        return (rowCount ?? 0) > 0;
    },

    // The thread [buyerId] has on a listing, if any. A listing has one
    // seller, so there is at most one (uq_conversations_thread).
    async findBuyerThreadId(buyerId: number, productId: number): Promise<number | undefined> {
        const { rows } = await pool.query(
            'SELECT conversation_id FROM conversations WHERE buyer_id = $1 AND product_id = $2',
            [buyerId, productId],
        );
        return rows[0] ? Number(rows[0].conversation_id) : undefined;
    },

    async parties(conversationId: number): Promise<{ buyer_id: number; seller_id: number; product_id: number | null } | undefined> {
        const { rows } = await pool.query('SELECT buyer_id, seller_id, product_id FROM conversations WHERE conversation_id = $1', [conversationId]);
        return rows[0];
    },

    // One thread per buyer/seller/product. Offers and the Message button both
    // go through here, and uq_conversations_thread settles two arriving at
    // once, so they can never fork into two conversations.
    async findOrCreate(buyerId: number, sellerId: number, productId: number, q: Queryable = pool): Promise<number> {
        const find = async (): Promise<number | undefined> => {
            const { rows } = await q.query(`
                SELECT conversation_id FROM conversations
                WHERE buyer_id = $1 AND seller_id = $2 AND product_id = $3
            `, [buyerId, sellerId, productId]);
            return rows[0]?.conversation_id;
        };
        const existing = await find();
        if (existing !== undefined) return existing;
        const { rows } = await q.query(`
            INSERT INTO conversations (buyer_id, seller_id, product_id) VALUES ($1, $2, $3)
            ON CONFLICT (buyer_id, seller_id, product_id) DO NOTHING
            RETURNING conversation_id
        `, [buyerId, sellerId, productId]);
        return rows[0]?.conversation_id ?? (await find())!;
    },

    // Inbox preview, updated after each DynamoDB write. The guard keeps a
    // slower, older write from overwriting a newer preview.
    async recordLastMessage(conversationId: number, message: { sender_id: number; content: string; sent_at: string }): Promise<void> {
        await pool.query(`
            UPDATE conversations
            SET last_message_at = $2,
                last_message_sender_id = $3,
                last_message_preview = $4
            WHERE conversation_id = $1
              AND (last_message_at IS NULL OR last_message_at <= $2)
        `, [conversationId, message.sent_at, message.sender_id, message.content.slice(0, PREVIEW_LENGTH)]);
    },

    // Moves the reader's cursor up to the newest message in the thread.
    async markRead(conversationId: number, readerId: number): Promise<boolean> {
        const { rowCount } = await pool.query(`
            UPDATE conversations
            SET buyer_last_read_at  = CASE WHEN buyer_id  = $2 THEN last_message_at ELSE buyer_last_read_at END,
                seller_last_read_at = CASE WHEN seller_id = $2 THEN last_message_at ELSE seller_last_read_at END
            WHERE conversation_id = $1
              AND last_message_at IS NOT NULL
        `, [conversationId, readerId]);
        return (rowCount ?? 0) > 0;
    },
};
