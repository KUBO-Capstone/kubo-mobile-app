// About how far a buyer and a seller are, and how long the trip takes.
//   npm test
import { test, describe } from "node:test";
import assert from "node:assert/strict";
import { estimateTrip, kmBetween, tripBetween } from "#services/trip-estimate";

const quezonCity = { latitude: 14.6760, longitude: 121.0437 };
const caloocan = { latitude: 14.6507, longitude: 120.9676 };
const baguio = { latitude: 16.4023, longitude: 120.5960 };

describe("estimateTrip", () => {
    test("measures the straight line between two points", () => {
        // Quezon City to Baguio is about 197 km as the crow flies.
        assert.ok(Math.abs(kmBetween(quezonCity, baguio) - 197) < 5);
    });

    test("adds the road's detours and a travel time", () => {
        const trip = estimateTrip(quezonCity, caloocan);
        const straight = kmBetween(quezonCity, caloocan);
        assert.ok(trip.km > straight, "the road is longer than the straight line");
        assert.ok(trip.km < straight * 1.5);
        assert.ok(trip.minutes >= 10 && trip.minutes <= 30, `${trip.minutes} min`);
        assert.equal(trip.same_town, false);
    });

    test("a long trip takes hours", () => {
        const trip = estimateTrip(quezonCity, baguio);
        assert.ok(trip.km > 230 && trip.km < 280, `${trip.km} km`);
        assert.ok(trip.minutes > 6 * 60, `${trip.minutes} min`);
    });

    test("the same town centre on both ends reads as the same town", () => {
        assert.deepEqual(estimateTrip(caloocan, caloocan), { km: 0, minutes: 0, same_town: true });
    });

    test("nothing when either end is unknown", () => {
        assert.equal(tripBetween(null, baguio), null);
        assert.equal(tripBetween(baguio, undefined), null);
    });
});
