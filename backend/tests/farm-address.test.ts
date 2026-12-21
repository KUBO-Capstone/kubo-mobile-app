// What a farm address needs before it is saved, and when saving it again
// counts as moving the farm.
//   npm test
import { test, describe } from "node:test";
import assert from "node:assert/strict";
import { farmAddressProblem, sameFarmAddress } from "#utils/farm-address";
import type { AddressInput } from "#models/user.model";

const malolosFarm: AddressInput = {
    region: 'REGION III',
    province: 'BULACAN',
    city_municipality: 'MALOLOS CITY',
    barangay: 'Bulihan',
    zip_code: '3000',
    street_details: 'Purok 4',
    landmark: null,
    latitude: 14.8613,
    longitude: 120.8092,
};

describe("farmAddressProblem", () => {
    test("a full address with a pin in the Philippines can be saved", () => {
        assert.equal(farmAddressProblem(malolosFarm), null);
    });

    test("an NCR farm has no province", () => {
        assert.equal(farmAddressProblem({ ...malolosFarm, region: 'NCR', province: '', city_municipality: 'QUEZON CITY' }), null);
    });

    test("the region, town, barangay and ZIP code are required", () => {
        assert.match(farmAddressProblem({ ...malolosFarm, region: ' ' }) ?? '', /region/);
        assert.match(farmAddressProblem({ ...malolosFarm, province: undefined as unknown as string }) ?? '', /province/);
        assert.match(farmAddressProblem({ ...malolosFarm, city_municipality: '' }) ?? '', /city or municipality/);
        assert.match(farmAddressProblem({ ...malolosFarm, barangay: '' }) ?? '', /barangay/);
        assert.match(farmAddressProblem({ ...malolosFarm, zip_code: '300' }) ?? '', /4 digits/);
        assert.match(farmAddressProblem({ ...malolosFarm, zip_code: 3000 as unknown as string }) ?? '', /4 digits/);
    });

    test("text fields must be text", () => {
        assert.ok(farmAddressProblem({ ...malolosFarm, street_details: { a: 1 } as unknown as string }));
        assert.ok(farmAddressProblem({ ...malolosFarm, landmark: 5 as unknown as string }));
    });

    test("the farm needs its pin", () => {
        assert.match(farmAddressProblem({ ...malolosFarm, latitude: null }) ?? '', /pin/);
        assert.match(farmAddressProblem({ ...malolosFarm, longitude: null }) ?? '', /pin/);
        assert.match(farmAddressProblem({ ...malolosFarm, latitude: '14.8' as unknown as number }) ?? '', /pin/);
        assert.match(farmAddressProblem({ ...malolosFarm, latitude: Number.NaN }) ?? '', /pin/);
    });

    test("a pin outside the Philippines is refused", () => {
        // Tokyo, and 0,0 (an unset position).
        assert.match(farmAddressProblem({ ...malolosFarm, latitude: 35.68, longitude: 139.69 }) ?? '', /Philippines/);
        assert.match(farmAddressProblem({ ...malolosFarm, latitude: 0, longitude: 0 }) ?? '', /Philippines/);
    });
});

describe("sameFarmAddress", () => {
    test("the same farm sent again is unchanged", () => {
        assert.ok(sameFarmAddress(malolosFarm, { ...malolosFarm }));
    });

    test("spaces and empty optional fields do not count as a move", () => {
        assert.ok(sameFarmAddress(malolosFarm, { ...malolosFarm, barangay: ' Bulihan ', landmark: '' }));
    });

    test("a moved pin or a new address is a move", () => {
        assert.ok(!sameFarmAddress(malolosFarm, { ...malolosFarm, latitude: 14.8614 }));
        assert.ok(!sameFarmAddress(malolosFarm, { ...malolosFarm, barangay: 'Longos' }));
        assert.ok(!sameFarmAddress(malolosFarm, { ...malolosFarm, landmark: 'Near the chapel' }));
    });
});
