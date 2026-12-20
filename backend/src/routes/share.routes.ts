import { Router } from "express";
import { createShareLink, resolveShareLink } from "#controllers/share.controller";
import { requireAuth } from "#middleware/auth.middleware";

// Share links for the app: a listing's or profile's code, and what a tapped
// link opens. The public page behind a link is /s/<code> (app.ts).
const router = Router();
router.use(requireAuth);
router.post('/', createShareLink);
router.get('/:code', resolveShareLink);

export default router;
