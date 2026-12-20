import { Request, Response } from "express";
import { viewableMediaUrl } from "#controllers/upload.controller";
import { ShareLinkModel } from "#models/share-link.model";
import { isShareCode, isShareTargetType, ShareTarget } from "#share/share-code";
import { androidCertFingerprints, androidPackage, appDownloadUrl } from "#share/share-config";
import { listingPage, openInAppUrl, profilePage, profilePhotoShown, renderSharePage, SharePage } from "#share/share-page";

// Share links: https://<this server>/s/<code>. The app asks for a listing's
// or profile's code when someone taps Share (POST /api/share) and opens the
// listing or profile when a link is tapped on a phone with Kubo
// (GET /api/share/:code). Anyone else gets a public page with a preview card
// and buttons to open or get the app (GET /s/:code). Its settings are in
// share/share-config.ts.

const readId = (value: unknown): number | undefined => {
    const n = Number(value);
    return Number.isInteger(n) && n > 0 ? n : undefined;
};

// This server's address as people reach it, for the absolute links a preview
// card needs. A spoofed Host only changes the page sent back to whoever
// spoofed it.
const publicOrigin = (req: Request): string => {
    const configured = process.env.PUBLIC_BASE_URL?.trim().replace(/\/+$/, '');
    if (configured) return configured;
    const proto = (req.get('x-forwarded-proto') ?? req.protocol).split(',')[0].trim();
    return `${proto === 'https' ? 'https' : 'http'}://${req.get('host')}`;
};

/** What [target]'s page shows now: gone once the listing is removed or the account deleted. */
const pageFor = async (target: ShareTarget | undefined): Promise<SharePage> => {
    if (!target) return { kind: 'gone', what: 'link' };
    return target.type === 'listing'
        ? listingPage(await ShareLinkModel.listing(target.id))
        : profilePage(await ShareLinkModel.profile(target.id));
};

const goneMessage = (what: 'listing' | 'profile' | 'link'): string =>
    what === 'link' ? 'This link does not work' : `This ${what} is no longer on Kubo`;

/** POST /api/share { type: 'listing' | 'profile', id }: its share code, made on its first share. */
export const createShareLink = async (req: Request, res: Response): Promise<void> => {
    const type = req.body?.type;
    const id = readId(req.body?.id);
    if (!isShareTargetType(type) || !id) {
        res.status(400).json({ success: false, message: 'type (listing or profile) and id are required' });
        return;
    }
    const page = await pageFor({ type, id });
    if (page.kind === 'gone') {
        res.status(404).json({ success: false, message: goneMessage(type) });
        return;
    }
    const code = await ShareLinkModel.codeFor({ type, id });
    res.json({ success: true, data: { code } });
};

/**
 * GET /api/share/:code: what a tapped link opens, for the app. A profile
 * comes with the name to show while it loads.
 */
export const resolveShareLink = async (req: Request<{ code: string }>, res: Response): Promise<void> => {
    const target = await ShareLinkModel.find(req.params.code);
    const page = await pageFor(target);
    if (!target || page.kind === 'gone') {
        res.status(404).json({ success: false, message: goneMessage(page.kind === 'gone' ? page.what : 'link') });
        return;
    }
    res.json({ success: true, data: { ...target, ...(page.kind === 'profile' ? { name: page.name } : {}) } });
};

/** GET /s/:code: the page anyone with the link sees, with the tags for its preview card. */
export const getSharePage = async (req: Request<{ code: string }>, res: Response): Promise<void> => {
    const code = req.params.code;
    const valid = isShareCode(code);
    const page = await pageFor(valid ? await ShareLinkModel.find(code) : undefined);
    const origin = publicOrigin(req);
    const pageUrl = valid ? `${origin}/s/${code}` : `${origin}/`;
    const download = appDownloadUrl();
    // The intent link only means something on Android; elsewhere the page
    // offers the download alone.
    const onAndroid = /Android/i.test(req.get('user-agent') ?? '');
    const html = renderSharePage(page, {
        pageUrl,
        imageUrl: `${pageUrl}/image`,
        openInAppUrl: onAndroid && valid ? openInAppUrl(pageUrl, androidPackage(), download) : null,
        downloadUrl: download,
    });
    // No scripts; the photo comes from this server, which sends it on to S3.
    res.set('Content-Security-Policy', "default-src 'none'; img-src 'self' https:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'");
    res.set('X-Content-Type-Options', 'nosniff');
    res.set('X-Robots-Tag', 'noindex, nofollow');
    res.set('Cache-Control', 'private, max-age=300');
    res.set('Vary', 'User-Agent');
    res.status(page.kind === 'gone' ? 404 : 200).type('html').send(html);
};

/**
 * GET /s/:code/image: the page's photo. Sends a fresh link to it, because
 * stored photo links expire after a few days and a preview card is fetched
 * again later. Only a photo the page shows: a listing's cover, a public
 * profile's photo.
 */
export const getSharePageImage = async (req: Request<{ code: string }>, res: Response): Promise<void> => {
    const target = await ShareLinkModel.find(req.params.code);
    let photo: string | null = null;
    if (target?.type === 'listing') {
        const listing = await ShareLinkModel.listing(target.id);
        if (listing && listingPage(listing).kind === 'listing') photo = listing.cover_photo;
    } else if (target?.type === 'profile') {
        const profile = await ShareLinkModel.profile(target.id);
        if (profile && profilePage(profile).kind === 'profile' && profilePhotoShown(profile)) photo = profile.photo;
    }
    if (!photo) {
        res.status(404).type('text/plain').send('Not found');
        return;
    }
    res.set('Cache-Control', 'public, max-age=3600');
    res.redirect(302, await viewableMediaUrl(photo));
};

/**
 * GET /.well-known/assetlinks.json: tells Android that links to this server
 * belong to the Kubo app signed with these keys, so tapping one opens the
 * app instead of the browser. Empty until ANDROID_CERT_SHA256 is set.
 */
export const getAssetLinks = (_req: Request, res: Response): void => {
    const fingerprints = androidCertFingerprints();
    res.set('Cache-Control', 'public, max-age=300');
    res.json(fingerprints.length === 0 ? [] : [{
        relation: ['delegate_permission/common.handle_all_urls'],
        target: { namespace: 'android_app', package_name: androidPackage(), sha256_cert_fingerprints: fingerprints },
    }]);
};
