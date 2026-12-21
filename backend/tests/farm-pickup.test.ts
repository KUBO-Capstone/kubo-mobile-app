// Pickup at the seller's farm (migration 019): which farm a farm pickup order
// records, and what it writes onto the order.
//   npm test
import { before, describe, test } from "node:test";
import assert from "node:assert/strict";
import fs from "fs";
import path from "path";
import type { Queryable } from "#database/pg";

type OrderModule = typeof import("#models/order.model");
type ProductModule = typeof import("#models/product.model");
let OrderModel: OrderModule['OrderModel'];
let farmPickupOpen: ProductModule['farmPickupOpen'];

before(async () => {
    // The pool is created on import but never connects: every query here
    // goes to a fake.
    process.env.PGHOST = 'localhost';
    process.env.PGDATABASE = 'kubo_test';
    process.env.PGUSER = 'kubo';
    process.env.PGPASSWORD = 'unused';
    process.env.PGSSLMODE = 'disable';
    process.env.AWS_REGION = 'ap-southeast-1';
    process.env.S3_BUCKET = 'kubo-test';
    ({ OrderModel } = await import("#models/order.model"));
    ({ farmPickupOpen } = await import("#models/product.model"));
});

// Answers every query with `rows` and keeps what was asked.
const fakeClient = (rows: Record<string, unknown>[]) => {
    const calls: { sql: string; params: unknown[] }[] = [];
    const client = {
        query: async (sql: string, params: unknown[] = []) => {
            calls.push({ sql, params });
            return { rows, rowCount: rows.length };
        },
    } as unknown as Queryable;
    return { client, calls };
};

const farmRow = {
    street_details: ' Purok 4 ',
    barangay: 'BULIHAN',
    city_municipality: 'MALOLOS CITY',
    province: 'BULACAN',
    landmark: 'Beside the chapel',
    latitude: 14.8613,
    longitude: 120.8092,
};

describe("OrderModel.lockFarmPickup", () => {
    test("records the seller's verified farm as one line, with its landmark and pin", async () => {
        const { client, calls } = fakeClient([farmRow]);
        assert.deepEqual(await OrderModel.lockFarmPickup(client, 7), {
            address: 'Purok 4, BULIHAN, MALOLOS CITY, BULACAN',
            landmark: 'Beside the chapel',
            latitude: 14.8613,
            longitude: 120.8092,
        });
        assert.deepEqual(calls[0].params, [7]);
        // Only a verified farm with a pin, held until the order is written.
        assert.match(calls[0].sql, /verification_status = 'verified'/);
        assert.match(calls[0].sql, /latitude IS NOT NULL AND a\.longitude IS NOT NULL/);
        assert.match(calls[0].sql, /FOR SHARE OF fp/);
    });

    test("leaves out the parts the farm does not have (NCR has no province)", async () => {
        const { client } = fakeClient([{ ...farmRow, street_details: null, province: '', landmark: '  ' }]);
        const pickup = await OrderModel.lockFarmPickup(client, 7);
        assert.equal(pickup?.address, 'BULIHAN, MALOLOS CITY');
        assert.equal(pickup?.landmark, null);
    });

    test("is undefined without a verified farm", async () => {
        const { client } = fakeClient([]);
        assert.equal(await OrderModel.lockFarmPickup(client, 7), undefined);
    });
});

describe("OrderModel.insert", () => {
    const input = {
        negotiation_id: 3,
        buyer_id: 4,
        seller_id: 7,
        product_id: 9,
        quantity: 2.5,
        negotiated_price: 33.33,
    };

    test("a farm pickup order carries the farm", async () => {
        const { client, calls } = fakeClient([{ order_id: 12 }]);
        const pickup = { address: 'Purok 4, BULIHAN, MALOLOS CITY, BULACAN', landmark: null, latitude: 14.8613, longitude: 120.8092 };
        assert.equal(await OrderModel.insert(client, { ...input, delivery_method: 'farm', drop_off_center_id: null, pickup }), 12);
        assert.deepEqual(calls[0].params.slice(6), ['farm', null, pickup.address, null, 14.8613, 120.8092]);
    });

    test("other orders carry no pickup place", async () => {
        const { client, calls } = fakeClient([{ order_id: 13 }]);
        await OrderModel.insert(client, { ...input, delivery_method: 'meetup', drop_off_center_id: 2 });
        assert.deepEqual(calls[0].params.slice(6), ['meetup', null, null, null, null, null]);
    });
});

test("farm pickup is only open on a listing that offers it, at a verified farm with a pin", () => {
    const sql = farmPickupOpen('p');
    assert.match(sql, /^\(p\.allows_farm_pickup AND EXISTS/);
    assert.match(sql, /ffp\.farmer_id = p\.seller_id/);
    assert.match(sql, /ffp\.verification_status = 'verified'/);
    assert.match(sql, /fa\.latitude IS NOT NULL AND fa\.longitude IS NOT NULL/);
});

test("migration 019 allows 'farm' everywhere a delivery method is kept, and account deletion clears the farm off orders", () => {
    const sql = fs.readFileSync(path.resolve(__dirname, '../src/database/migrations/019_farm_pickup.sql'), 'utf8');
    for (const table of ['orders', 'negotiations', 'negotiation_offers']) {
        assert.match(sql, new RegExp(`ALTER TABLE ${table} ADD CONSTRAINT ${table}_delivery_method_check[\\s\\S]*?'courier', 'meetup', 'farm'`));
    }
    assert.match(sql, /UPDATE orders\s+SET pickup_address = NULL, pickup_landmark = NULL, pickup_latitude = NULL, pickup_longitude = NULL\s+WHERE seller_id = p_user_id/);
});
