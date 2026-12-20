import type { SharedListing, SharedProfile } from "#models/share-link.model";

// The public page behind a share link (/s/<code>), and the preview card the
// tags in it give Messenger, Facebook, Viber and the like. It shows less than
// the app: a listing's photo, crop, price, town and seller's name, never its
// description (sellers type phone numbers there); a public profile's photo,
// name, role, bio and town as its owner's settings allow, and a private one
// only its name. Never a contact number, address or email. Everything else
// (offers, chat) is in the app, which the page offers to open.

/** What the page is about, as it may be shown to anyone. */
export type SharePage =
    | {
        kind: 'listing';
        title: string;
        price: string;
        town: string | null;
        sellerName: string;
        soldOut: boolean;
        hasPhoto: boolean;
    }
    | {
        kind: 'profile';
        name: string;
        isPublic: boolean;
        role: string | null;
        bio: string | null;
        town: string | null;
        hasPhoto: boolean;
    }
    | { kind: 'gone'; what: 'listing' | 'profile' | 'link' };

/** Where the page's links and its preview photo point. */
export interface SharePageLinks {
    /** This page's own address, for og:url. */
    pageUrl: string;
    /** The preview photo (/s/<code>/image); used only when the page has one. */
    imageUrl: string;
    /** Opens the Kubo app at this page (an Android intent link); null off Android. */
    openInAppUrl: string | null;
    /** Where to get the app (APP_DOWNLOAD_URL); null when not set. */
    downloadUrl: string | null;
}

const escapeHtml = (text: string): string =>
    text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;');

/** "SAN JOSE DEL MONTE CITY" as "San Jose Del Monte City": addresses are stored in capitals. NCR stays NCR. */
export const placeName = (value: string): string =>
    value.trim().toLowerCase()
        .replace(/(^|[\s(-])(\p{L})/gu, (_match, before: string, letter: string) => before + letter.toUpperCase())
        .replace(/\bNcr\b/g, 'NCR');

/** "PHP 112 / kg", or "PHP 1,234.50 / kg": whole pesos without centavos, as in the app. */
export const formatPrice = (amount: number, unit: string): string => {
    const whole = Number.isInteger(amount);
    const pesos = amount.toLocaleString('en-PH', { minimumFractionDigits: whole ? 0 : 2, maximumFractionDigits: 2 });
    return `PHP ${pesos} / ${unit}`;
};

/** At most [max] characters, cut at a word with an ellipsis. */
const clip = (text: string, max: number): string => {
    const flat = text.replace(/\s+/g, ' ').trim();
    if (flat.length <= max) return flat;
    const cut = flat.slice(0, max - 1);
    const space = cut.lastIndexOf(' ');
    return `${(space > max / 2 ? cut.slice(0, space) : cut).trimEnd()}…`;
};

/** What a shared listing's page shows; gone once removed or its seller's account is deleted. */
export const listingPage = (listing: SharedListing | undefined): SharePage => {
    if (!listing || listing.status === 'delisted' || listing.seller_deleted) return { kind: 'gone', what: 'listing' };
    const town = listing.town?.trim() ? placeName(listing.town) : null;
    return {
        kind: 'listing',
        title: listing.crop_name,
        price: formatPrice(listing.base_price, listing.unit_measurement),
        town,
        sellerName: listing.seller_name,
        soldOut: listing.status !== 'available',
        hasPhoto: listing.cover_photo !== null,
    };
};

/** Whether the profile's photo may be on its page and preview: public profiles only. */
export const profilePhotoShown = (profile: SharedProfile): boolean => profile.privacy.public_profile && profile.photo !== null;

/** What a shared profile's page shows, as its owner's privacy settings allow. */
export const profilePage = (profile: SharedProfile | undefined): SharePage => {
    if (!profile || profile.deleted) return { kind: 'gone', what: 'profile' };
    const name = `${profile.first_name} ${profile.last_name}`.trim();
    const privacy = profile.privacy;
    if (!privacy.public_profile) {
        return { kind: 'profile', name, isPublic: false, role: null, bio: null, town: null, hasPhoto: false };
    }
    const role = profile.role === 'farmer' ? 'Farmer' : profile.role === 'consumer' ? 'Buyer' : null;
    const bio = privacy.show_bio && profile.bio?.trim() ? clip(profile.bio, 280) : null;
    const town = privacy.show_location && profile.location?.trim() ? placeName(profile.location) : null;
    return { kind: 'profile', name, isPublic: true, role, bio, town, hasPhoto: profilePhotoShown(profile) };
};

/** "Ermita · sold by Maria Santos" */
const listingLine = (page: Extract<SharePage, { kind: 'listing' }>): string =>
    `${page.town ? `${page.town} · ` : ''}sold by ${page.sellerName}`;

/** The preview card's title and line under it. */
export const previewText = (page: SharePage): { title: string; description: string } => {
    switch (page.kind) {
        case 'listing':
            return {
                title: `${page.title} · ${page.price}`,
                description: `${listingLine(page)}${page.soldOut ? ' · Sold out' : ''}`,
            };
        case 'profile': {
            if (!page.isPublic) return { title: `${page.name} on Kubo`, description: 'A Kubo member' };
            const about = [page.role ? `${page.role} on Kubo` : 'On Kubo', page.town].filter(Boolean).join(' · ');
            return { title: `${page.name} on Kubo`, description: page.bio ? `${about}. ${clip(page.bio, 160)}` : about };
        }
        case 'gone':
            return {
                title: 'Kubo',
                description: page.what === 'link' ? 'This link does not work.' : `This ${page.what} is no longer on Kubo.`,
            };
    }
};

const styles = `
*{box-sizing:border-box}
body{margin:0;font:16px/1.5 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;color:#1d2a1f;background:#f3f6f4}
main{max-width:28rem;margin:0 auto;padding:1.25rem 1rem 3rem}
.brand{color:#007537;font-weight:800;font-size:1.25rem;margin:0 0 1rem}
.card{background:#fff;border:1px solid #e2e8e4;border-radius:16px;overflow:hidden}
.photo{display:block;width:100%;aspect-ratio:4/3;object-fit:cover;background:#e9efeb}
.avatar{display:block;width:96px;height:96px;border-radius:50%;object-fit:cover;margin:1.25rem auto 0;background:#e9efeb}
.body{padding:1rem 1.25rem 1.25rem}
.profile .body{text-align:center}
h1{font-size:1.35rem;margin:0 0 .25rem}
.price{font-weight:800;font-size:1.15rem;margin:0 0 .25rem}
.meta{color:#5f6b63;margin:0}
.bio{margin:.75rem 0 0;white-space:pre-line}
.badge{display:inline-block;margin-top:.5rem;padding:.15rem .6rem;border-radius:999px;background:#fdecea;color:#b3261e;font-size:.85rem;font-weight:700}
.actions{display:grid;gap:.6rem;margin-top:1.25rem}
.button{display:block;text-align:center;text-decoration:none;font-weight:700;padding:.85rem 1rem;border-radius:12px;border:1.5px solid #007537;color:#007537;background:#fff}
.button.primary{background:#007537;color:#fff}
.note{color:#5f6b63;font-size:.9rem;text-align:center;margin:1rem 0 0}
`;

const meta = (property: string, content: string): string =>
    `<meta property="${property}" content="${escapeHtml(content)}">`;

/** The whole page: preview tags, what [page] may show, and the buttons. */
export const renderSharePage = (page: SharePage, links: SharePageLinks): string => {
    const { title, description } = previewText(page);
    const hasPhoto = page.kind !== 'gone' && page.hasPhoto;
    const head = [
        '<meta charset="utf-8">',
        '<meta name="viewport" content="width=device-width, initial-scale=1">',
        // Shared links are for the people they were sent to, not search engines.
        '<meta name="robots" content="noindex, nofollow">',
        '<meta name="referrer" content="no-referrer">',
        `<title>${escapeHtml(title)}</title>`,
        `<meta name="description" content="${escapeHtml(description)}">`,
        meta('og:site_name', 'Kubo'),
        meta('og:type', page.kind === 'profile' ? 'profile' : 'website'),
        meta('og:title', title),
        meta('og:description', description),
        meta('og:url', links.pageUrl),
        ...(hasPhoto ? [meta('og:image', links.imageUrl), meta('og:image:alt', page.kind === 'listing' ? page.title : title)] : []),
        `<meta name="twitter:card" content="${hasPhoto && page.kind === 'listing' ? 'summary_large_image' : 'summary'}">`,
        `<style>${styles}</style>`,
    ].join('\n');

    let card: string;
    switch (page.kind) {
        case 'listing':
            card = `<article class="card">
${page.hasPhoto ? `<img class="photo" src="${escapeHtml(links.imageUrl)}" alt="${escapeHtml(page.title)}">` : ''}
<div class="body">
<h1>${escapeHtml(page.title)}</h1>
<p class="price">${escapeHtml(page.price)}</p>
<p class="meta">${escapeHtml(listingLine(page))}</p>
${page.soldOut ? '<span class="badge">Sold out</span>' : ''}
</div>
</article>`;
            break;
        case 'profile':
            card = `<article class="card profile">
${page.hasPhoto ? `<img class="avatar" src="${escapeHtml(links.imageUrl)}" alt="">` : ''}
<div class="body">
<h1>${escapeHtml(page.name)}</h1>
${page.isPublic
                ? `<p class="meta">${escapeHtml([page.role, page.town].filter(Boolean).join(' · ') || 'On Kubo')}</p>
${page.bio ? `<p class="bio">${escapeHtml(page.bio)}</p>` : ''}`
                : '<p class="meta">This profile is private.</p>'}
</div>
</article>`;
            break;
        case 'gone':
            card = `<article class="card"><div class="body"><h1>${escapeHtml(description)}</h1>
<p class="meta">There is more fresh produce in the Kubo app.</p></div></article>`;
            break;
    }

    const buttons = [
        links.openInAppUrl && page.kind !== 'gone'
            ? `<a class="button primary" href="${escapeHtml(links.openInAppUrl)}">Open in Kubo</a>`
            : '',
        links.downloadUrl
            ? `<a class="button${links.openInAppUrl && page.kind !== 'gone' ? '' : ' primary'}" href="${escapeHtml(links.downloadUrl)}" rel="noopener">Get the app</a>`
            : '',
    ].filter(Boolean).join('\n');

    return `<!DOCTYPE html>
<html lang="en">
<head>
${head}
</head>
<body>
<main>
<p class="brand">Kubo</p>
${card}
${buttons ? `<div class="actions">${buttons}</div>` : ''}
<p class="note">Offers and chat happen in the Kubo app.</p>
</main>
</body>
</html>
`;
};

/**
 * The link that opens the Kubo app at [pageUrl] on Android, even from a
 * browser built into another app. Without the app, Android goes to
 * [fallbackUrl] (where to get it), or stays on this page.
 */
export const openInAppUrl = (pageUrl: string, androidPackage: string, fallbackUrl: string | null): string => {
    const url = new URL(pageUrl);
    const fallback = fallbackUrl ? `S.browser_fallback_url=${encodeURIComponent(fallbackUrl)};` : '';
    return `intent://${url.host}${url.pathname}#Intent;scheme=${url.protocol.replace(':', '')};package=${androidPackage};${fallback}end`;
};
