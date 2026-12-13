import { Request, Response } from "express";
import { authUserId } from "#middleware/auth.middleware";
import { LegalModel } from "#models/legal.model";
import { isLegalSlug, LEGAL_VERSION, legalDocument, legalDocumentHtml, LegalSlug } from "#legal/legal-documents";

const slugs: LegalSlug[] = ['terms', 'privacy', 'account-deletion'];

/** GET /api/legal: the current version and what documents there are. */
export const getLegalIndex = (_req: Request, res: Response): void => {
    res.json({
        success: true,
        data: { version: LEGAL_VERSION, documents: slugs.map((slug) => ({ slug, title: legalDocument(slug).title })) },
    });
};

/** GET /api/legal/:slug: one document as blocks, for the app to draw. */
export const getLegalDocument = (req: Request<{ slug: string }>, res: Response): void => {
    if (!isLegalSlug(req.params.slug)) {
        res.status(404).json({ success: false, message: 'No such document' });
        return;
    }
    res.json({ success: true, data: legalDocument(req.params.slug) });
};

/** GET /legal/:slug: the public web page, for app store listings and anyone without the app. */
export const getLegalPage = (req: Request<{ slug: string }>, res: Response): void => {
    if (!isLegalSlug(req.params.slug)) {
        res.status(404).type('text/plain').send('Not found');
        return;
    }
    // The page has no scripts and loads nothing from elsewhere.
    res.set('Content-Security-Policy', "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'");
    res.set('X-Content-Type-Options', 'nosniff');
    res.set('Cache-Control', 'public, max-age=300');
    res.type('html').send(legalDocumentHtml(req.params.slug));
};

/**
 * POST /api/legal/accept { version }: the signed-in user accepts the current
 * Terms and Privacy Policy, when asked after they changed. `version` is the
 * one the app showed; if it is not current any more, they are shown the new
 * one instead of agreeing to text they have not seen.
 */
export const acceptLegal = async (req: Request, res: Response): Promise<void> => {
    if (req.body?.version !== LEGAL_VERSION) {
        res.status(409).json({ success: false, message: 'The Terms or Privacy Policy changed again. Please review the latest version.' });
        return;
    }
    const userId = authUserId(res);
    if (await LegalModel.needsAcceptance(userId)) await LegalModel.recordAcceptance(userId, 'update');
    res.json({ success: true, data: { version: LEGAL_VERSION, needs_legal_acceptance: false } });
};
