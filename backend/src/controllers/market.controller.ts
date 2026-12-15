import { Request, Response } from "express";
import { isRowId } from "#database/pg";
import { marketCity } from "#market/market-areas";
import { CLASSIFICATIONS, MarketClassification, MarketModel } from "#models/market.model";
import { MarketAnswer, MarketScope, marketService, usesMarketService } from "#services/market-service";

// Read-only reference data; no identity involved, so nothing to trust here.
//
// Prices come from the kubo-market-price service when MARKET_SERVICE_URL is
// set, otherwise from Kubo's own market tables. Never from both: the two
// number their products differently, so when the service fails the answer is
// its 503, not MarketModel's.

const send = (res: Response, { status, body }: MarketAnswer): void => {
    res.status(status).json(body);
};

type Row = Record<string, unknown>;
const isRow = (value: unknown): value is Row => value !== null && typeof value === 'object' && !Array.isArray(value);

// The service sends each market's name but not its city. Add the city Kubo
// knows (NCR's markets, market-areas.ts), as MarketModel does, so the app can
// group a region's markets by city. The rest of the body is left as sent.
const withMarketCities = (answer: MarketAnswer): MarketAnswer => {
    const body = answer.body;
    if (answer.status !== 200 || !isRow(body) || !isRow(body.data) || !Array.isArray(body.data.markets)) return answer;
    const markets = body.data.markets.map((market: unknown) => {
        if (!isRow(market) || market.city !== undefined) return market;
        const { region, province_city: name } = market;
        return { ...market, city: typeof region === 'string' && typeof name === 'string' ? marketCity(region, name) : null };
    });
    return { status: 200, body: { ...body, data: { ...body.data, markets } } };
};

// Each PSA series carries PSA's full technical notes, most of the list's
// size, and the list does not show them. Its attribution stays.
const withoutSeriesNotes = (answer: MarketAnswer): MarketAnswer => {
    const body = answer.body;
    if (answer.status !== 200 || !isRow(body) || !Array.isArray(body.data)) return answer;
    const data = body.data.map((product: unknown) => {
        if (!isRow(product) || !Array.isArray(product.series)) return product;
        return { ...product, series: product.series.map((series: unknown) => (isRow(series) ? { ...series, notes: null } : series)) };
    });
    return { status: 200, body: { ...body, data } };
};

// Today's app asks for scope=all (DA and PSA OpenSTAT). Older versions do not
// and would label PSA prices as placeholder data, so they keep DA only.
const scopeOf = (req: Request): MarketScope | undefined => (req.query.scope === 'all' ? 'all' : undefined);

// An address part from the query; nothing in an address is this long.
const placeName = (value: unknown): string | undefined => (typeof value === 'string' && value.length <= 100 ? value.trim() || undefined : undefined);

const productNotFound: MarketAnswer = { status: 404, body: { success: false, message: 'Market product not found' } };

export const getMarketProducts = async (req: Request, res: Response): Promise<void> => {
    const query = typeof req.query.q === 'string' ? req.query.q : '';
    const raw = typeof req.query.classification === 'string' ? req.query.classification : '';
    if (raw && !CLASSIFICATIONS.includes(raw as MarketClassification)) {
        res.status(400).json({ success: false, message: `classification must be one of: ${CLASSIFICATIONS.join(', ')}` });
        return;
    }
    if (usesMarketService()) {
        send(res, withoutSeriesNotes(await marketService.listProducts(query, raw, scopeOf(req))));
        return;
    }
    res.json({ success: true, data: await MarketModel.listProducts(query, raw ? (raw as MarketClassification) : undefined) });
};

export const getMarketProduct = async (req: Request, res: Response): Promise<void> => {
    const productId = Number(req.params.id);
    if (usesMarketService()) {
        send(res, isRowId(productId) ? withMarketCities(await marketService.findProduct(productId, scopeOf(req))) : productNotFound);
        return;
    }
    const product = await MarketModel.findProduct(productId);
    if (!product) {
        send(res, productNotFound);
        return;
    }
    res.json({ success: true, data: product });
};

// Reference price for a listing: `crop` is the listing's crop_name, `region`
// the seller's region label in either short or long form, `province` and
// `city` the rest of their public address. With scope=all the service compares
// with the closest of city, province and region that has a price. 404 when no market
// product matches, so the listing page can simply show nothing.
export const getMarketReference = async (req: Request, res: Response): Promise<void> => {
    const crop = typeof req.query.crop === 'string' ? req.query.crop : '';
    const region = typeof req.query.region === 'string' ? req.query.region : undefined;
    if (!crop.trim()) {
        res.status(400).json({ success: false, message: 'crop is required' });
        return;
    }
    if (usesMarketService()) {
        const scope = scopeOf(req);
        // Without scope=all the service looks at the region only.
        const place = scope ? { region, province: placeName(req.query.province), city: placeName(req.query.city) } : { region };
        send(res, await marketService.findReference(crop, place, scope));
        return;
    }
    const reference = await MarketModel.findReference(crop, region);
    if (!reference) {
        res.status(404).json({ success: false, message: 'No market reference price for this crop' });
        return;
    }
    res.json({ success: true, data: reference });
};

// DA markets and what each prices today. Only the service knows markets by
// code: Kubo's own tables (the rollback) list none, so without it the list
// is empty and every market is not found.

// Codes look like 'mkt:130000000:quinta-market'. Anything far longer is not
// one, and is not worth a request or a cache entry.
const MAX_MARKET_CODE = 200;
const marketNotFound: MarketAnswer = { status: 404, body: { success: false, message: 'Market not found' } };

export const getMarkets = async (req: Request, res: Response): Promise<void> => {
    const region = typeof req.query.region === 'string' ? req.query.region : undefined;
    const q = typeof req.query.q === 'string' ? req.query.q : undefined;
    if (!usesMarketService()) {
        res.json({ success: true, data: [] });
        return;
    }
    send(res, await marketService.listMarkets(region, q));
};

export const getMarket = async (req: Request, res: Response): Promise<void> => {
    const code = typeof req.params.code === 'string' ? req.params.code.trim() : '';
    if (!usesMarketService() || !code || code.length > MAX_MARKET_CODE) {
        send(res, marketNotFound);
        return;
    }
    send(res, await marketService.findMarket(code));
};
