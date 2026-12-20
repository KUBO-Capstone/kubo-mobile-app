import { test } from "node:test";
import assert from "node:assert/strict";
import type { SharedListing, SharedProfile } from "#models/share-link.model";
import { isShareCode, newShareCode, shareCodeLength } from "#share/share-code";
import { androidCertFingerprints, appDownloadUrl } from "#share/share-config";
import { readPrivacy } from "#utils/profile-visibility";
import {
    formatPrice,
    listingPage,
    openInAppUrl,
    placeName,
    previewText,
    profilePage,
    renderSharePage,
    SharePageLinks,
} from "#share/share-page";

const links: SharePageLinks = {
    pageUrl: 'https://kubo.example/s/AbCdEf1234',
    imageUrl: 'https://kubo.example/s/AbCdEf1234/image',
    openInAppUrl: 'intent://kubo.example/s/AbCdEf1234#Intent;scheme=https;package=com.kubo.app;end',
    downloadUrl: 'https://drive.example/kubo.apk',
};

const listing = (overrides: Partial<SharedListing> = {}): SharedListing => ({
    crop_name: 'Mango',
    base_price: 112,
    unit_measurement: 'kg',
    status: 'available',
    seller_name: 'Leonard Pueblos',
    seller_deleted: false,
    town: 'ERMITA',
    province: 'NCR, CITY OF MANILA, FIRST DISTRICT',
    cover_photo: 'https://bucket.s3.amazonaws.com/products/6/a.jpg',
    ...overrides,
});

const profile = (overrides: Partial<SharedProfile> = {}, privacy: Partial<SharedProfile['privacy']> = {}): SharedProfile => ({
    first_name: 'Leonard',
    last_name: 'Pueblos',
    role: 'farmer',
    bio: 'Third-generation mango grower.',
    location: 'ERMITA, MANILA',
    photo: 'https://bucket.s3.amazonaws.com/profiles/5/me.jpg',
    privacy: readPrivacy({ show_contact_number: true, ...privacy }),
    deleted: false,
    ...overrides,
});

test('codes are 10 random letters and digits, and only those are looked up', () => {
    const codes = new Set(Array.from({ length: 500 }, newShareCode));
    assert.equal(codes.size, 500);
    for (const code of codes) {
        assert.equal(code.length, shareCodeLength);
        assert.ok(isShareCode(code), code);
    }
    for (const bad of ['', '6', 'AbCdEf123', 'AbCdEf12345', 'AbCdEf123!', '../../etc1', 'AbCdEf 123']) {
        assert.equal(isShareCode(bad), false, bad);
    }
});

test('a listing shows its photo, crop, price, town and seller, and nothing else', () => {
    const page = listingPage(listing());
    assert.deepEqual(page, {
        kind: 'listing',
        title: 'Mango',
        price: 'PHP 112 / kg',
        town: 'Ermita',
        sellerName: 'Leonard Pueblos',
        soldOut: false,
        hasPhoto: true,
    });
    assert.deepEqual(previewText(page), { title: 'Mango · PHP 112 / kg', description: 'Ermita · sold by Leonard Pueblos' });

    const html = renderSharePage(page, links);
    assert.match(html, /<meta property="og:title" content="Mango · PHP 112 \/ kg">/);
    assert.match(html, /<meta property="og:image" content="https:\/\/kubo.example\/s\/AbCdEf1234\/image">/);
    assert.match(html, /<meta name="robots" content="noindex, nofollow">/);
    assert.match(html, /Open in Kubo/);
    assert.match(html, /Get the app/);
    // The stored photo address is never on the page: the image route sends a fresh one.
    assert.doesNotMatch(html, /s3\.amazonaws/);
});

test('a sold-out listing says so; a removed one, or one whose seller left, is gone', () => {
    const soldOut = listingPage(listing({ status: 'out of stock' }));
    assert.equal(soldOut.kind === 'listing' && soldOut.soldOut, true);
    assert.match(previewText(soldOut).description, / · Sold out$/);
    assert.match(renderSharePage(soldOut, links), /class="badge">Sold out/);

    for (const gone of [listingPage(listing({ status: 'delisted' })), listingPage(listing({ seller_deleted: true })), listingPage(undefined)]) {
        assert.deepEqual(gone, { kind: 'gone', what: 'listing' });
        const html = renderSharePage(gone, links);
        assert.match(html, /This listing is no longer on Kubo\./);
        assert.doesNotMatch(html, /Mango|Leonard|og:image|Open in Kubo/);
    }
});

test('a listing without a photo has no image tag', () => {
    const html = renderSharePage(listingPage(listing({ cover_photo: null })), links);
    assert.doesNotMatch(html, /og:image|<img/);
});

test('a public profile shows photo, name, role, bio and town, never the contact number', () => {
    const page = profilePage(profile());
    assert.deepEqual(page, {
        kind: 'profile',
        name: 'Leonard Pueblos',
        isPublic: true,
        role: 'Farmer',
        bio: 'Third-generation mango grower.',
        town: 'Ermita, Manila',
        hasPhoto: true,
    });
    assert.deepEqual(previewText(page), {
        title: 'Leonard Pueblos on Kubo',
        description: 'Farmer on Kubo · Ermita, Manila. Third-generation mango grower.',
    });
    // SharedProfile has no contact number, email or address to show at all;
    // show_contact_number being on changes nothing.
    assert.doesNotMatch(renderSharePage(page, links), /contact|09\d{9}|@/i);
});

test('a profile hides what its owner turned off', () => {
    const page = profilePage(profile({}, { show_bio: false, show_location: false }));
    assert.equal(page.kind === 'profile' && page.bio, null);
    assert.equal(page.kind === 'profile' && page.town, null);
    assert.doesNotMatch(renderSharePage(page, links), /mango grower|Ermita/);
});

test('a private profile shows only the name: no photo, role, bio or town', () => {
    const page = profilePage(profile({}, { public_profile: false }));
    assert.deepEqual(page, { kind: 'profile', name: 'Leonard Pueblos', isPublic: false, role: null, bio: null, town: null, hasPhoto: false });
    const html = renderSharePage(page, links);
    assert.match(html, /This profile is private\./);
    assert.doesNotMatch(html, /og:image|<img|Farmer|mango|Ermita/);
});

test('a deleted account is gone', () => {
    assert.deepEqual(profilePage(profile({ deleted: true })), { kind: 'gone', what: 'profile' });
    assert.deepEqual(profilePage(undefined), { kind: 'gone', what: 'profile' });
});

test('what people typed is escaped, so it cannot add tags or scripts to the page', () => {
    const page = listingPage(listing({ crop_name: '<script>alert(1)</script>"><img src=x>', seller_name: 'A & "B" <i>' }));
    const html = renderSharePage(page, links);
    assert.doesNotMatch(html, /<script>|<img src=x>|<i>/);
    assert.match(html, /&lt;script&gt;alert\(1\)&lt;\/script&gt;&quot;&gt;&lt;img src=x&gt;/);
    assert.match(html, /A &amp; &quot;B&quot; &lt;i&gt;/);

    const bio = renderSharePage(profilePage(profile({ bio: '</p><script>x</script>' })), links);
    assert.doesNotMatch(bio, /<script>x/);
});

test('without a download link or off Android, the page leaves those buttons out', () => {
    const page = listingPage(listing());
    const html = renderSharePage(page, { ...links, openInAppUrl: null, downloadUrl: null });
    assert.doesNotMatch(html, /Open in Kubo|Get the app/);
    const downloadOnly = renderSharePage(page, { ...links, openInAppUrl: null });
    assert.match(downloadOnly, /class="button primary" href="https:\/\/drive.example\/kubo.apk"/);
});

test('long bios are cut at a word', () => {
    const page = profilePage(profile({ bio: 'word '.repeat(200) }));
    assert.ok(page.kind === 'profile' && page.bio !== null && page.bio.length <= 280 && page.bio.endsWith('…'));
});

test('prices and places read the way the app writes them', () => {
    assert.equal(formatPrice(112, 'kg'), 'PHP 112 / kg');
    assert.equal(formatPrice(1234.5, 'kg'), 'PHP 1,234.50 / kg');
    assert.equal(placeName('SAN JOSE DEL MONTE CITY'), 'San Jose Del Monte City');
    assert.equal(placeName('CITY OF MANILA (FIRST DISTRICT)'), 'City Of Manila (First District)');
    assert.equal(placeName('ERMITA, NCR'), 'Ermita, NCR');
});

test('the open-in-app link names the app and where to go without it', () => {
    assert.equal(
        openInAppUrl('https://kubo.example/s/AbCdEf1234', 'com.kubo.app', 'https://drive.example/kubo.apk?x=1&y=2'),
        'intent://kubo.example/s/AbCdEf1234#Intent;scheme=https;package=com.kubo.app;'
            + 'S.browser_fallback_url=https%3A%2F%2Fdrive.example%2Fkubo.apk%3Fx%3D1%26y%3D2;end',
    );
    assert.equal(
        openInAppUrl('https://kubo.example/s/AbCdEf1234', 'com.kubo.app', null),
        'intent://kubo.example/s/AbCdEf1234#Intent;scheme=https;package=com.kubo.app;end',
    );
});

/** Runs [body] with the environment variable [name] set to [value] (removed when undefined), then puts it back. */
const withEnv = (name: string, value: string | undefined, body: () => void): void => {
    const saved = process.env[name];
    if (value === undefined) delete process.env[name];
    else process.env[name] = value;
    try {
        body();
    } finally {
        if (saved === undefined) delete process.env[name];
        else process.env[name] = saved;
    }
};

test('only well-formed signing key fingerprints are published', () => {
    const good = Array.from({ length: 32 }, (_, i) => i.toString(16).padStart(2, '0')).join(':');
    assert.deepEqual(androidCertFingerprints(` ${good} , nonsense,AB:CD`), [good.toUpperCase()]);
    assert.deepEqual(androidCertFingerprints(''), []);
    // With nothing passed, ANDROID_CERT_SHA256 is read.
    withEnv('ANDROID_CERT_SHA256', undefined, () => assert.deepEqual(androidCertFingerprints(), []));
    withEnv('ANDROID_CERT_SHA256', good, () => assert.deepEqual(androidCertFingerprints(), [good.toUpperCase()]));
});

test('the download button only takes an https address', () => {
    assert.equal(appDownloadUrl(' https://drive.google.com/file/d/abc/view '), 'https://drive.google.com/file/d/abc/view');
    for (const bad of ['', '   ', 'http://drive.example/kubo.apk', 'javascript:alert(1)', 'https://a b']) {
        assert.equal(appDownloadUrl(bad), null, bad);
    }
    // With nothing passed, APP_DOWNLOAD_URL is read.
    withEnv('APP_DOWNLOAD_URL', undefined, () => assert.equal(appDownloadUrl(), null));
    withEnv('APP_DOWNLOAD_URL', 'https://drive.example/kubo.apk', () => assert.equal(appDownloadUrl(), 'https://drive.example/kubo.apk'));
});
