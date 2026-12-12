// Where Market Watch markets are: the hand-kept NCR list.
//   npm test
import { test } from "node:test";
import assert from "node:assert/strict";
import { marketArea, marketCity } from "#market/market-areas";

test("an NCR market is found by DA's upper-case name or the stored title case", () => {
    assert.equal(marketArea("NCR", "POBLACION PUBLIC MARKET")?.city, "Makati");
    assert.equal(marketCity("NCR", "Poblacion Public Market"), "Makati");
    assert.equal(marketCity("NCR", "Angeles City Market"), null);
});

test("a market outside NCR with an NCR market's name gets no NCR city or pin", () => {
    assert.equal(marketArea("Region III", "POBLACION PUBLIC MARKET"), undefined);
    assert.equal(marketCity("Region III", "Farmers Market"), null);
    assert.equal(marketCity("", "Quinta Market"), null);
});
