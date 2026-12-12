import { Router } from "express";
import { getMarket, getMarketProduct, getMarketProducts, getMarketReference, getMarkets } from "#controllers/market.controller";

const router = Router();
router.get('/products', getMarketProducts);
router.get('/products/:id', getMarketProduct);
router.get('/reference', getMarketReference);
router.get('/markets', getMarkets);
router.get('/markets/:code', getMarket);

export default router;
