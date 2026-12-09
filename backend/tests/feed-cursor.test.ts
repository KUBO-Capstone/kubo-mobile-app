// The explore feed's page cursor.
//   npm test
import { test, describe } from "node:test";
import assert from "node:assert/strict";
import { feedCursorOf, parseFeedCursor } from "#services/feed-cursor";

describe("feed cursor", () => {
    test("round-trips the last row's sort key, to the millisecond", () => {
        const created = new Date("2026-12-01T08:30:15.123Z");
        const cursor = feedCursorOf({ status: "available", created_at: created, product_id: 42 });
        assert.deepEqual(parseFeedCursor(cursor), { available: true, createdAtMs: created.getTime(), productId: 42 });
    });

    test("a sold-out row is marked so the next page stays among sold-out ones", () => {
        const cursor = feedCursorOf({ status: "out of stock", created_at: new Date(0), product_id: 7 });
        assert.equal(parseFeedCursor(cursor)?.available, false);
    });

    test("anything else is no cursor", () => {
        for (const bad of ["", "abc", "1.2", "2.1700000000000.5", "1.-5.3", "1.17e12.3", null, undefined]) {
            assert.equal(parseFeedCursor(bad as string | null | undefined), null, String(bad));
        }
    });

    test("a product id outside Postgres' integer range is no cursor", () => {
        assert.equal(parseFeedCursor("1.1700000000000.0"), null);
        assert.equal(parseFeedCursor("1.1700000000000.2147483648"), null);
        assert.equal(parseFeedCursor("1.1700000000000.9999999999"), null);
        assert.equal(parseFeedCursor("1.1700000000000.2147483647")?.productId, 2_147_483_647);
    });
});
