import { Request, Response } from "express";
import { accountClosedMessage, DeliveryMethod, maxHandoverPhotos, Order, OrderModel, OrderStatus } from "#models/order.model";
import { UserModel } from "#models/user.model";
import { readStoredImages } from "#controllers/upload.controller";
import { NegotiationModel } from "#models/negotiation.model";
import { ProductListing, ProductModel } from "#models/product.model";
import { BagsakanModel } from "#models/bagsakan.model";
import { COURIERS, isCourier } from "#models/fulfillment.model";
import { ReviewModel } from "#models/review.model";
import { authUserId } from "#middleware/auth.middleware";
import { sendChatMessage } from "#services/chat.service";
import { isUniqueViolation } from "#database/pg";
import { PlaceModel } from "#models/place.model";
import { tripBetween } from "#services/trip-estimate";
import { reportError } from "#services/error-report.service";

// Mounted behind requireAuth: the acting user is always authUserId(res).

const statuses = new Set<string>(['pending', 'in transit', 'delivered', 'cancelled']);
const methods = new Set<string>(['courier', 'meetup', 'farm']);
const actions = new Set<string>(['ship', 'deliver', 'cancel']);

const readId = (value: unknown): number | undefined => {
    const n = Number(value);
    return Number.isInteger(n) && n > 0 ? n : undefined;
};

const readText = (value: unknown): string => (typeof value === 'string' ? value.trim() : '');

// Why the listing cannot take this order, or undefined if it can.
// OrderModel.create checks the same things again inside its transaction.
// `stockHeld` is true when the accepted offer already took its quantity off
// the listing; only an offer accepted before holds existed still needs the
// stock to be there now.
const listingProblem = (product: ProductListing | undefined, method: string, quantity: number, stockHeld: boolean): string | undefined => {
    if (!product || product.status === 'delisted') return 'This listing has been removed';
    if (method === 'meetup' && !product.allows_meetup) return 'This seller does not offer bagsakan center pickup for this listing';
    if (method === 'courier' && !product.allows_delivery) return 'This seller does not offer courier delivery for this listing';
    if (method === 'farm' && !product.farm_pickup_available) return 'This seller does not offer pickup at their farm for this listing';
    if (!stockHeld && quantity > product.available_quantity) return `Only ${product.available_quantity} ${product.unit_measurement} left on this listing`;
    return undefined;
};

const formatAmount = (value: number): string =>
    Number.isInteger(value) ? String(value) : value.toFixed(2);

// Order steps show up in the buyer/seller thread next to the offer events,
// so the chat stays the one place that tells the whole story of a deal.
// The order row is already committed by the time this runs, so a failed
// DynamoDB write is logged rather than failing the request.
const recordOrderEvent = async (order: Order, actorId: number, content: string): Promise<void> => {
    try {
        await sendChatMessage({
            conversation_id: order.conversation_id,
            sender_id: actorId,
            content,
            message_type: 'order',
            negotiation_id: order.negotiation_id,
            order_id: order.order_id,
        });
    } catch (error) {
        console.error(`Could not record event for order ${order.order_id}:`, error);
        reportError('Order update missing from the chat', error);
    }
};

const describeHandover = (order: Order): string =>
    order.delivery_method === 'meetup' ? `pickup at ${order.center_name ?? 'a bagsakan center'}`
        : order.delivery_method === 'farm' ? "pickup at the seller's farm"
        : 'courier delivery';

// Orders as the viewer sees them: each plus the review they wrote and the
// one the other party wrote about them, null until written. One reviews
// query covers the whole list.
const presentAll = async (orders: Order[], viewerId: number) => {
    const reviews = await ReviewModel.findForOrders(orders.map((order) => order.order_id));
    const reviewBy = (orderId: number, reviewerId: number) =>
        reviews.find((review) => review.order_id === orderId && review.reviewer_id === reviewerId) ?? null;
    return orders.map((order) => {
        const otherId = order.buyer_id === viewerId ? order.seller_id : order.buyer_id;
        return { ...order, my_review: reviewBy(order.order_id, viewerId), their_review: reviewBy(order.order_id, otherId) };
    });
};

// One order, as GET /orders/:id and every action answer with it, so the page
// that shows the answer keeps everything GET gave it. Adds about how far
// apart the buyer and seller are; null when either town is unknown.
const present = async (order: Order, viewerId: number) => {
    const [[shown], buyerPoint, sellerPoint] = await Promise.all([
        presentAll([order], viewerId),
        PlaceModel.homePoint(order.buyer_id),
        PlaceModel.sellerPoint(order.seller_id),
    ]);
    return { ...shown, trip_estimate: tripBetween(buyerPoint, sellerPoint) };
};

// Someone acted on the order between our read and our write (the other
// party, or a second tap), so it is no longer in the state that was checked.
const changedMeanwhile = (res: Response): void => {
    res.status(409).json({ success: false, message: 'This order was just updated. Refresh to see its status.' });
};

export const getOrders = async (req: Request, res: Response): Promise<void> => {
    const userId = authUserId(res);
    const role = req.query.role === 'buyer' || req.query.role === 'seller' ? req.query.role : undefined;
    const status = typeof req.query.status === 'string' && statuses.has(req.query.status)
        ? (req.query.status as OrderStatus)
        : undefined;
    res.json({ success: true, data: await presentAll(await OrderModel.findForUser(userId, role, status), userId) });
};

export const getOrder = async (req: Request, res: Response): Promise<void> => {
    const userId = authUserId(res);
    const order = await OrderModel.findById(Number(req.params.id));
    if (!order) {
        res.status(404).json({ success: false, message: 'Order not found' });
        return;
    }
    if (order.buyer_id !== userId && order.seller_id !== userId) {
        res.status(403).json({ success: false, message: 'You are not part of this order' });
        return;
    }
    res.json({ success: true, data: await present(order, userId) });
};

// Buyer turns an accepted offer into an order by choosing how to get the
// produce: collect it at a bagsakan center or the seller's farm, or have it
// couriered.
export const createOrder = async (req: Request, res: Response): Promise<void> => {
    const buyerId = authUserId(res);
    const negotiationId = readId(req.body.negotiation_id);
    const method = readText(req.body.delivery_method);
    if (!negotiationId || !methods.has(method)) {
        res.status(400).json({ success: false, message: 'negotiation_id and a delivery_method of meetup, farm or courier are required' });
        return;
    }

    const negotiation = await NegotiationModel.findById(negotiationId);
    if (!negotiation) {
        res.status(404).json({ success: false, message: 'Offer not found' });
        return;
    }
    if (negotiation.buyer_id !== buyerId) {
        res.status(403).json({ success: false, message: 'Only the buyer can place this order' });
        return;
    }
    if (negotiation.status !== 'accepted') {
        res.status(409).json({ success: false, message: 'Only an accepted offer can be ordered' });
        return;
    }
    const alreadyOrdered = () => res.status(409).json({ success: false, message: 'This offer has already been ordered' });
    if (await OrderModel.findByNegotiation(negotiationId)) {
        alreadyOrdered();
        return;
    }

    const stockHeld = negotiation.reserved_quantity !== null;
    const problem = listingProblem(await ProductModel.findById(negotiation.product_id), method, negotiation.offered_quantity, stockHeld);
    if (problem) {
        res.status(409).json({ success: false, message: problem });
        return;
    }

    let centerId: number | null = null;
    if (method === 'meetup') {
        centerId = readId(req.body.drop_off_center_id) ?? null;
        if (!centerId) {
            res.status(400).json({ success: false, message: 'Pick a bagsakan center for pickup' });
            return;
        }
        if (!(await BagsakanModel.findById(centerId))) {
            res.status(404).json({ success: false, message: 'Bagsakan center not found' });
            return;
        }
    }

    let order: Order | undefined;
    try {
        order = await OrderModel.create({
            negotiation_id: negotiationId,
            buyer_id: buyerId,
            seller_id: negotiation.seller_id,
            product_id: negotiation.product_id,
            quantity: negotiation.offered_quantity,
            negotiated_price: negotiation.offered_price,
            delivery_method: method as DeliveryMethod,
            drop_off_center_id: centerId,
        });
    } catch (error) {
        // A second tap that raced past the "already ordered" check.
        if (isUniqueViolation(error)) {
            alreadyOrdered();
            return;
        }
        throw error;
    }
    if (!order) {
        // Something moved after the checks above: the seller deleted their
        // account, the other side cancelled the deal, or the seller delisted
        // the listing or turned this method off (or, for an offer from before
        // stock holds, the stock went).
        if (!(await UserModel.isActive(negotiation.seller_id))) {
            res.status(409).json({ success: false, message: accountClosedMessage });
            return;
        }
        const latest = await NegotiationModel.findById(negotiationId);
        if (latest?.status !== 'accepted') {
            res.status(409).json({ success: false, message: 'This deal was just cancelled' });
            return;
        }
        const changed = listingProblem(await ProductModel.findById(negotiation.product_id), method, negotiation.offered_quantity, stockHeld);
        res.status(409).json({ success: false, message: changed ?? 'This listing just changed. Refresh and try again.' });
        return;
    }
    await recordOrderEvent(
        order,
        buyerId,
        `Placed order #${order.order_id}: ${formatAmount(order.quantity)} ${order.unit_measurement} for PHP ${formatAmount(order.total_amount)}, ${describeHandover(order)}`,
    );
    res.status(201).json({ success: true, data: await present(order, buyerId) });
};

// Runs before a handover photo upload, so nothing reaches S3 unless the
// caller is the seller of an order that has not left their hands yet.
export const requireShippableOrder = async (req: Request, res: Response, next: () => void): Promise<void> => {
    const order = await OrderModel.findById(readId(req.params.id) ?? 0);
    if (!order) {
        res.status(404).json({ success: false, message: 'Order not found' });
        return;
    }
    if (order.seller_id !== authUserId(res)) {
        res.status(403).json({ success: false, message: 'Only the seller can add handover photos' });
        return;
    }
    if (order.order_status !== 'pending') {
        res.status(409).json({ success: false, message: `This order is already ${order.order_status}` });
        return;
    }
    next();
};

// POST /orders/:id/handover/photos - stores photos of the produce being
// handed over and returns their paths, in upload order, for the ship
// action's photos field.
export const uploadHandoverPhotos = async (_req: Request, res: Response): Promise<void> => {
    const images: string[] = res.locals.uploadedImages ?? [];
    if (images.length === 0) {
        res.status(400).json({ success: false, message: 'Add a JPG, PNG, or WebP photo' });
        return;
    }
    res.status(201).json({ success: true, data: { images } });
};

// Seller moves it out the door, buyer confirms it arrived, either side can
// cancel while nothing has moved yet.
export const updateOrder = async (req: Request, res: Response): Promise<void> => {
    const userId = authUserId(res);
    const action = readText(req.body.action);
    if (!actions.has(action)) {
        res.status(400).json({ success: false, message: 'An action of ship, deliver, or cancel are required' });
        return;
    }

    const order = await OrderModel.findById(Number(req.params.id));
    if (!order) {
        res.status(404).json({ success: false, message: 'Order not found' });
        return;
    }
    const isBuyer = order.buyer_id === userId;
    const isSeller = order.seller_id === userId;
    if (!isBuyer && !isSeller) {
        res.status(403).json({ success: false, message: 'You are not part of this order' });
        return;
    }

    if (action === 'cancel') {
        if (order.order_status !== 'pending') {
            res.status(409).json({ success: false, message: `An order that is ${order.order_status} can no longer be cancelled` });
            return;
        }
        const cancelled = await OrderModel.cancel(order.order_id);
        if (!cancelled) {
            changedMeanwhile(res);
            return;
        }
        await recordOrderEvent(cancelled, userId, `Cancelled order #${order.order_id}`);
        res.json({ success: true, data: await present(cancelled, userId) });
        return;
    }

    if (action === 'ship') {
        if (!isSeller) {
            res.status(403).json({ success: false, message: 'Only the seller can mark an order as on its way' });
            return;
        }
        // Once handed over, the courier (and the rest of the handover) is
        // locked: this is the only write, and it needs a pending order.
        if (order.order_status !== 'pending') {
            res.status(409).json({
                success: false,
                message: order.order_status === 'in transit'
                    ? 'This order was already handed over. Its courier can no longer be changed.'
                    : `This order is already ${order.order_status}`,
            });
            return;
        }
        // A courier order goes with one of the couriers Kubo works with:
        // the one agreed in the offer, unless the seller picks another from
        // the same list. Free text is refused. The tracking number stays
        // optional; the seller may send the tracking link in the chat.
        const sentCourier = order.delivery_method === 'courier' ? readText(req.body.courier_name) : '';
        const trackingNumber = order.delivery_method === 'courier' ? readText(req.body.tracking_number) : '';
        if (sentCourier && !isCourier(sentCourier)) {
            res.status(400).json({ success: false, message: `Choose one of the couriers Kubo works with: ${COURIERS.join(', ')}` });
            return;
        }
        const courierName = sentCourier || (order.delivery_method === 'courier' ? order.courier_name ?? '' : '');
        if (order.delivery_method === 'courier' && !courierName) {
            res.status(400).json({ success: false, message: 'Choose the courier this order is going with' });
            return;
        }
        if (trackingNumber.length > 100) {
            res.status(400).json({ success: false, message: 'tracking_number can be at most 100 characters' });
            return;
        }
        // Optional photos of the produce as handed over, each uploaded first
        // through POST /orders/:id/handover/photos.
        const rawPhotos: unknown = req.body.photos ?? [];
        if (!Array.isArray(rawPhotos)) {
            res.status(400).json({ success: false, message: 'photos must be a list' });
            return;
        }
        if (rawPhotos.length > maxHandoverPhotos) {
            res.status(400).json({ success: false, message: `An order can have up to ${maxHandoverPhotos} handover photos` });
            return;
        }
        const photos = await readStoredImages(rawPhotos, 'handovers');
        if (!photos) {
            res.status(400).json({ success: false, message: 'One of the photos was not uploaded. Please add it again.' });
            return;
        }
        const shipped = await OrderModel.ship(order.order_id, {
            courier_name: courierName || null,
            tracking_number: trackingNumber || null,
            handover_photos: photos,
        });
        if (!shipped) {
            changedMeanwhile(res);
            return;
        }
        const photoNote = photos.length === 0 ? '' : ` · ${photos.length} photo${photos.length === 1 ? '' : 's'} on the order`;
        await recordOrderEvent(
            shipped,
            userId,
            (order.delivery_method === 'courier'
                ? `Order #${order.order_id} ${courierName ? `handed to ${courierName}` : 'is on its way'}${trackingNumber ? ` (tracking ${trackingNumber})` : ''}`
                : order.delivery_method === 'farm'
                    ? `Order #${order.order_id} is ready for pickup at the farm`
                    : `Order #${order.order_id} is ready for pickup at ${shipped.center_name ?? 'the bagsakan center'}`) + photoNote,
        );
        res.json({ success: true, data: await present(shipped, userId) });
        return;
    }

    // deliver
    if (!isBuyer) {
        res.status(403).json({ success: false, message: 'Only the buyer can confirm receipt' });
        return;
    }
    if (order.order_status !== 'in transit') {
        res.status(409).json({
            success: false,
            message: order.order_status === 'pending'
                ? 'The seller has not marked this order as on its way yet'
                : `This order is already ${order.order_status}`,
        });
        return;
    }
    const delivered = await OrderModel.deliver(order.order_id);
    if (!delivered) {
        changedMeanwhile(res);
        return;
    }
    await recordOrderEvent(
        delivered,
        userId,
        order.delivery_method !== 'courier'
            ? `Picked up order #${order.order_id}`
            : `Received order #${order.order_id}`,
    );
    res.json({ success: true, data: await present(delivered, userId) });
};
