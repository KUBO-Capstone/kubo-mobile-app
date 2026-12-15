// Market prices from the kubo-market-price service.
//   npm test
//
// The service is a fake HTTP server on this machine. The client is tested
// with short limits, then the real /api/market routes on top of it. Nothing
// here reaches Postgres: MarketModel is replaced where a route could call it.
import { after, afterEach, before, beforeEach, describe, mock, test } from "node:test";
import assert from "node:assert/strict";
import { createServer, IncomingMessage, Server, ServerResponse } from "node:http";
import { AddressInfo } from "node:net";
import { setTimeout as sleep } from "node:timers/promises";
import express from "express";
import { createMarketService } from "#services/market-service";

const KEY = "test-key-that-must-never-be-logged";
const LOADING = { success: false, message: "Market prices are loading. Please try again in a minute." };
const PRODUCTS = {
    success: true,
    data: [{ market_product_id: 4, name: "Tomato", source: "da-bantay-presyo", dti_srp: null, series: [], attribution: { text: "DA" } }],
};
const NO_PRICE = { success: false, message: "No market reference price for this crop", code: "not_found" };

const listen = async (server: Server): Promise<string> => {
    await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
    return `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
};
const close = (server: Server) => new Promise<void>((resolve) => {
    server.close(() => resolve());
    server.closeAllConnections();
});
const json = (res: ServerResponse, status: number, body: unknown) => {
    res.writeHead(status, { "Content-Type": "application/json" }).end(JSON.stringify(body));
};
const until = async (done: () => boolean) => {
    for (let i = 0; i < 200 && !done(); i++) await sleep(10);
    assert.ok(done(), "timed out waiting");
};

let fake: Server;
let fakeUrl: string;
let calls: { url: string; key: unknown }[];
let reply: (req: IncomingMessage, res: ServerResponse) => unknown;
let logged: string[];

before(async () => {
    fake = createServer((req, res) => {
        calls.push({ url: req.url!, key: req.headers["x-api-key"] });
        void reply(req, res);
    });
    fakeUrl = await listen(fake);
});
after(() => close(fake));

beforeEach(() => {
    process.env.MARKET_SERVICE_URL = fakeUrl;
    process.env.MARKET_SERVICE_KEY = KEY;
    calls = [];
    logged = [];
    reply = (_req, res) => json(res, 200, PRODUCTS);
    mock.method(console, "error", (...args: unknown[]) => { logged.push(args.map(String).join(" ")); });
});
afterEach(() => {
    mock.restoreAll();
    assert.ok(!logged.join("\n").includes(KEY), "the key was logged");
});

describe("market service client", () => {
    test("forwards the query and the key, and returns the body unchanged", async () => {
        const service = createMarketService();
        assert.deepEqual(await service.listProducts("red onion & co", "Food Products"), { status: 200, body: PRODUCTS });
        await service.listProducts("", "");
        await service.findProduct(4);
        await service.findReference("Kamatis", { region: "Region III - Central Luzon" });

        const urls = calls.map((call) => new URL(call.url, fakeUrl));
        assert.deepEqual(urls.map((url) => url.pathname), ["/v1/products", "/v1/products", "/v1/products/4", "/v1/reference"]);
        assert.deepEqual(urls.map((url) => Object.fromEntries(url.searchParams)), [
            { q: "red onion & co", classification: "Food Products" }, {}, {},
            { crop: "Kamatis", region: "Region III - Central Luzon" },
        ]);
        assert.ok(calls.every((call) => call.key === KEY));
    });

    test("answers a repeat from the cache, and caches each query apart", async () => {
        const service = createMarketService();
        await service.listProducts("tomato");
        assert.deepEqual(await service.listProducts("tomato"), { status: 200, body: PRODUCTS });
        assert.equal(calls.length, 1);
        await service.listProducts("onion");
        assert.equal(calls.length, 2);
    });

    test("identical requests in progress share one call", async () => {
        reply = async (_req, res) => { await sleep(50); json(res, 200, PRODUCTS); };
        const service = createMarketService();
        const answers = await Promise.all([service.listProducts(), service.listProducts(), service.listProducts()]);
        assert.ok(answers.every((answer) => answer.status === 200));
        assert.equal(calls.length, 1);
    });

    test("slow start: 503 first, then 200 from the cache without a second call", async () => {
        let wake = () => {};
        const awake = new Promise<void>((resolve) => { wake = resolve; });
        reply = async (_req, res) => { await awake; json(res, 200, PRODUCTS); };
        const service = createMarketService({ waitMs: 100 });

        assert.deepEqual(await service.listProducts(), { status: 503, body: LOADING });
        // Still asleep: a second try joins the same request.
        assert.equal((await service.listProducts()).status, 503);

        wake();
        await sleep(100);
        assert.deepEqual(await service.listProducts(), { status: 200, body: PRODUCTS });
        assert.deepEqual(await service.listProducts(), { status: 200, body: PRODUCTS });
        assert.equal(calls.length, 1);
    });

    test("a request that outlives its timeout is dropped, and the next try asks again", async () => {
        reply = () => {};
        const service = createMarketService({ requestTimeoutMs: 50 });
        assert.deepEqual(await service.listProducts(), { status: 503, body: LOADING });
        assert.match(logged.join("\n"), /\/v1\/products failed/);
        reply = (_req, res) => json(res, 200, PRODUCTS);
        assert.equal((await service.listProducts()).status, 200);
    });

    test("an old copy is returned at once and refreshed in the background", async () => {
        const service = createMarketService({ freshMs: 0 });
        await service.listProducts();

        const newer = { success: true, data: [] };
        let release = () => {};
        const released = new Promise<void>((resolve) => { release = resolve; });
        reply = async (_req, res) => { await released; json(res, 200, newer); };
        // The refresh is stuck until release(), so these did not wait for it.
        assert.deepEqual((await service.listProducts()).body, PRODUCTS);
        assert.deepEqual((await service.listProducts()).body, PRODUCTS);
        await until(() => calls.length === 2);

        release();
        await sleep(100);
        assert.deepEqual((await service.listProducts()).body, newer);
    });

    test("a failed refresh keeps the old copy", async () => {
        const service = createMarketService({ freshMs: 0 });
        await service.listProducts();
        reply = (_req, res) => json(res, 500, { success: false, message: "Internal", code: "internal" });
        for (let tries = 1; tries <= 2; tries++) {
            assert.deepEqual(await service.listProducts(), { status: 200, body: PRODUCTS });
            await until(() => logged.length === tries);
        }
    });

    test("drops the least recently used entry when full", async () => {
        const service = createMarketService({ maxEntries: 2 });
        await service.findProduct(1);
        await service.findProduct(2);
        await service.findProduct(1);
        await service.findProduct(3);
        calls = [];
        await service.findProduct(1);
        assert.equal(calls.length, 0);
        await service.findProduct(2);
        assert.equal(calls.length, 1);
    });

    test("400 and 404 are passed through", async () => {
        const service = createMarketService();
        const bad = { success: false, message: "crop is required", code: "bad_request" };
        reply = (_req, res) => json(res, 400, bad);
        assert.deepEqual(await service.findReference("x"), { status: 400, body: bad });
        reply = (_req, res) => json(res, 404, NO_PRICE);
        assert.deepEqual(await service.findReference("abaca"), { status: 404, body: NO_PRICE });
    });

    test("any other status is a logged 503, and is not cached", async () => {
        const service = createMarketService();
        for (const status of [401, 403, 429, 500, 502]) {
            reply = (_req, res) => json(res, status, { success: false, message: "secret detail" });
            assert.deepEqual(await service.listProducts(), { status: 503, body: LOADING });
            assert.match(logged.at(-1)!, new RegExp(`answered ${status}`));
        }
        reply = (_req, res) => json(res, 200, PRODUCTS);
        assert.equal((await service.listProducts()).status, 200);
    });

    test("a 404 or 200 that is not the service's own is a 503, not \"no price\"", async () => {
        const service = createMarketService();
        reply = (_req, res) => res.writeHead(404, { "Content-Type": "text/plain" }).end("Not Found");
        assert.deepEqual(await service.findReference("tomato"), { status: 503, body: LOADING });
        reply = (_req, res) => res.writeHead(200, { "Content-Type": "text/html" }).end("<html>Waking up</html>");
        assert.deepEqual(await service.findReference("tomato"), { status: 503, body: LOADING });
        reply = (_req, res) => json(res, 200, { hello: "world" });
        assert.deepEqual(await service.findReference("tomato"), { status: 503, body: LOADING });
    });

    test("does not take the key along a redirect", async () => {
        reply = (_req, res) => res.writeHead(302, { Location: "/elsewhere" }).end();
        assert.equal((await createMarketService().listProducts()).status, 503);
        assert.equal(calls.length, 1);
    });

    test("a malformed key or an unreachable service is a 503, with the key kept out of the log", async () => {
        process.env.MARKET_SERVICE_KEY = `${KEY}\nsecond line`;
        assert.deepEqual(await createMarketService().listProducts(), { status: 503, body: LOADING });
        assert.equal(logged.length, 1);

        process.env.MARKET_SERVICE_KEY = KEY;
        process.env.MARKET_SERVICE_URL = "http://127.0.0.1:1";
        assert.deepEqual(await createMarketService().listProducts(), { status: 503, body: LOADING });
        assert.equal(logged.length, 2);
    });
});

describe("/api/market routes", () => {
    let api: Server;
    let apiUrl: string;
    let MarketModel: typeof import("#models/market.model").MarketModel;
    let modelCalls: string[];

    before(async () => {
        // The model opens its pool on import but only connects on a query.
        Object.assign(process.env, { PGHOST: "127.0.0.1", PGPORT: "1", PGDATABASE: "none", PGUSER: "none", PGPASSWORD: "none", PGSSLMODE: "disable" });
        ({ MarketModel } = await import("#models/market.model"));
        const { default: routes } = await import("#routes/market.routes");
        api = createServer(express().use("/api/market", routes));
        apiUrl = await listen(api);
    });
    after(() => close(api));

    beforeEach(() => {
        modelCalls = [];
        mock.method(MarketModel, "listProducts", async () => { modelCalls.push("listProducts"); return []; });
        mock.method(MarketModel, "findProduct", async () => { modelCalls.push("findProduct"); return undefined; });
        mock.method(MarketModel, "findReference", async () => { modelCalls.push("findReference"); return undefined; });
    });

    const get = async (path: string) => {
        const response = await fetch(`${apiUrl}/api/market${path}`);
        const text = await response.text();
        assert.ok(!text.includes(KEY), "the key was returned");
        return { status: response.status, body: JSON.parse(text) };
    };

    // The routes share one client and its cache, so each test asks for
    // something no other test has.

    test("answer from the service, forwarding only the known query", async () => {
        assert.deepEqual(await get("/products?q=tomato&classification=Food%20Products&scope=everything&x=1"), { status: 200, body: PRODUCTS });
        assert.deepEqual(await get("/products/4?scope="), { status: 200, body: PRODUCTS });
        assert.deepEqual(await get("/reference?crop=tomato&region=NCR&city=Makati"), { status: 200, body: PRODUCTS });
        assert.deepEqual(calls, [
            { url: "/v1/products?q=tomato&classification=Food+Products", key: KEY },
            { url: "/v1/products/4", key: KEY },
            { url: "/v1/reference?crop=tomato&region=NCR", key: KEY },
        ]);
        assert.deepEqual(modelCalls, []);
    });

    test("scope=all asks for OpenSTAT too, and the reference for the seller's city and province", async () => {
        assert.deepEqual(await get("/products?scope=all"), { status: 200, body: PRODUCTS });
        await get("/products/4?scope=all");
        await get("/reference?crop=okra&region=REGION%20III&province=PAMPANGA&city=ANGELES%20CITY&scope=all");
        await get(`/reference?crop=okra&region=NCR&province=&city=${"x".repeat(101)}&scope=all`);
        assert.deepEqual(calls.map((call) => call.url), [
            "/v1/products?scope=all",
            "/v1/products/4?scope=all",
            "/v1/reference?crop=okra&region=REGION+III&province=PAMPANGA&city=ANGELES+CITY&scope=all",
            "/v1/reference?crop=okra&region=NCR&scope=all",
        ]);
    });

    test("the list leaves out PSA's long notes but keeps its attribution", async () => {
        const series = { label: "OKRA, 1 KG", national_avg: 99.89, attribution: { text: "PSA" } };
        reply = (_req, res) => json(res, 200, { success: true, data: [{ market_product_id: 60, series: [{ ...series, notes: "Definition: ..." }] }] });
        const { body } = await get("/products?q=okra&scope=all");
        assert.deepEqual(body.data[0].series, [{ ...series, notes: null }]);
    });

    test("add each market's city where Kubo knows it", async () => {
        const market = (name: string, extra = {}) => ({ region: "NCR", area_type: "market", province_city: name, avg_price: 90, ...extra });
        reply = (_req, res) => json(res, 200, {
            success: true,
            data: {
                market_product_id: 5, areas: [{ region: "NCR", area_type: "region", province_city: "" }],
                markets: [
                    market("Quinta Market"), market("Taguig People's Market"), market("Angeles City Market"), market("Suki Market", { city: "From the service" }),
                    // Same name as a Makati market, but not in NCR.
                    market("Poblacion Public Market", { region: "Region III" }),
                ],
                series_areas: [],
            },
        });
        const { status, body } = await get("/products/5");
        assert.equal(status, 200);
        assert.deepEqual(body.data.markets.map((m: { city: unknown }) => m.city), ["Manila", "Taguig", null, "From the service", null]);
        assert.deepEqual(body.data.areas, [{ region: "NCR", area_type: "region", province_city: "" }]);
        assert.deepEqual(body.data.series_areas, []);
    });

    test("list markets, forwarding only region and q", async () => {
        const markets = { success: true, data: [{ area_code: "mkt:130000000:quinta-market", name: "Quinta Market", city: "Manila" }] };
        reply = (_req, res) => json(res, 200, markets);
        assert.deepEqual(await get("/markets?region=NCR&q=quinta&scope=all"), { status: 200, body: markets });
        assert.deepEqual(await get("/markets"), { status: 200, body: markets });
        assert.deepEqual(calls, [
            { url: "/v1/markets?region=NCR&q=quinta", key: KEY },
            { url: "/v1/markets", key: KEY },
        ]);
    });

    test("ask for one market by its code, still URL-encoded", async () => {
        const market = { success: true, data: { area_code: "mkt:130000000:paco-market", name: "Paco Market", commodities: [] } };
        reply = (_req, res) => json(res, 200, market);
        assert.deepEqual(await get("/markets/mkt%3A130000000%3Apaco-market"), { status: 200, body: market });
        // Unencoded colons from a careless client reach the service encoded all the same.
        assert.deepEqual(await get("/markets/mkt:130000000:paco-market"), { status: 200, body: market });
        assert.deepEqual(calls.map((call) => call.url), ["/v1/markets/mkt%3A130000000%3Apaco-market"]);

        reply = (_req, res) => json(res, 404, { success: false, message: "Market not found", code: "not_found" });
        assert.equal((await get("/markets/mkt%3A130000000%3Anowhere")).status, 404);
        // A slash inside the code stays inside the code.
        await get("/markets/a%2F..%2F..%2Fadmin");
        assert.equal(calls.at(-1)!.url, "/v1/markets/a%2F..%2F..%2Fadmin");
    });

    test("refuse a market code that cannot be one without calling the service", async () => {
        assert.deepEqual(await get(`/markets/${"x".repeat(201)}`), { status: 404, body: { success: false, message: "Market not found" } });
        assert.equal((await get("/markets/%20")).status, 404);
        assert.deepEqual(calls, []);
    });

    test("without the service, no markets are known", async () => {
        delete process.env.MARKET_SERVICE_URL;
        assert.deepEqual(await get("/markets?region=NCR"), { status: 200, body: { success: true, data: [] } });
        assert.equal((await get("/markets/mkt%3A130000000%3Apaco-market")).status, 404);
        assert.deepEqual(calls, []);
        assert.deepEqual(modelCalls, []);
    });

    test("pass a 404 through", async () => {
        reply = (_req, res) => json(res, 404, NO_PRICE);
        assert.deepEqual(await get("/reference?crop=abaca"), { status: 404, body: NO_PRICE });
    });

    test("turn a 401 into a 503 and never fall back to MarketModel", async () => {
        reply = (_req, res) => json(res, 401, { success: false, message: "Unauthorized", code: "unauthorized" });
        for (const path of ["/products?q=401", "/products/401", "/reference?crop=401"]) {
            assert.deepEqual(await get(path), { status: 503, body: LOADING });
        }
        assert.equal(logged.length, 3);
        assert.deepEqual(modelCalls, []);
    });

    test("refuse bad input without calling the service", async () => {
        assert.equal((await get("/products?classification=Nope")).status, 400);
        assert.equal((await get("/reference?crop=%20")).status, 400);
        assert.equal((await get("/products/abc")).status, 404);
        assert.equal((await get("/products/..%2Fadmin")).status, 404);
        assert.deepEqual(calls, []);
        assert.deepEqual(modelCalls, []);
    });

    test("use MarketModel when MARKET_SERVICE_URL is not set", async () => {
        for (const unset of [() => { delete process.env.MARKET_SERVICE_URL; }, () => { process.env.MARKET_SERVICE_URL = ""; }]) {
            unset();
            modelCalls = [];
            assert.deepEqual(await get("/products"), { status: 200, body: { success: true, data: [] } });
            assert.equal((await get("/products/7")).status, 404);
            assert.equal((await get("/reference?crop=rice")).status, 404);
            assert.deepEqual(modelCalls, ["listProducts", "findProduct", "findReference"]);
        }
        assert.deepEqual(calls, []);
    });
});
