import { Router } from "express";
import { requireAuth } from "#middleware/auth.middleware";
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
// Signed in for everything, browsing included: the app always signs in
// first, and listings name their sellers and where they are, which nobody
// should be able to collect without an account by walking the ids. A
// listing someone shares is shown to anyone through its share link
// (share.routes.ts), with less on it.
router.use(requireAuth);
router.get('/', getProducts);
// Before /:id, or "suggestions" would be read as a listing id.
router.get('/suggestions', getSuggestions);
// A buyer also gets how far the seller is.
router.get('/:id', getProduct);
// The centers and couriers a buyer can pick on this listing.
router.get('/:id/fulfillment', getProductFulfillment);
// The grower's reviews for this produce, opened from the rating on the listing.
router.get('/:id/reviews', getProduceReviews);
// Other listings like this one, for the listing page.
router.get('/:id/similar', getSimilarProducts);
router.put('/:id/fulfillment', updateProductFulfillment);
router.post('/images', uploadLimiter, receiveListingImages, uploadProductImages);
router.post('/', createProduct);
router.patch('/:id', updateProduct);
router.delete('/:id', deleteProduct);

export default router;
