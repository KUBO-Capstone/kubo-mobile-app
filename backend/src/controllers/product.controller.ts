import { Request, Response } from "express";
import {
    farmingMethods,
    FarmingMethod,
    ProductChanges,
    ProductDetails,
    ProductListing,
    FeedFilters,
    ProductModel,
    ProductStatus,
    productCategories,
    productUnits,
    qualityGrades,
    QualityGrade,
} from "#models/product.model";
import { authUserId } from "#middleware/auth.middleware";
import { UserModel } from "#models/user.model";
import { deleteStoredImage, storedImageExists, toStoredMediaUrl } from "#controllers/upload.controller";
import { queuePlaceLookups } from "#services/geocoding.service";
import { tripBetween } from "#services/trip-estimate";
import { PlaceModel } from "#models/place.model";
import { ReviewModel } from "#models/review.model";
import { SellerStatsModel } from "#models/seller-stats.model";
import { SavedListingModel } from "#models/saved-listing.model";
import { parseFeedCursor } from "#services/feed-cursor";
import { rankSimilar } from "#services/similar-listings";

const categories = new Set<string>(productCategories);
const units = new Set<string>(productUnits);
const grades = new Set<string>(qualityGrades);
const methods = new Set<string>(farmingMethods);
// Statuses a seller may set directly. 'delisted' only happens through DELETE.
const sellerStatuses = new Set<string>(['available', 'out of stock']);

export const maxListingImages = 10;
const maxDescriptionLength = 2000;

const readId = (value: unknown): number | undefined => {
    const n = Number(value);
    return Number.isInteger(n) && n > 0 ? n : undefined;
};

// Calendar date in the Philippines, where every seller and harvest is.
const todayInManila = (): string => new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Manila' });

const isCalendarDate = (value: string): boolean => {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
    const date = new Date(`${value}T00:00:00Z`);
    return !Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === value;
};

// A photo is one POST /products/images put in S3, in any of the URL forms
// the API hands out (stored, presigned or MEDIA_BASE_URL), kept in its stored
// form. On an edit, photos the listing already has (seed data's absolute
// URLs, say) are accepted as they are. Returns undefined for anything else.
const readImage = async (value: unknown, current: string[]): Promise<string | undefined> => {
    if (typeof value !== 'string') return undefined;
    const stored = toStoredMediaUrl(value, 'products');
    if (stored) return current.includes(stored) || (await storedImageExists(stored)) ? stored : undefined;
    return current.includes(value) ? value : undefined;
};

type Parsed<T> = { value: T; error?: undefined } | { value?: undefined; error: string };

const readImages = async (images: unknown, current: string[] = []): Promise<Parsed<string[]>> => {
    if (!Array.isArray(images) || images.length === 0) return { error: 'Add at least one photo' };
    if (images.length > maxListingImages) return { error: `A listing can have up to ${maxListingImages} photos` };
    const accepted = await Promise.all(images.map((image) => readImage(image, current)));
    if (!accepted.every((image): image is string => image !== undefined)) {
        return { error: 'One of the photos was not uploaded. Please add it again.' };
    }
    return { value: accepted };
};

// Reads the listing fields from a request body. On create every required
// field must be present; on update only the keys sent are checked.
const readDetails = (body: Record<string, unknown>, creating: boolean): Parsed<ProductChanges> => {
    const changes: ProductChanges = {};
    const has = (key: string) => body[key] !== undefined;

    if (creating || has('crop_name')) {
        const name = typeof body.crop_name === 'string' ? body.crop_name.trim() : '';
        if (!name) return { error: 'Enter a listing title' };
        if (name.length > 100) return { error: 'Listing title must be 100 characters or fewer' };
        changes.crop_name = name;
    }
    if (creating || has('category')) {
        if (typeof body.category !== 'string' || !categories.has(body.category)) return { error: 'Choose a category' };
        changes.category = body.category;
    }
    if (creating || has('unit_measurement')) {
        if (typeof body.unit_measurement !== 'string' || !units.has(body.unit_measurement)) return { error: 'Choose a unit' };
        changes.unit_measurement = body.unit_measurement;
    }
    if (creating || has('base_price')) {
        const price = Number(body.base_price);
        if (body.base_price === null || !Number.isFinite(price) || price <= 0) return { error: 'Enter a price above zero' };
        changes.base_price = price;
    }
    if (creating || has('available_quantity')) {
        const quantity = Number(body.available_quantity);
        // A live listing can be edited down to 0 stock; a new one cannot start there.
        if (body.available_quantity === null || !Number.isFinite(quantity) || quantity < 0 || (creating && quantity === 0)) {
            return { error: creating ? 'Enter how much you have to sell' : 'Available quantity cannot be negative' };
        }
        changes.available_quantity = quantity;
    }
    if (has('description')) {
        if (typeof body.description !== 'string') return { error: 'Description must be text' };
        if (body.description.length > maxDescriptionLength) return { error: `Description must be ${maxDescriptionLength} characters or fewer` };
        changes.description = body.description.trim();
    }
    if (has('quality_grade')) {
        if (typeof body.quality_grade !== 'string' || !grades.has(body.quality_grade)) return { error: 'Choose a quality grade' };
        changes.quality_grade = body.quality_grade as QualityGrade;
    }
    if (has('farming_method')) {
        if (typeof body.farming_method !== 'string' || !methods.has(body.farming_method)) return { error: 'Choose a farming method' };
        changes.farming_method = body.farming_method as FarmingMethod;
    }
    if (has('harvest_date')) {
        if (body.harvest_date !== null && (typeof body.harvest_date !== 'string' || !isCalendarDate(body.harvest_date))) {
            return { error: 'Harvest date must be a valid date' };
        }
        changes.harvest_date = body.harvest_date as string | null;
    }
    for (const key of ['is_preorder', 'allows_meetup', 'allows_delivery', 'allows_farm_pickup'] as const) {
        if (!has(key)) continue;
        if (typeof body[key] !== 'boolean') return { error: `${key} must be true or false` };
        changes[key] = body[key] as boolean;
    }
    return { value: changes };
};

// Rules that span fields, checked against the listing as it will be saved.
// Harvest dates are only compared with today when they differ from what is
// stored (always, on create), so a pre-order whose harvest day has passed
// can still be edited; the app resends every field on each save.
type RuleFields = Partial<Pick<ProductDetails, 'harvest_date' | 'is_preorder' | 'allows_meetup' | 'allows_delivery'>>;

const checkListingRules = (listing: RuleFields, previous?: RuleFields): string | undefined => {
    if (!listing.allows_meetup && !listing.allows_delivery) return 'Please choose a deal method';
    if (listing.is_preorder && !listing.harvest_date) return 'Pre-orders need an expected harvest date';
    const harvestChanged = !previous
        || listing.harvest_date !== previous.harvest_date
        || listing.is_preorder !== previous.is_preorder;
    if (harvestChanged && listing.harvest_date) {
        const today = todayInManila();
        if (listing.is_preorder && listing.harvest_date < today) return 'Expected harvest date cannot be in the past';
        if (!listing.is_preorder && listing.harvest_date > today) {
            return 'Harvest date is in the future. Turn on pre-order to list a crop before harvest.';
        }
    }
    return undefined;
};

// Farm pickup can only be turned on with a farm Kubo has verified. One that
// is already on stays on through an edit while a moved farm waits for its new
// check; buyers just do not get it until then (farm_pickup_available).
const farmPickupProblem = async (sellerId: number, turningOn: boolean): Promise<string | undefined> => {
    if (!turningOn) return undefined;
    const farm = await UserModel.findFarm(sellerId);
    if (farm?.verification_status === 'verified' && farm.latitude !== null && farm.longitude !== null) return undefined;
    return 'Farm pickup needs a farm Kubo has verified. Add your farm in Account Settings > Farm Location.';
};

// Removes uploaded photos that no listing uses any more.
const deleteUnusedUploads = async (images: string[]): Promise<void> => {
    for (const image of images) {
        if (await ProductModel.isImageInUse(image)) continue;
        void deleteStoredImage(image, 'products');
    }
};

const defaultFeedPage = 20;
const maxFeedPage = 50;

// The explore feed a page at a time: ?limit=20[&cursor=…][&region=Region III]
// [&lat=…&lng=…&radius_km=25]. Answers { data: [...], next_cursor } with
// next_cursor null after the last page. Sold-out listings come after the
// rest, as in the unpaged list.
const getFeedPage = async (req: Request, res: Response): Promise<void> => {
    const requested = Number(req.query.limit);
    const limit = Number.isInteger(requested) && requested > 0 ? Math.min(requested, maxFeedPage) : defaultFeedPage;
    const cursor = typeof req.query.cursor === 'string' ? req.query.cursor : null;
    if (cursor !== null && !parseFeedCursor(cursor)) {
        res.status(400).json({ success: false, message: 'cursor must be a next_cursor from the page before' });
        return;
    }
    const filters: FeedFilters = {};
    const region = typeof req.query.region === 'string' ? req.query.region.trim().slice(0, 60) : '';
    if (region && region !== 'All') filters.region = region;
    const lat = Number(req.query.lat);
    const lng = Number(req.query.lng);
    const radiusKm = Number(req.query.radius_km);
    if (req.query.lat !== undefined || req.query.lng !== undefined || req.query.radius_km !== undefined) {
        const valid = Number.isFinite(lat) && Math.abs(lat) <= 90 && Number.isFinite(lng) && Math.abs(lng) <= 180
            && Number.isFinite(radiusKm) && radiusKm > 0 && radiusKm <= 1000;
        if (!valid) {
            res.status(400).json({ success: false, message: 'lat, lng and radius_km (up to 1000) go together' });
            return;
        }
        filters.near = { latitude: lat, longitude: lng, radiusKm };
    }
    const page = await ProductModel.findFeedPage(limit, cursor, filters);
    res.json({ success: true, data: page.items, next_cursor: page.next_cursor });
};

export const getProducts = async (req: Request, res: Response): Promise<void> => {
    // The explore feed pages; searches, profiles and the map take the list
    // whole, as before.
    if (req.query.limit !== undefined && req.query.q === undefined && req.query.seller_id === undefined) {
        await getFeedPage(req, res);
        return;
    }
    const query = typeof req.query.q === 'string' ? req.query.q : '';
    const sellerId = typeof req.query.seller_id === 'string' ? Number(req.query.seller_id) : undefined;
    // The app's feeds, search and profiles ask for sold-out rows too, so
    // buyers still see what has sold; the map leaves them out.
    const includeUnavailable = req.query.include_unavailable === 'true';
    res.json({ success: true, data: await ProductModel.findAll(query, Number.isInteger(sellerId) ? sellerId : undefined, includeUnavailable) });
};

const defaultSuggestions = 8;
const maxSuggestions = 20;

// Search help for the search page. With ?q= it is what matches the text so
// far (listing titles, towns, sellers); without, the most listed produce.
// Everything comes from listings that are up now, so picking a suggestion
// always finds something.
export const getSuggestions = async (req: Request, res: Response): Promise<void> => {
    const query = typeof req.query.q === 'string' ? req.query.q.slice(0, 100) : '';
    const requested = Number(req.query.limit);
    const limit = Number.isInteger(requested) && requested > 0 ? Math.min(requested, maxSuggestions) : defaultSuggestions;
    res.json({ success: true, data: await ProductModel.suggest(query, limit) });
};

export const getProduct = async (req: Request, res: Response): Promise<void> => {
    const product = await ProductModel.findById(Number(req.params.id));
    if (!product) {
        res.status(404).json({ success: false, message: 'Listing not found' });
        return;
    }
    // For a signed-in buyer, about how far the seller is. Left out for the
    // seller's own listing, for guests, and when either town is unknown.
    const viewerId = req.authUserId;
    const tripEstimate = viewerId && viewerId !== product.seller_id && product.latitude !== null && product.longitude !== null
        ? tripBetween(await PlaceModel.homePoint(viewerId), { latitude: product.latitude, longitude: product.longitude })
        : null;
    // The grower's rating for this produce, shown under their name on the
    // listing; seller_rating is from buyers of anything they sell.
    const [produce, sellerStats, savedByViewer] = await Promise.all([
        ReviewModel.produceSummaryFor(product.seller_id, product.crop_name),
        // Trust signals under "Sold By"; only on the single listing.
        SellerStatsModel.forSeller(product.seller_id),
        // Whether like_count includes the viewer's own save, so the page can
        // move the count as they tap the heart. A guest has saved nothing.
        viewerId ? SavedListingModel.isSaved(viewerId, product.product_id) : false,
    ]);
    res.json({
        success: true,
        data: {
            ...product,
            trip_estimate: tripEstimate,
            produce_rating: produce.average,
            produce_review_count: produce.count,
            seller_stats: sellerStats ?? null,
            saved_by_viewer: savedByViewer,
        },
    });
};

// GET /products/:id/reviews - buyers' reviews of this listing's grower for
// this produce (every listing of the same crop by them), with the summary.
export const getProduceReviews = async (req: Request, res: Response): Promise<void> => {
    const product = await ProductModel.findById(Number(req.params.id));
    if (!product) {
        res.status(404).json({ success: false, message: 'Listing not found' });
        return;
    }
    const [summary, reviews] = await Promise.all([
        ReviewModel.produceSummaryFor(product.seller_id, product.crop_name),
        ReviewModel.findForProduce(product.seller_id, product.crop_name),
    ]);
    res.json({ success: true, data: { crop_name: product.crop_name, seller_id: product.seller_id, summary, reviews } });
};

const defaultSimilar = 10;
const maxSimilar = 20;

// GET /products/:id/similar - "similar produce" for the listing page: other
// listings up for sale, most alike first (services/similar-listings.ts).
export const getSimilarProducts = async (req: Request, res: Response): Promise<void> => {
    const product = await ProductModel.findById(Number(req.params.id));
    if (!product) {
        res.status(404).json({ success: false, message: 'Listing not found' });
        return;
    }
    const requested = Number(req.query.limit);
    const limit = Number.isInteger(requested) && requested > 0 ? Math.min(requested, maxSimilar) : defaultSimilar;
    const candidates = await ProductModel.findSimilarCandidates(product);
    res.json({ success: true, data: rankSimilar(product, candidates, limit) });
};

// Stores the photos for a listing that is about to be created or edited and
// returns their paths, in upload order, for the images field.
export const uploadProductImages = (_req: Request, res: Response): void => {
    const images: string[] = res.locals.uploadedImages ?? [];
    if (images.length === 0) {
        res.status(400).json({ success: false, message: 'Add a JPG, PNG, or WebP photo' });
        return;
    }
    res.status(201).json({ success: true, data: { images } });
};

export const createProduct = async (req: Request, res: Response): Promise<void> => {
    // The seller is whoever is signed in; a seller_id in the body is ignored.
    const seller_id = authUserId(res);
    const details = readDetails(req.body ?? {}, true);
    if (details.error !== undefined) {
        res.status(400).json({ success: false, message: details.error });
        return;
    }
    const images = await readImages(req.body?.images);
    if (images.error !== undefined) {
        res.status(400).json({ success: false, message: images.error });
        return;
    }
    // readDetails has already required every field without a default here.
    const listing = {
        description: '',
        quality_grade: 'standard',
        farming_method: 'conventional',
        harvest_date: null,
        is_preorder: false,
        allows_meetup: true,
        allows_delivery: true,
        allows_farm_pickup: false,
        ...details.value,
    } as ProductDetails;
    const ruleError = checkListingRules(listing) ?? await farmPickupProblem(seller_id, listing.allows_farm_pickup);
    if (ruleError) {
        res.status(400).json({ success: false, message: ruleError });
        return;
    }
    try {
        const product = await ProductModel.create({ ...listing, seller_id }, images.value);
        // A first listing may put a new town on the map; find where it is.
        queuePlaceLookups();
        res.status(201).json({ success: true, data: product });
    } catch (error) {
        res.status(400).json({ success: false, message: error instanceof Error ? error.message : 'Unable to create listing' });
    }
};

// Loads the listing and checks the signed-in user is its seller.
const loadOwnedProduct = async (req: Request, res: Response): Promise<ProductListing | undefined> => {
    const productId = readId(req.params.id);
    const sellerId = authUserId(res);
    if (!productId) {
        res.status(400).json({ success: false, message: 'Invalid listing id' });
        return undefined;
    }
    const product = await ProductModel.findById(productId);
    if (!product || product.status === 'delisted') {
        res.status(404).json({ success: false, message: 'Listing not found' });
        return undefined;
    }
    if (product.seller_id !== sellerId) {
        res.status(403).json({ success: false, message: 'Only the seller can change this listing' });
        return undefined;
    }
    return product;
};

// Seller edits the listing details and/or marks it sold out or available.
export const updateProduct = async (req: Request, res: Response): Promise<void> => {
    const product = await loadOwnedProduct(req, res);
    if (!product) return;

    const body = req.body ?? {};
    const details = readDetails(body, false);
    if (details.error !== undefined) {
        res.status(400).json({ success: false, message: details.error });
        return;
    }
    const changes = details.value;
    if (body.status !== undefined) {
        if (!sellerStatuses.has(body.status)) {
            res.status(400).json({ success: false, message: `status must be one of: ${[...sellerStatuses].join(', ')}` });
            return;
        }
        changes.status = body.status as ProductStatus;
    }
    let images: string[] | undefined;
    if (body.images !== undefined) {
        const parsed = await readImages(body.images, product.images);
        if (parsed.error !== undefined) {
            res.status(400).json({ success: false, message: parsed.error });
            return;
        }
        images = parsed.value;
    }
    const ruleError = checkListingRules({ ...product, ...changes }, product)
        ?? await farmPickupProblem(product.seller_id, changes.allows_farm_pickup === true && !product.allows_farm_pickup);
    if (ruleError) {
        res.status(400).json({ success: false, message: ruleError });
        return;
    }

    // ProductModel.update keeps "sold out" in step with the stock, and
    // refuses (StockRuleError, answered as a 400 below) to mark a listing
    // with nothing left as available. It decides both against the row it has
    // locked, since `product` above may already be behind an accepted offer.
    try {
        const updated = await ProductModel.update(product.product_id, changes, images);
        if (images) {
            // Not awaited: a failed clean-up only leaves an unused photo in S3, so it never fails the edit.
            deleteUnusedUploads(product.images.filter((image) => !images.includes(image)))
                .catch((error) => console.error('Could not remove replaced listing photos:', error));
        }
        // The app shows this in place of the listing it had, so it carries
        // what getProduct adds: the crop rating (for the crop name as saved)
        // and the seller's trust signals. The edit is already saved here, so
        // a failed lookup only leaves its part empty; it never fails the edit.
        const lookupFailed = (error: unknown): undefined => {
            console.error('Could not load ratings or seller stats after a listing edit:', error);
            return undefined;
        };
        const [produce, sellerStats] = updated
            ? await Promise.all([
                ReviewModel.produceSummaryFor(updated.seller_id, updated.crop_name).catch(lookupFailed),
                SellerStatsModel.forSeller(updated.seller_id).catch(lookupFailed),
            ])
            : [undefined, undefined];
        res.json({
            success: true,
            data: updated && {
                ...updated,
                produce_rating: produce?.average ?? null,
                produce_review_count: produce?.count ?? 0,
                seller_stats: sellerStats ?? null,
            },
        });
    } catch (error) {
        res.status(400).json({ success: false, message: error instanceof Error ? error.message : 'Unable to update listing' });
    }
};

// Soft delete. The row stays so buyers' past offers on it keep resolving;
// it just never appears in any list again.
export const deleteProduct = async (req: Request, res: Response): Promise<void> => {
    const product = await loadOwnedProduct(req, res);
    if (!product) return;
    await ProductModel.update(product.product_id, { status: 'delisted' });
    res.json({ success: true, data: { product_id: product.product_id, status: 'delisted' } });
};
