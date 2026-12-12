import { Router } from "express";
import { acceptLegal, getLegalDocument, getLegalIndex } from "#controllers/legal.controller";
import { requireAuth } from "#middleware/auth.middleware";

// The Terms of Service, Privacy Policy and account-deletion page for the
// app. The same documents are public web pages at /legal/<slug> (app.ts).
const router = Router();

router.get('/', getLegalIndex);
router.post('/accept', requireAuth, acceptLegal);
router.get('/:slug', getLegalDocument);

export default router;
