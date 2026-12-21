// "Similar produce" under a listing.
//   npm test
import { test, describe } from "node:test";
import assert from "node:assert/strict";
import type { ProductListing } from "#models/product.model";
import { cropWords, rankSimilar, similarityScore } from "#services/similar-listings";

let nextId = 1;
const listing = (overrides: Partial<ProductListing>): ProductListing => ({
    product_id: nextId++,
    seller_id: 1,
    crop_name: 'Tomatoes',
    category: 'vegetable',
    base_price: 80,
    available_quantity: 10,
    unit_measurement: 'kg',
    description: '',
    quality_grade: 'standard',
    farming_method: 'conventional',
    harvest_date: null,
    is_preorder: false,
    allows_meetup: true,
    allows_delivery: true,
    allows_farm_pickup: false,
    farm_pickup_available: false,
    status: 'available',
    created_at: '2026-12-01T00:00:00.000Z',
    seller_name: 'Grower',
    location_label: 'Baguio City',
    region_label: 'CAR',
    province_label: null,
    latitude: 16.4023,
    longitude: 120.596,
    images: [],
    seller_rating: null,
    seller_review_count: 0,
    like_count: 0,
    seller_photo: null,
    ...overrides,
});

describe("cropWords", () => {
    test("keeps the words that name the crop, singular, without filler", () => {
        assert.deepEqual([...cropWords("Fresh Lakatan Bananas")], ['lakatan', 'banana']);
        assert.deepEqual([...cropWords("TOMATOES (per kilo)")], ['tomato']);
    });
});

describe("rankSimilar", () => {
    const target = listing({ crop_name: 'Cherry Tomatoes' });

    test("the same crop ranks above the same category, and unrelated produce is left out", () => {
        const sameCrop = listing({ crop_name: 'Tomato' });
        const sameCategory = listing({ crop_name: 'Eggplant' });
        const unrelated = listing({ crop_name: 'Mango', category: 'fruit' });
        const ranked = rankSimilar(target, [unrelated, sameCategory, sameCrop], 10);
        assert.deepEqual(ranked.map((l) => l.crop_name), ['Tomato', 'Eggplant']);
        assert.equal(similarityScore(target, unrelated), 0);
    });

    test("among the same crop, the nearer and closer-priced one comes first", () => {
        const far = listing({ crop_name: 'Tomatoes', latitude: 7.07, longitude: 125.61, location_label: 'Davao City', region_label: 'XI' });
        const near = listing({ crop_name: 'Tomatoes', latitude: 16.41, longitude: 120.6 });
        const pricey = listing({ crop_name: 'Tomatoes', latitude: 16.41, longitude: 120.6, base_price: 200 });
        assert.deepEqual(rankSimilar(target, [far, pricey, near], 10).map((l) => l.product_id), [near.product_id, pricey.product_id, far.product_id]);
    });

    test("never suggests the listing itself, and stops at the limit", () => {
        const others = [1, 2, 3].map(() => listing({ crop_name: 'Tomato' }));
        const ranked = rankSimilar(target, [target, ...others], 2);
        assert.equal(ranked.length, 2);
        assert.ok(!ranked.includes(target));
    });
});
