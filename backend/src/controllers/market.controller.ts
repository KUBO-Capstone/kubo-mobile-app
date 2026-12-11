import { Request, Response } from "express";
import { isRowId } from "#database/pg";
import { CLASSIFICATIONS, MarketClassification, MarketModel } from "#models/market.model";
import { MarketAnswer, marketService, usesMarketService } from "#services/market-service";

// Read-only reference data; no identity involved, so nothing to trust here.
//
// Prices come from the kubo-market-price service when MARKET_SERVICE_URL is
// set, otherwise from Kubo's own market tables. Never from both: the two
// number their products differently, so when the service fails the answer is
// its 503, not MarketModel's.

const send = (res: Response, { status, body }: MarketAnswer): void => {
    res.status(status).json(body);
};

const productNotFound: MarketAnswer = { status: 404, body: { success: false, message: 'Market product not found' } };

export const getMarketProducts = async (req: Request, res: Response): Promise<void> => {
    const query = typeof req.query.q === 'string' ? req.query.q : '';
    const raw = typeof req.query.classification === 'string' ? req.query.classification : '';
    if (raw && !CLASSIFICATIONS.includes(raw as MarketClassification)) {
        res.status(400).json({ success: false, message: `classification must be one of: ${CLASSIFICATIONS.join(', ')}` });
        return;
    }
    if (usesMarketService()) {
        send(res, await marketService.listProducts(query, raw));
        return;
    }
    res.json({ success: true, data: await MarketModel.listProducts(query, raw ? (raw as MarketClassification) : undefined) });
};

export const getMarketProduct = async (req: Request, res: Response): Promise<void> => {
    const productId = Number(req.params.id);
    if (usesMarketService()) {
        send(res, isRowId(productId) ? await marketService.findProduct(productId) : productNotFound);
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
// the seller's region label in either short or long form. 404 when no market
// product matches, so the listing page can simply show nothing.
export const getMarketReference = async (req: Request, res: Response): Promise<void> => {
    const crop = typeof req.query.crop === 'string' ? req.query.crop : '';
    const region = typeof req.query.region === 'string' ? req.query.region : undefined;
    if (!crop.trim()) {
        res.status(400).json({ success: false, message: 'crop is required' });
        return;
    }
    if (usesMarketService()) {
        send(res, await marketService.findReference(crop, region));
        return;
    }
    const reference = await MarketModel.findReference(crop, region);
    if (!reference) {
        res.status(404).json({ success: false, message: 'No market reference price for this crop' });
        return;
    }
    res.json({ success: true, data: reference });
};
