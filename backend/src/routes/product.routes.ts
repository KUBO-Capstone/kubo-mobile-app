import { Router } from "express";
import { attachAuth, requireAuth } from "#middleware/auth.middleware";
import { receiveImages } from "#controllers/upload.controller";
import { uploadLimiter } from "#middleware/rateLimiter";
import {
    createProduct,
    deleteProduct,
    getProduceReviews,
    getSimilarProducts,
    getProduct,
    getProducts,
    getSuggestions,
    maxListingImages,
    updateProduct,
    uploadProductImages,
} from "#controllers/product.controller";
import { getProductFulfillment, updateProductFulfillment } from "#controllers/fulfillment.controller";

const receiveListingImages = receiveImages({
    field: 'images',
    folder: 'products',
    maxFiles: maxListingImages,
    maxBytes: 8 * 1024 * 1024,
    messages: {
        LIMIT_FILE_SIZE: 'Each photo must be 8 MB or smaller',
        LIMIT_FILE_COUNT: `A listing can have up to ${maxListingImages} photos`,
        LIMIT_UNEXPECTED_FILE: `A listing can have up to ${maxListingImages} photos`,
    },
});

const router = Router();
// Browsing is public; changing a listing needs the seller's token.
router.get('/', getProducts);
// Before /:id, or "suggestions" would be read as a listing id.
router.get('/suggestions', getSuggestions);
// attachAuth: a signed-in buyer also gets how far the seller is.
router.get('/:id', attachAuth, getProduct);
// The centers and couriers a buyer can pick on this listing.
router.get('/:id/fulfillment', getProductFulfillment);
// The grower's reviews for this produce, opened from the rating on the listing.
router.get('/:id/reviews', getProduceReviews);
// Other listings like this one, for the listing page.
router.get('/:id/similar', getSimilarProducts);
router.put('/:id/fulfillment', requireAuth, updateProductFulfillment);
router.post('/images', requireAuth, uploadLimiter, receiveListingImages, uploadProductImages);
router.post('/', requireAuth, createProduct);
router.patch('/:id', requireAuth, updateProduct);
router.delete('/:id', requireAuth, deleteProduct);

export default router;
