import type { ProductListing } from "#models/product.model";
import { kmBetween } from "#services/trip-estimate";

// "Similar produce" under a listing: other listings a buyer looking at this
// one would likely also consider. Each candidate gets a score from a few
// plain signals, highest first:
//
//   name      up to 4   shares words with this crop's name ("Lakatan
//                       Bananas" and "Banana Saba" share "banana")
//   category  2         same category (vegetable, fruit, ...)
//   distance  up to 2   close by; fades out over roughly 60 km (fresh
//                       produce travels badly, so this outweighs price)
//   price     up to 1   sold per the same unit at a similar price
//   method    0.5       the same organic / pesticide-free farming
//   grade     0.3       the same quality grade
//
// A candidate has to share a word or the category to be shown at all, so a
// short list never fills up with unrelated produce. Tune the weights here.

const WEIGHTS = {
    name: 4,
    category: 2,
    distance: 2,
    price: 1,
    farmingMethod: 0.5,
    qualityGrade: 0.3,
};

// Distance at which the closeness bonus has fallen to about a third.
const DISTANCE_FADE_KM = 60;

// Words in titles that say nothing about what the crop is.
const NOISE = new Set([
    'fresh', 'freshly', 'organic', 'local', 'native', 'premium', 'sweet', 'big', 'small', 'large', 'medium',
    'per', 'kilo', 'kilos', 'pack', 'harvest', 'harvested', 'new', 'sale', 'for', 'and', 'the', 'from', 'with',
    // Grade, size and packing words, which often trail the crop ("Tomatoes Grade A", "Onions per sack").
    'grade', 'class', 'quality', 'select', 'export', 'jumbo', 'extra', 'size', 'sized', 'ripe', 'whole', 'mixed', 'assorted',
    'box', 'boxes', 'sack', 'sacks', 'bag', 'bags', 'bundle', 'bundles', 'bunch', 'bunches', 'tray', 'trays', 'crate',
    'crates', 'basket', 'baskets', 'piece', 'pieces', 'pcs', 'dozen', 'gram', 'grams', 'packs', 'kgs', 'farm',
]);

// "Tomatoes" and "tomato" are the same crop.
const singular = (word: string): string => {
    if (word.length > 4 && word.endsWith('oes')) return word.slice(0, -2);
    if (word.length > 3 && word.endsWith('s') && !word.endsWith('ss')) return word.slice(0, -1);
    return word;
};

/** The words of a crop name that say what it is, lower case and singular. */
export const cropWords = (name: string): Set<string> =>
    new Set((name.toLowerCase().match(/[\p{L}\p{N}]+/gu) ?? [])
        .filter((word) => word.length >= 3 && !NOISE.has(word))
        .map(singular));

const nameOverlap = (a: Set<string>, b: Set<string>): number => {
    if (a.size === 0 || b.size === 0) return 0;
    let shared = 0;
    for (const word of a) if (b.has(word)) shared++;
    return shared / Math.min(a.size, b.size);
};

const closeness = (target: ProductListing, other: ProductListing): number => {
    if (target.latitude !== null && target.longitude !== null && other.latitude !== null && other.longitude !== null) {
        const km = kmBetween(
            { latitude: target.latitude, longitude: target.longitude },
            { latitude: other.latitude, longitude: other.longitude });
        return Math.exp(-km / DISTANCE_FADE_KM);
    }
    // Without points, the same town counts as close and the same region as nearer.
    if (target.location_label === other.location_label) return 1;
    return target.region_label === other.region_label ? 0.4 : 0;
};

const priceCloseness = (target: ProductListing, other: ProductListing): number => {
    if (target.unit_measurement !== other.unit_measurement || target.base_price <= 0) return 0;
    return Math.max(0, 1 - Math.abs(other.base_price - target.base_price) / target.base_price);
};

/** How alike [other] is to [target]; 0 when it is not related at all. */
export function similarityScore(target: ProductListing, other: ProductListing, targetWords = cropWords(target.crop_name)): number {
    const overlap = nameOverlap(targetWords, cropWords(other.crop_name));
    const sameCategory = target.category === other.category;
    if (overlap === 0 && !sameCategory) return 0;
    let score = WEIGHTS.name * overlap + (sameCategory ? WEIGHTS.category : 0);
    score += WEIGHTS.distance * closeness(target, other);
    score += WEIGHTS.price * priceCloseness(target, other);
    if (target.farming_method !== 'conventional' && target.farming_method === other.farming_method) score += WEIGHTS.farmingMethod;
    if (target.quality_grade === other.quality_grade) score += WEIGHTS.qualityGrade;
    return score;
}

/** The [limit] listings most like [target], best first; never [target] itself. */
export function rankSimilar(target: ProductListing, candidates: ProductListing[], limit: number): ProductListing[] {
    const targetWords = cropWords(target.crop_name);
    return candidates
        .filter((other) => other.product_id !== target.product_id)
        .map((other) => ({ other, score: similarityScore(target, other, targetWords) }))
        .filter(({ score }) => score > 0)
        // Equal scores: the newer listing (higher id) first.
        .sort((a, b) => b.score - a.score || b.other.product_id - a.other.product_id)
        .slice(0, limit)
        .map(({ other }) => other);
}
