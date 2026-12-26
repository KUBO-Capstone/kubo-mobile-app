import { Request, Response } from "express";
import { OrderModel } from "#models/order.model";
import { buyerReviewTags, maxReviewPhotos, ReviewModel, sellerReviewTags } from "#models/review.model";
import { readStoredImages } from "#controllers/upload.controller";
import { NotificationModel } from "#models/notification.model";
import { UserModel } from "#models/user.model";
import { authUserId } from "#middleware/auth.middleware";
import { isUniqueViolation } from "#database/pg";
import { reportError } from "#services/error-report.service";

const maxCommentLength = 1000;
const sellerTags = new Set<string>(sellerReviewTags);
const buyerTags = new Set<string>(buyerReviewTags);

const readId = (value: unknown): number | undefined => {
    const n = Number(value);
    return Number.isInteger(n) && n > 0 ? n : undefined;
};

// POST /orders/:id/review - either party rates the other once the order is
// delivered. Mounted behind requireAuth with the other order routes.
export const createReview = async (req: Request, res: Response): Promise<void> => {
    const reviewerId = authUserId(res);
    const orderId = readId(req.params.id);
    if (!orderId) {
        res.status(400).json({ success: false, message: 'Invalid order id' });
        return;
    }
    const rating = Number(req.body?.rating);
    if (!Number.isInteger(rating) || rating < 1 || rating > 5) {
        res.status(400).json({ success: false, message: 'Choose a rating from 1 to 5 stars' });
        return;
    }
    const comment = typeof req.body?.comment === 'string' ? req.body.comment.trim() : '';
    if (comment.length > maxCommentLength) {
        res.status(400).json({ success: false, message: `Reviews must be ${maxCommentLength} characters or fewer` });
        return;
    }

    const order = await OrderModel.findById(orderId);
    if (!order) {
        res.status(404).json({ success: false, message: 'Order not found' });
        return;
    }
    const isBuyer = order.buyer_id === reviewerId;
    if (!isBuyer && order.seller_id !== reviewerId) {
        res.status(403).json({ success: false, message: 'You are not part of this order' });
        return;
    }
    if (order.order_status !== 'delivered') {
        res.status(409).json({ success: false, message: 'You can leave a review once the order has been received' });
        return;
    }

    // A buyer describes the seller and the produce; a seller describes the buyer.
    const allowedTags = isBuyer ? sellerTags : buyerTags;
    const rawTags: unknown[] = req.body?.tags === undefined ? [] : Array.isArray(req.body.tags) ? req.body.tags : [null];
    if (!rawTags.every((tag): tag is string => typeof tag === 'string' && allowedTags.has(tag))) {
        res.status(400).json({ success: false, message: 'One of the tags is not available for this review' });
        return;
    }
    const tags = [...new Set(rawTags as string[])];

    // Optional photos of the produce or packaging, each one uploaded first
    // through POST /orders/:id/review/photos.
    const rawPhotos: unknown = req.body?.photos ?? [];
    if (!Array.isArray(rawPhotos)) {
        res.status(400).json({ success: false, message: 'photos must be a list' });
        return;
    }
    if (rawPhotos.length > maxReviewPhotos) {
        res.status(400).json({ success: false, message: `A review can have up to ${maxReviewPhotos} photos` });
        return;
    }
    const photos = await readStoredImages(rawPhotos, 'reviews');
    if (!photos) {
        res.status(400).json({ success: false, message: 'One of the photos was not uploaded. Please add it again.' });
        return;
    }

    if (await ReviewModel.findByOrderAndReviewer(orderId, reviewerId)) {
        res.status(409).json({ success: false, message: 'You already reviewed this order' });
        return;
    }

    const revieweeId = isBuyer ? order.seller_id : order.buyer_id;
    let review;
    try {
        review = await ReviewModel.create({ order_id: orderId, reviewer_id: reviewerId, reviewee_id: revieweeId, rating, comment, tags, photos });
    } catch (error) {
        // Two taps racing past the check above hit the unique index instead.
        if (isUniqueViolation(error)) {
            res.status(409).json({ success: false, message: 'You already reviewed this order' });
            return;
        }
        throw error;
    }

    // The review is already saved, so a failed notification is logged rather
    // than failing the request.
    const snippet = comment.length > 80 ? `${comment.slice(0, 77)}...` : comment;
    try {
        await NotificationModel.create({
            recipientId: revieweeId,
            senderId: reviewerId,
            productId: order.product_id,
            title: 'New Review',
            message: `${review.reviewer_name} rated you ${rating} star${rating === 1 ? '' : 's'}${snippet ? `: "${snippet}"` : ''}`,
            // Opens the order, where both sides' reviews show.
            orderId,
            negotiationId: order.negotiation_id,
        });
    } catch (error) {
        console.error(`Could not notify user ${revieweeId} about review ${review.review_id}:`, error);
        reportError('Review notification not saved', error);
    }
    res.status(201).json({ success: true, data: review });
};

// POST /orders/:id/review/photos - stores the photos for a review that is
// about to be written and returns their paths, in upload order, for the
// review's photos field. Only the two sides of a delivered order may upload.
export const uploadReviewPhotos = async (req: Request, res: Response): Promise<void> => {
    const images: string[] = res.locals.uploadedImages ?? [];
    if (images.length === 0) {
        res.status(400).json({ success: false, message: 'Add a JPG, PNG, or WebP photo, or an MP4, MOV, or WebM video' });
        return;
    }
    res.status(201).json({ success: true, data: { images } });
};

// Runs before the upload so nothing reaches S3 for an order the caller has
// no review to write on.
export const requireReviewableOrder = async (req: Request, res: Response, next: () => void): Promise<void> => {
    const userId = authUserId(res);
    const order = await OrderModel.findById(readId(req.params.id) ?? 0);
    if (!order) {
        res.status(404).json({ success: false, message: 'Order not found' });
        return;
    }
    if (order.buyer_id !== userId && order.seller_id !== userId) {
        res.status(403).json({ success: false, message: 'You are not part of this order' });
        return;
    }
    if (order.order_status !== 'delivered') {
        res.status(409).json({ success: false, message: 'You can leave a review once the order has been received' });
        return;
    }
    next();
};

// GET /users/:id/reviews - public, like the profile it sits on.
export const getUserReviews = async (req: Request, res: Response): Promise<void> => {
    const userId = readId(req.params.id);
    if (!userId) {
        res.status(400).json({ success: false, message: 'Invalid user ID format' });
        return;
    }
    if (!(await UserModel.findById(userId))) {
        res.status(404).json({ success: false, message: 'User not found' });
        return;
    }
    res.json({ success: true, data: { summary: await ReviewModel.summaryFor(userId), reviews: await ReviewModel.findForUser(userId) } });
};
