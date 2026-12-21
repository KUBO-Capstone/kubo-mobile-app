// Bagsakan center photos (migration 018): the admin panel stores them under
// bagsakan/, this server only reads them.
//   npm test
import { before, test } from "node:test";
import assert from "node:assert/strict";

type UploadModule = typeof import("#controllers/upload.controller");
let fromMediaColumn: UploadModule['fromMediaColumn'];
let mediaKeyOf: UploadModule['mediaKeyOf'];
let toStoredMediaUrl: UploadModule['toStoredMediaUrl'];

const key = 'bagsakan/0b6f2a1e-5c3d-4e8f-9a7b-1c2d3e4f5a6b.webp';

before(async () => {
    // Nothing here talks to AWS; the values only shape the URLs.
    process.env.AWS_REGION = 'ap-southeast-1';
    process.env.S3_BUCKET = 'kubo-test';
    delete process.env.MEDIA_BASE_URL;
    ({ fromMediaColumn, mediaKeyOf, toStoredMediaUrl } = await import("#controllers/upload.controller"));
});

test('a center photo key becomes its stored S3 URL, which responses then sign', () => {
    const url = fromMediaColumn(key);
    assert.equal(url, `https://kubo-test.s3.ap-southeast-1.amazonaws.com/${key}`);
    // mediaKeyOf finding it is what lets the JSON middleware swap it for a
    // link the app can load.
    assert.equal(mediaKeyOf(url), key);
});

test('a center photo is never taken as one of the app\'s own uploads', () => {
    const url = fromMediaColumn(key);
    for (const folder of ['products', 'profiles', 'reviews', 'handovers', 'chats'] as const) {
        assert.equal(toStoredMediaUrl(url, folder), undefined, folder);
    }
});

test('anything else under bagsakan/ is not one of ours', () => {
    assert.equal(fromMediaColumn('bagsakan/../products/x.webp'), 'bagsakan/../products/x.webp');
    assert.equal(mediaKeyOf('https://kubo-test.s3.ap-southeast-1.amazonaws.com/bagsakan/photo.webp'), undefined);
});
