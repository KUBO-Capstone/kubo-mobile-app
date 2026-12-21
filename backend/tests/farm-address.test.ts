// What a farm address needs before it is saved, and when saving it again
// counts as moving the farm.
//   npm test
import { test, describe } from "node:test";
import assert from "node:assert/strict";
import { farmAddressProblem, inPhilippines, sameFarmAddress } from "#utils/farm-address";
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

describe("inPhilippines", () => {
    test("places from Batanes to Tawi-Tawi and Palawan are in", () => {
        const places: Record<string, [number, number]> = {
            "Y'Ami, Batanes": [21.12, 121.94],
            'Itbayat, Batanes': [20.78, 121.84],
            'Basco, Batanes': [20.45, 121.97],
            'Calayan, Cagayan': [19.26, 121.47],
            'Pagudpud, Ilocos Norte': [18.56, 120.79],
            'Palanan, Isabela': [17.06, 122.43],
            'Bolinao, Pangasinan': [16.39, 119.9],
            'Baler, Aurora': [15.76, 121.56],
            'Malolos, Bulacan': [14.86, 120.81],
            'Lubang, Occidental Mindoro': [13.86, 120.12],
            'Virac, Catanduanes': [13.58, 124.23],
            'Coron, Palawan': [12.0, 120.2],
            'Borongan, Eastern Samar': [11.61, 125.43],
            'Cebu City': [10.32, 123.89],
            'General Luna, Siargao': [9.78, 126.16],
            'Puerto Princesa, Palawan': [9.74, 118.74],
            'Balabac, Palawan': [7.98, 117.06],
            'Mati, Davao Oriental': [6.95, 126.22],
            'Davao City': [7.07, 125.6],
            'Jolo, Sulu': [6.05, 121.0],
            'Balut Island, Sarangani': [5.4, 125.38],
            'Bongao, Tawi-Tawi': [5.03, 119.77],
            'Sitangkai, Tawi-Tawi': [4.66, 119.39],
            'Taganak, Turtle Islands': [6.08, 118.32],
            'Baguan, Turtle Islands': [6.1, 118.45],
            'Great Bakkungan, Turtle Islands': [6.18, 118.1],
            'Pag-asa, Kalayaan': [11.05, 114.28],
        };
        for (const [name, [lat, lng]] of Object.entries(places)) assert.ok(inPhilippines(lat, lng), name);
    });

    test("neighbours inside the map's box are out", () => {
        const places: Record<string, [number, number]> = {
            'Taipei': [25.03, 121.56],
            'Taitung, Taiwan': [22.76, 121.14],
            'Eluanbi, Taiwan': [21.9, 120.85],
            'Orchid Island, Taiwan': [22.05, 121.55],
            'Koror, Palau': [7.34, 134.48],
            'Kota Kinabalu, Sabah': [5.98, 116.07],
            'Kudat, Sabah': [6.88, 116.85],
            'Banggi Island, Sabah': [7.25, 117.17],
            'Sandakan, Sabah': [5.84, 118.1],
            'Libaran Island, Sabah': [6.12, 117.98],
            'Southwest Cay (Vietnam), near Pag-asa': [11.43, 114.33],
            'Swallow Reef, Malaysia': [7.37, 113.84],
            'Mataking, Sabah': [4.58, 118.94],
            'Miangas, Indonesia': [5.56, 126.58],
            'Marore, Indonesia': [4.73, 125.48],
            'the South China Sea': [15.0, 116.0],
            'the Philippine Sea': [15.0, 130.0],
        };
        for (const [name, [lat, lng]] of Object.entries(places)) assert.ok(!inPhilippines(lat, lng), name);
    });

    test("a farm pin in Taiwan cannot be saved", () => {
        assert.match(farmAddressProblem({ ...malolosFarm, latitude: 22.76, longitude: 121.14 }) ?? '', /Philippines/);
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
