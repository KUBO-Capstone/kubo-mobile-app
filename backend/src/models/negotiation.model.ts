import { isRowId, pool, Queryable, withTransaction } from "#database/pg";
import { ConversationModel } from "#models/conversation.model";
import { DeliveryMethod, FarmPickup, OrderModel } from "#models/order.model";
import { farmPickupOpen, ProductModel } from "#models/product.model";

// Mirrors the CHECK constraint on negotiations.status in database/migrations.
// The status also encodes whose turn it is: 'pending' means the buyer moved
// last and the seller must respond; 'countered' means the seller moved last
// and the buyer must respond. A counter overwrites the terms on the same row.
// 'declined' closes an offer without a deal: one that was turned down or
// withdrawn, or an accepted one that was cancelled before it was ordered
// (that one still has accepted_by set).
export type NegotiationStatus = 'pending' | 'countered' | 'accepted' | 'declined';
export const OPEN_STATUSES: NegotiationStatus[] = ['pending', 'countered'];

// Why a seller turned an offer down, so the buyer knows what to change.
// Mirrors the CHECK constraint on negotiations.decline_reason.
export const DECLINE_REASONS = ['bagsakan_too_far', 'courier_unavailable', 'price_too_low'] as const;
export type DeclineReason = typeof DECLINE_REASONS[number];

// How the produce changes hands, agreed as part of the offer: at a bagsakan
// center (drop_off_center_id), through a courier (courier_name), or at the
// seller's farm ('farm', which needs neither). Offers
// from before migration 006 carry none, and are ordered the old way.
export interface Fulfillment {
    delivery_method: DeliveryMethod;
    drop_off_center_id: number | null;
    courier_name: string | null;
}

export interface NegotiationInput extends Fulfillment {
    product_id: number;
    buyer_id: number;
    seller_id: number;
    offered_price: number;
    offered_quantity: number;
}

export interface Negotiation {
    negotiation_id: number;
    conversation_id: number;
    product_id: number;
    buyer_id: number;
    seller_id: number;
    offered_price: number;
    offered_quantity: number;
    status: NegotiationStatus;
    created_at: string;
    crop_name: string;
    unit_measurement: string;
    base_price: number;
    product_status: string;
    allows_meetup: boolean;
    allows_delivery: boolean;
    // Whether the listing can be picked up at the seller's farm right now
    // (ProductListing.farm_pickup_available).
    farm_pickup_available: boolean;
    accepted_by: number | null;
    // Stock this offer is holding off the listing: only for an accepted
    // offer from before migration 006 that has not been ordered yet. Offers
    // with fulfillment terms are ordered the moment they are accepted, and
    // the order holds the stock.
    reserved_quantity: number | null;
    delivery_method: DeliveryMethod | null;
    drop_off_center_id: number | null;
    center_name: string | null;
    courier_name: string | null;
    decline_reason: DeclineReason | null;
    // The negotiation_offers entry for the terms on the table while it is
    // open; null once it is closed (and on rows from before migration 012).
    active_offer_id: number | null;
    // Who withdrew it when a withdrawal closed it; null otherwise.
    withdrawn_by: number | null;
    buyer_name: string;
    seller_name: string;
}

// One offer or counter on a negotiation, as kept in negotiation_offers. The
// chat draws each offer card with what became of its offer.
export type OfferStepStatus = 'active' | 'superseded' | 'withdrawn' | 'accepted' | 'declined';
export interface OfferStep {
    offer_id: number;
    negotiation_id: number;
    actor_id: number | null;
    actor_role: 'buyer' | 'seller';
    offered_price: number;
    offered_quantity: number;
    status: OfferStepStatus;
    created_at: string;
}

// Why a withdrawal wrote nothing.
//   changed   - the offer is no longer what the caller checked
//   not_yours - the offer on the table is the other person's to accept or decline
//   limit     - the caller has used up their withdrawals on this listing
export type WithdrawRefusal = 'changed' | 'not_yours' | 'limit';
export type WithdrawResult =
    | {
        negotiation: Negotiation;
        // The offer or counter that was taken back, and whether an earlier
        // offer went back on the table (false: nothing before it, so the
        // negotiation closed).
        withdrawn: OfferStep;
        restored: boolean;
        withdrawals_used: number;
        refused?: undefined;
    }
    | { refused: WithdrawRefusal; withdrawals_used?: number; negotiation?: undefined };

// Why an accept or a cancel wrote nothing.
//   changed            - the offer is no longer what the caller checked
//   unavailable        - the listing was removed or has less stock left than the offer
//   method_unavailable - the seller turned the agreed delivery method off, or
//                        (farm pickup) their farm is no longer verified
//   ordered            - the deal already has an order, which is cancelled instead
//   account_closed     - the buyer or the seller has deleted their account
export type DealRefusal = 'changed' | 'unavailable' | 'method_unavailable' | 'ordered' | 'account_closed';
export type DealResult =
    | { negotiation: Negotiation; order_id?: number; refused?: undefined }
    | { negotiation?: undefined; order_id?: undefined; refused: DealRefusal };

const negotiationQuery = `
    SELECT n.*,
           p.crop_name, p.unit_measurement, p.base_price, p.status AS product_status,
           p.allows_meetup, p.allows_delivery,
           ${farmPickupOpen('p')} AS farm_pickup_available,
           c.location_name AS center_name,
           (SELECT o.offer_id FROM negotiation_offers o
            WHERE o.negotiation_id = n.negotiation_id AND o.status = 'active') AS active_offer_id,
           b.first_name || ' ' || b.last_name AS buyer_name,
           s.first_name || ' ' || s.last_name AS seller_name
    FROM negotiations n
    JOIN products p ON p.product_id = n.product_id
    JOIN users b ON b.user_id = n.buyer_id
    JOIN users s ON s.user_id = n.seller_id
    LEFT JOIN bagsakan_centers c ON c.center_id = n.drop_off_center_id
`;

const num = (value: unknown): number | null => (value === null || value === undefined ? null : Number(value));
const str = (value: unknown): string | null => (value === null || value === undefined || value === '' ? null : String(value));

function mapNegotiation(row: Record<string, unknown>): Negotiation {
    return {
        negotiation_id: Number(row.negotiation_id),
        conversation_id: Number(row.conversation_id),
        product_id: Number(row.product_id),
        buyer_id: Number(row.buyer_id),
        seller_id: Number(row.seller_id),
        offered_price: Number(row.offered_price),
        offered_quantity: Number(row.offered_quantity),
        status: String(row.status) as NegotiationStatus,
        created_at: String(row.created_at),
        crop_name: String(row.crop_name),
        unit_measurement: String(row.unit_measurement),
        base_price: Number(row.base_price),
        product_status: String(row.product_status),
        allows_meetup: row.allows_meetup !== false,
        allows_delivery: row.allows_delivery !== false,
        farm_pickup_available: row.farm_pickup_available === true,
        accepted_by: num(row.accepted_by),
        reserved_quantity: num(row.reserved_quantity),
        delivery_method: str(row.delivery_method) as DeliveryMethod | null,
        drop_off_center_id: num(row.drop_off_center_id),
        center_name: str(row.center_name),
        courier_name: str(row.courier_name),
        decline_reason: str(row.decline_reason) as DeclineReason | null,
        active_offer_id: num(row.active_offer_id),
        withdrawn_by: num(row.withdrawn_by),
        buyer_name: String(row.buyer_name),
        seller_name: String(row.seller_name),
    };
}

function mapOfferStep(row: Record<string, unknown>): OfferStep {
    return {
        offer_id: Number(row.offer_id),
        negotiation_id: Number(row.negotiation_id),
        actor_id: num(row.actor_id),
        actor_role: row.actor_role === 'seller' ? 'seller' : 'buyer',
        offered_price: Number(row.offered_price),
        offered_quantity: Number(row.offered_quantity),
        status: String(row.status) as OfferStepStatus,
        created_at: String(row.created_at),
    };
}

// Puts the terms now on the negotiations row into the history as the offer
// on the table, made by [actorId]. Called in the transaction that wrote them.
const recordStep = async (q: Queryable, negotiationId: number, actorId: number): Promise<void> => {
    await q.query(`
        INSERT INTO negotiation_offers (negotiation_id, actor_id, actor_role, offered_price, offered_quantity,
                                        delivery_method, drop_off_center_id, courier_name, status)
        SELECT negotiation_id, $2, CASE WHEN buyer_id = $2 THEN 'buyer' ELSE 'seller' END,
               offered_price, offered_quantity, delivery_method, drop_off_center_id, courier_name, 'active'
        FROM negotiations WHERE negotiation_id = $1
    `, [negotiationId, actorId]);
};

// Closes the offer on the table as [status] (a counter replaced it, it was
// accepted or declined). closed_at stays when it was first answered: an
// offer put back on the table by a withdrawn counter keeps that time, which
// SellerStatsModel measures reply times by.
const closeActiveStep = async (q: Queryable, negotiationId: number, status: Exclude<OfferStepStatus, 'active'>): Promise<void> => {
    await q.query(
        `UPDATE negotiation_offers SET status = $2, closed_at = COALESCE(closed_at, now()) WHERE negotiation_id = $1 AND status = 'active'`,
        [negotiationId, status]);
};

// What an accept or a withdrawal was checked against. [offer_id] is the
// history entry the person confirmed, which the app sends: the same terms can
// come back as a different offer (withdrawn, then countered again), and
// only the one they saw may be taken. Left out by older apps.
export type ExpectedOffer = Pick<Negotiation, 'status' | 'offered_price' | 'offered_quantity'> & { offer_id?: number };

// With the negotiation row locked, so no counter or withdrawal can slip in,
// is [offerId] still the offer on the table? True when none was given.
const isStillOnTable = async (q: Queryable, negotiationId: number, offerId: number | undefined): Promise<boolean> => {
    if (offerId === undefined) return true;
    const { rows } = await q.query(
        `SELECT 1 FROM negotiation_offers WHERE negotiation_id = $1 AND offer_id = $2 AND status = 'active'`,
        [negotiationId, offerId]);
    return rows.length > 0;
};

export const NegotiationModel = {
    async findById(negotiationId: number, q: Queryable = pool): Promise<Negotiation | undefined> {
        if (!isRowId(negotiationId)) return undefined;
        const { rows } = await q.query(`${negotiationQuery} WHERE n.negotiation_id = $1`, [negotiationId]);
        return rows[0] ? mapNegotiation(rows[0]) : undefined;
    },

    // Every negotiation the user is a party to, newest first. `role` narrows
    // to one side so the app can render "received" and "sent" tabs.
    async findForUser(userId: number, role?: 'buyer' | 'seller', status?: NegotiationStatus): Promise<Negotiation[]> {
        const conditions = role === 'buyer'
            ? ['n.buyer_id = $1']
            : role === 'seller'
                ? ['n.seller_id = $1']
                : ['(n.buyer_id = $1 OR n.seller_id = $1)'];
        const params: unknown[] = [userId];
        if (status) {
            params.push(status);
            conditions.push(`n.status = $${params.length}`);
        }
        const { rows } = await pool.query(`${negotiationQuery} WHERE ${conditions.join(' AND ')} ORDER BY n.negotiation_id DESC`, params);
        return rows.map(mapNegotiation);
    },

    // A buyer holds at most one open offer per listing; the controller turns
    // a hit here into a 409 (and uq_negotiations_open_offer catches a race).
    async findOpenForBuyer(buyerId: number, productId: number): Promise<Negotiation | undefined> {
        const { rows } = await pool.query(`${negotiationQuery} WHERE n.buyer_id = $1 AND n.product_id = $2 AND n.status IN ('pending', 'countered')`,
            [buyerId, productId]);
        return rows[0] ? mapNegotiation(rows[0]) : undefined;
    },

    // The buyer's deal on a listing that is still under way: an accepted
    // offer whose order is not yet received or cancelled, or (from before
    // offers carried the handover) one with no order yet. A buyer has one
    // deal per listing at a time, so the controller refuses a new offer
    // while there is one. No race: the buyer's open offer blocks a new one
    // until it is accepted, and accepting writes the order in the same
    // transaction, so this always sees it.
    async findUnfinishedDealForBuyer(buyerId: number, productId: number): Promise<{ negotiation_id: number; order_id: number | null } | undefined> {
        const { rows } = await pool.query(`
            SELECT n.negotiation_id, o.order_id
            FROM negotiations n
            LEFT JOIN orders o ON o.negotiation_id = n.negotiation_id
            WHERE n.buyer_id = $1 AND n.product_id = $2 AND n.status = 'accepted'
              AND (o.order_id IS NULL OR o.order_status IN ('pending', 'in transit'))
            ORDER BY n.negotiation_id DESC
            LIMIT 1
        `, [buyerId, productId]);
        if (!rows[0]) return undefined;
        return { negotiation_id: Number(rows[0].negotiation_id), order_id: rows[0].order_id === null ? null : Number(rows[0].order_id) };
    },

    // An offer always lives inside the buyer/seller thread for that listing
    // (negotiations.conversation_id is NOT NULL), so the chat screen can show
    // it as the first message the way Carousell does. Read back inside the
    // transaction, so the offer event records these terms even if the seller
    // counters the moment it commits.
    async create(input: NegotiationInput): Promise<Negotiation> {
        return withTransaction(async (client) => {
            const conversationId = await ConversationModel.findOrCreate(input.buyer_id, input.seller_id, input.product_id, client);

            const { rows: [row] } = await client.query(`
                INSERT INTO negotiations (conversation_id, product_id, buyer_id, seller_id, offered_price, offered_quantity,
                                          delivery_method, drop_off_center_id, courier_name)
                VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
                RETURNING negotiation_id
            `, [conversationId, input.product_id, input.buyer_id, input.seller_id, input.offered_price, input.offered_quantity,
                input.delivery_method, input.drop_off_center_id, input.courier_name]);
            await recordStep(client, Number(row.negotiation_id), input.buyer_id);
            return (await NegotiationModel.findById(Number(row.negotiation_id), client)) as Negotiation;
        });
    },

    // A decline only moves the status (and records why); a counter also
    // rewrites the terms: the price, the quantity, and how the produce
    // changes hands. Applies only while the offer is still exactly what the
    // caller checked: same status and same terms. The status alone is not
    // enough, since a counter and a counter back return it to the same
    // status with other terms. Undefined means the offer changed meanwhile
    // and nothing was written. The result is read while the row is still
    // locked, so it is this change and not a later one. The offer history
    // follows in the same transaction: a counter replaces the offer on the
    // table with a new entry made by [actorId]; a decline closes it.
    async update(
        negotiationId: number,
        expected: Pick<Negotiation, 'status' | 'offered_price' | 'offered_quantity'>,
        changes: {
            actorId: number;
            status: 'pending' | 'countered' | 'declined';
            offered_price?: number;
            offered_quantity?: number;
            fulfillment?: Fulfillment;
            decline_reason?: DeclineReason | null;
        },
    ): Promise<Negotiation | undefined> {
        return withTransaction(async (client) => {
            const fulfillment = changes.fulfillment;
            const { rowCount } = await client.query(`
                UPDATE negotiations
                SET status = $3,
                    offered_price = COALESCE($4, offered_price),
                    offered_quantity = COALESCE($5, offered_quantity),
                    delivery_method = CASE WHEN $8 THEN $9 ELSE delivery_method END,
                    drop_off_center_id = CASE WHEN $8 THEN $10 ELSE drop_off_center_id END,
                    courier_name = CASE WHEN $8 THEN $11 ELSE courier_name END,
                    decline_reason = $12
                WHERE negotiation_id = $1 AND status = $2 AND offered_price = $6 AND offered_quantity = $7
            `, [negotiationId, expected.status, changes.status, changes.offered_price ?? null, changes.offered_quantity ?? null,
                expected.offered_price, expected.offered_quantity,
                fulfillment !== undefined, fulfillment?.delivery_method ?? null, fulfillment?.drop_off_center_id ?? null, fulfillment?.courier_name ?? null,
                changes.decline_reason ?? null]);
            if (!rowCount) return undefined;
            if (changes.status === 'declined') {
                await closeActiveStep(client, negotiationId, 'declined');
            } else {
                await closeActiveStep(client, negotiationId, 'superseded');
                await recordStep(client, negotiationId, changes.actorId);
            }
            return NegotiationModel.findById(negotiationId, client);
        });
    },

    // The person who made the offer on the table takes it back. Only that
    // entry is marked withdrawn: the offer before it (the other side's)
    // goes back on the table, with the turn back to whoever withdrew, so the
    // negotiation carries on from the last offer still standing. With no
    // offer before it (a buyer's first offer), the negotiation closes.
    // Each person gets [limit] withdrawals per thread; the negotiation row
    // is locked while they are counted, so two taps cannot both get through.
    async withdraw(
        negotiationId: number,
        expected: ExpectedOffer,
        actorId: number,
        limit: number,
    ): Promise<WithdrawResult> {
        return withTransaction(async (client) => {
            const { rows: [current] } = await client.query(`
                SELECT conversation_id, buyer_id, seller_id, status FROM negotiations
                WHERE negotiation_id = $1 AND status = $2 AND offered_price = $3 AND offered_quantity = $4
                FOR UPDATE
            `, [negotiationId, expected.status, expected.offered_price, expected.offered_quantity]);
            if (!current || !(await isStillOnTable(client, negotiationId, expected.offer_id))) return { refused: 'changed' };
            // 'pending' waits on the seller, so the buyer made the offer on
            // the table; 'countered' the seller.
            const madeBy = current.status === 'pending' ? Number(current.buyer_id) : Number(current.seller_id);
            if (madeBy !== actorId) return { refused: 'not_yours' };

            const used = await NegotiationModel.withdrawalsUsed(Number(current.conversation_id), actorId, client);
            if (used >= limit) return { refused: 'limit', withdrawals_used: used };

            let { rows: [active] } = await client.query(
                `SELECT * FROM negotiation_offers WHERE negotiation_id = $1 AND status = 'active' FOR UPDATE`, [negotiationId]);
            if (!active) {
                // An offer made before the history existed: put it in, so the
                // withdrawal counts and shows like any other.
                await recordStep(client, negotiationId, actorId);
                ({ rows: [active] } = await client.query(
                    `SELECT * FROM negotiation_offers WHERE negotiation_id = $1 AND status = 'active' FOR UPDATE`, [negotiationId]));
            }
            await client.query(
                `UPDATE negotiation_offers SET status = 'withdrawn', closed_at = now() WHERE offer_id = $1`, [active.offer_id]);

            const { rows: [previous] } = await client.query(`
                SELECT * FROM negotiation_offers
                WHERE negotiation_id = $1 AND status = 'superseded' AND offer_id < $2
                ORDER BY offer_id DESC LIMIT 1
                FOR UPDATE
            `, [negotiationId, active.offer_id]);
            if (previous) {
                // Back on the table; closed_at keeps when it was first answered.
                await client.query(`UPDATE negotiation_offers SET status = 'active' WHERE offer_id = $1`, [previous.offer_id]);
                await client.query(`
                    UPDATE negotiations
                    SET status = CASE WHEN $2 = 'buyer' THEN 'pending' ELSE 'countered' END,
                        offered_price = $3, offered_quantity = $4,
                        delivery_method = $5, drop_off_center_id = $6, courier_name = $7,
                        decline_reason = NULL
                    WHERE negotiation_id = $1
                `, [negotiationId, previous.actor_role, previous.offered_price, previous.offered_quantity,
                    previous.delivery_method, previous.drop_off_center_id, previous.courier_name]);
            } else {
                await client.query(
                    `UPDATE negotiations SET status = 'declined', decline_reason = NULL, withdrawn_by = $2 WHERE negotiation_id = $1`,
                    [negotiationId, actorId]);
            }
            const { rows: [withdrawn] } = await client.query('SELECT * FROM negotiation_offers WHERE offer_id = $1', [active.offer_id]);
            return {
                negotiation: (await NegotiationModel.findById(negotiationId, client)) as Negotiation,
                withdrawn: mapOfferStep(withdrawn),
                restored: previous !== undefined,
                withdrawals_used: used + 1,
            };
        });
    },

    // How many offers or counters [actorId] has withdrawn in this thread
    // (one buyer, one seller, one listing).
    async withdrawalsUsed(conversationId: number, actorId: number, q: Queryable = pool): Promise<number> {
        const { rows: [row] } = await q.query(`
            SELECT COUNT(*)::int AS used
            FROM negotiation_offers o
            JOIN negotiations n ON n.negotiation_id = o.negotiation_id
            WHERE n.conversation_id = $1 AND o.actor_id = $2 AND o.status = 'withdrawn'
        `, [conversationId, actorId]);
        return Number(row?.used ?? 0);
    },

    // Every offer and counter made in a thread, oldest first, so the chat can
    // label each offer card (replaced, withdrawn, accepted...).
    async historyForConversation(conversationId: number): Promise<OfferStep[]> {
        const { rows } = await pool.query(`
            SELECT o.* FROM negotiation_offers o
            JOIN negotiations n ON n.negotiation_id = o.negotiation_id
            WHERE n.conversation_id = $1
            ORDER BY o.offer_id
        `, [conversationId]);
        return rows.map(mapOfferStep);
    },

    // Closes the deal. The agreed quantity comes off the listing in the same
    // transaction, so the listing shows what is left from that moment and a
    // seller cannot accept more than they have. An offer that says how the
    // produce changes hands becomes an order right here, with those terms
    // locked in; an older offer without them keeps holding the stock
    // (reserved_quantity) until the buyer places the order. Like update(),
    // it only applies to the offer the caller checked. Nothing is written
    // unless every check passes: the offer row is locked while it is
    // compared, and the stock is only taken if it is there.
    async accept(
        negotiationId: number,
        expected: ExpectedOffer,
        acceptedBy: number,
    ): Promise<DealResult> {
        return withTransaction(async (client) => {
            const { rows: [offer] } = await client.query(`
                SELECT product_id, buyer_id, seller_id, offered_price, offered_quantity,
                       delivery_method, drop_off_center_id, courier_name
                FROM negotiations
                WHERE negotiation_id = $1 AND status = $2 AND offered_price = $3 AND offered_quantity = $4
                FOR UPDATE
            `, [negotiationId, expected.status, expected.offered_price, expected.offered_quantity]);
            if (!offer || !(await isStillOnTable(client, negotiationId, expected.offer_id))) return { refused: 'changed' };

            const method = offer.delivery_method as DeliveryMethod | null;
            // An order needs both accounts (OrderModel.participantsActive).
            if (method && !(await OrderModel.participantsActive(client, Number(offer.buyer_id), Number(offer.seller_id)))) {
                return { refused: 'account_closed' };
            }
            if (method) {
                // The listing row is locked here, and stays so through takeStock.
                const { rows: [product] } = await client.query(`
                    SELECT p.allows_meetup, p.allows_delivery, ${farmPickupOpen('p')} AS farm_pickup
                    FROM products p WHERE p.product_id = $1 AND p.status <> 'delisted' FOR UPDATE
                `, [offer.product_id]);
                if (!product) return { refused: 'unavailable' };
                const allowed = method === 'meetup' ? product.allows_meetup !== false
                    : method === 'farm' ? product.farm_pickup === true
                    : product.allows_delivery !== false;
                if (!allowed) return { refused: 'method_unavailable' };
            }
            // A farm pickup order records the farm the offer was accepted for.
            let pickup: FarmPickup | undefined;
            if (method === 'farm') {
                pickup = await OrderModel.lockFarmPickup(client, Number(offer.seller_id));
                if (!pickup) return { refused: 'method_unavailable' };
            }
            if (!(await ProductModel.takeStock(client, Number(offer.product_id), Number(offer.offered_quantity)))) {
                return { refused: 'unavailable' };
            }

            let orderId: number | undefined;
            if (method) {
                orderId = await OrderModel.insert(client, {
                    negotiation_id: negotiationId,
                    buyer_id: Number(offer.buyer_id),
                    seller_id: Number(offer.seller_id),
                    product_id: Number(offer.product_id),
                    quantity: Number(offer.offered_quantity),
                    negotiated_price: Number(offer.offered_price),
                    delivery_method: method,
                    drop_off_center_id: num(offer.drop_off_center_id),
                    courier_name: str(offer.courier_name),
                    pickup,
                });
            }
            // With an order, the order holds the stock; without one, the offer does.
            await client.query(`
                UPDATE negotiations
                SET status = 'accepted', accepted_by = $2, decline_reason = NULL,
                    reserved_quantity = CASE WHEN $3 THEN NULL ELSE offered_quantity END
                WHERE negotiation_id = $1
            `, [negotiationId, acceptedBy, orderId !== undefined]);
            await closeActiveStep(client, negotiationId, 'accepted');
            return { negotiation: (await NegotiationModel.findById(negotiationId, client)) as Negotiation, order_id: orderId };
        });
    },

    // Either side calls off an accepted deal that has not been ordered yet,
    // and the stock it was holding goes back on the listing. Once there is an
    // order, the order is what gets cancelled (OrderModel.cancel), so this
    // refuses. The offer row is locked first: an order being placed for it at
    // the same moment waits, then finds the deal gone.
    async cancelDeal(negotiationId: number): Promise<DealResult> {
        return withTransaction(async (client) => {
            const { rows: [deal] } = await client.query(`
                SELECT product_id, reserved_quantity FROM negotiations
                WHERE negotiation_id = $1 AND status = 'accepted'
                FOR UPDATE
            `, [negotiationId]);
            if (!deal) return { refused: 'changed' };
            const { rowCount: ordered } = await client.query('SELECT 1 FROM orders WHERE negotiation_id = $1', [negotiationId]);
            if (ordered) return { refused: 'ordered' };

            await client.query(`UPDATE negotiations SET status = 'declined', reserved_quantity = NULL WHERE negotiation_id = $1`, [negotiationId]);
            if (deal.reserved_quantity !== null) {
                await ProductModel.returnStock(client, Number(deal.product_id), Number(deal.reserved_quantity));
            }
            return { negotiation: (await NegotiationModel.findById(negotiationId, client)) as Negotiation };
        });
    },

    // Records that one side has seen the "deal closed" screen, which shows
    // once the buyer has confirmed receipt. Only the first call counts, so a
    // second device does not move the timestamp.
    async markCelebrated(negotiationId: number, side: 'buyer' | 'seller'): Promise<void> {
        const column = side === 'buyer' ? 'buyer_celebrated_at' : 'seller_celebrated_at';
        await pool.query(`UPDATE negotiations SET ${column} = COALESCE(${column}, now()) WHERE negotiation_id = $1`, [negotiationId]);
    },
};
