import { after, before, test } from "node:test";
import assert from "node:assert/strict";
import type { Server } from "node:http";
import { crc32, deflateSync } from "node:zlib";
import express from "express";
import sharp from "sharp";

// Uploaded photos are stored as upright WebPs, at most 1600 px on a side,
// with no EXIF (which can carry the GPS position a photo was taken at).
// S3 is stubbed: nothing here talks to AWS.

type Processing = typeof import("#services/image-processing");
let optimizeImage: Processing['optimizeImage'];
let UnreadableImageError: Processing['UnreadableImageError'];
const sent: Array<{ Key: string; ContentType: string; Body: Buffer }> = [];
let server: Server;
let base = '';

before(async () => {
    process.env.AWS_REGION ??= 'ap-southeast-1';
    process.env.S3_BUCKET ??= 'kubo-test-bucket';
    ({ optimizeImage, UnreadableImageError } = await import("#services/image-processing"));
    const { s3 } = await import("#config/aws");
    // Record what would have been written, and answer as S3 does.
    (s3 as unknown as { send: (command: { input: Record<string, unknown> }) => Promise<unknown> }).send = async (command) => {
        sent.push(command.input as never);
        return {};
    };
    const { receiveImages } = await import("#controllers/upload.controller");
    const app = express();
    app.post('/photos', receiveImages({ field: 'photos', folder: 'products', maxFiles: 3, maxBytes: 8 * 1024 * 1024, messages: {} }),
        (_req, res) => { res.json({ urls: res.locals.uploadedImages }); });
    app.post('/media', receiveImages({ field: 'photos', folder: 'chats', maxFiles: 1, maxBytes: 8 * 1024 * 1024, maxVideoBytes: 1024 * 1024, messages: {} }),
        (_req, res) => { res.json({ urls: res.locals.uploadedImages }); });
    await new Promise<void>((ok) => { server = app.listen(0, '127.0.0.1', () => ok()); });
    const address = server.address();
    base = `http://127.0.0.1:${typeof address === 'object' && address ? address.port : 0}`;
});

after(() => new Promise<void>((ok) => server.close(() => ok())));

// A 3000x2000 phone photo taken sideways (EXIF orientation 6: shown rotated
// 90 degrees) with the phone model and a GPS position in its EXIF.
const phonePhoto = () => sharp({ create: { width: 3000, height: 2000, channels: 3, background: '#4a7c2a' } })
    .composite([{ input: { create: { width: 600, height: 400, channels: 3, background: '#d8b04a' } }, left: 0, top: 0 }])
    .withExif({
        IFD0: { Make: 'TestPhone', Model: 'Farm Cam 9' },
        IFD3: { GPSLatitudeRef: 'N', GPSLatitude: '15/1 29/1 0/1', GPSLongitudeRef: 'E', GPSLongitude: '120/1 58/1 0/1' },
    })
    .withMetadata({ orientation: 6 })
    .jpeg({ quality: 90 })
    .toBuffer();

const asText = (data: Buffer) => data.toString('latin1');

// The tags of an EXIF block's first directory (sharp's metadata().exif:
// "Exif\0\0" then a TIFF header). 0x8825 points at the GPS directory.
const exifTags = (exif: Buffer): number[] => {
    const tiff = exif.subarray(6);
    const little = asText(tiff.subarray(0, 2)) === 'II';
    const u16 = (at: number) => (little ? tiff.readUInt16LE(at) : tiff.readUInt16BE(at));
    const first = little ? tiff.readUInt32LE(4) : tiff.readUInt32BE(4);
    return Array.from({ length: u16(first) }, (_, i) => u16(first + 2 + i * 12));
};
const GPS_DIRECTORY = 0x8825;

test('the test photo really carries GPS, the phone model and a sideways orientation', async () => {
    const input = await phonePhoto();
    const meta = await sharp(input).metadata();
    assert.equal(meta.orientation, 6);
    assert.ok(meta.exif && asText(meta.exif).includes('Farm Cam 9'));
    assert.ok(asText(meta.exif!).includes('TestPhone'));
    assert.ok(exifTags(meta.exif!).includes(GPS_DIRECTORY), 'no GPS directory in the test photo');
});

test('a phone photo comes out an upright WebP, 1600 px on its longest side, with no EXIF at all', async () => {
    const input = await phonePhoto();
    const output = await optimizeImage(input);
    const meta = await sharp(output).metadata();
    assert.equal(meta.format, 'webp');
    // Turned upright: the 3000x2000 landscape is shown 2000 wide by 3000 tall.
    assert.deepEqual([meta.width, meta.height], [1067, 1600]);
    assert.equal(meta.exif, undefined);
    assert.equal(meta.orientation, undefined);
    assert.equal(meta.icc, undefined);
    for (const trace of ['Farm Cam 9', 'TestPhone', 'Exif']) assert.ok(!asText(output).includes(trace), `${trace} survived`);
    assert.ok(output.length < input.length / 3, `${output.length} vs ${input.length}`);
    // The yellow corner was the top-left of the sideways original; upright, it is top-right.
    const { data } = await sharp(output).extract({ left: 1000, top: 10, width: 1, height: 1 }).raw().toBuffer({ resolveWithObject: true });
    assert.ok(data[0] > 180 && data[1] > 140, `expected yellow, got ${[...data]}`);
});

test('a small PNG keeps its size and its transparency', async () => {
    const png = await sharp({ create: { width: 200, height: 100, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } } }).png().toBuffer();
    const meta = await sharp(await optimizeImage(png)).metadata();
    assert.deepEqual([meta.format, meta.width, meta.height, meta.hasAlpha], ['webp', 200, 100, true]);
});

test('a WebP is re-encoded too, so its metadata goes', async () => {
    const webp = await sharp({ create: { width: 800, height: 600, channels: 3, background: '#336699' } })
        .withExif({ IFD0: { Model: 'Farm Cam 9' } }).webp().toBuffer();
    assert.ok(asText(webp).includes('Farm Cam 9'));
    assert.ok(!asText(await optimizeImage(webp)).includes('Farm Cam 9'));
});

test('a broken photo is refused as unreadable', async () => {
    const broken = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(200, 0x41)]);
    await assert.rejects(optimizeImage(broken), (error: unknown) =>
        error instanceof UnreadableImageError && error.status === 400 && /could not be read/.test(error.message));
});

// A real, valid PNG whose header says 10000x10000 (100 megapixels) in a few
// hundred bytes: refused from the header, before it is decoded.
const pngChunk = (type: string, body: Buffer) => {
    const length = Buffer.alloc(4);
    length.writeUInt32BE(body.length);
    const typed = Buffer.concat([Buffer.from(type, 'latin1'), body]);
    const crc = Buffer.alloc(4);
    crc.writeUInt32BE(crc32(typed));
    return Buffer.concat([length, typed, crc]);
};
const hugePng = () => {
    const header = Buffer.alloc(13);
    header.writeUInt32BE(10_000, 0);
    header.writeUInt32BE(10_000, 4);
    header[8] = 1; // 1-bit grayscale keeps the compressed rows tiny
    const row = Buffer.alloc(1 + 1250); // filter byte + 10000 bits
    return Buffer.concat([
        Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
        pngChunk('IHDR', header),
        pngChunk('IDAT', deflateSync(Buffer.concat(Array.from({ length: 10_000 }, () => row)))),
        pngChunk('IEND', Buffer.alloc(0)),
    ]);
};

test('a picture past 50 megapixels is refused from its header', async () => {
    const bomb = hugePng();
    assert.ok(bomb.length < 100_000, `${bomb.length} bytes`);
    await assert.rejects(optimizeImage(bomb), (error: unknown) =>
        error instanceof UnreadableImageError && /too large/.test(error.message));
});

const upload = async (path: string, files: Array<{ data: Buffer; name: string; type: string }>) => {
    const form = new FormData();
    for (const file of files) form.append('photos', new Blob([new Uint8Array(file.data)], { type: file.type }), file.name);
    const response = await fetch(base + path, { method: 'POST', body: form });
    return { status: response.status, json: await response.json() as Record<string, unknown> };
};

test('an upload stores WebPs under .webp keys, in order, with no metadata', async () => {
    sent.length = 0;
    const photo = await phonePhoto();
    const png = await sharp({ create: { width: 300, height: 300, channels: 3, background: '#aa3311' } }).png().toBuffer();
    const result = await upload('/photos', [
        { data: photo, name: 'IMG_0001.jpg', type: 'image/jpeg' },
        { data: png, name: 'shot.png', type: 'image/png' },
    ]);
    assert.equal(result.status, 200);
    const urls = result.json.urls as string[];
    assert.equal(urls.length, 2);
    assert.ok(urls.every((url) => /\/products\/[0-9a-f-]{36}\.webp$/.test(url)), urls.join(' '));
    assert.equal(sent.length, 2);
    for (const put of sent) {
        assert.equal(put.ContentType, 'image/webp');
        assert.ok(put.Key.endsWith('.webp'));
        assert.equal((await sharp(put.Body).metadata()).exif, undefined);
    }
    // Same order as sent: the 1600 px photo first, the 300 px PNG second.
    const sizes = await Promise.all(urls.map((url) => sent.find((put) => url.endsWith(put.Key))!.Body).map(async (body) => (await sharp(body).metadata()).width));
    assert.deepEqual(sizes, [1067, 300]);
});

test('an upload with an unreadable photo stores nothing and says why', async () => {
    sent.length = 0;
    const good = await sharp({ create: { width: 50, height: 50, channels: 3, background: '#000' } }).jpeg().toBuffer();
    const broken = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(200, 0x41)]);
    const result = await upload('/photos', [
        { data: good, name: 'a.jpg', type: 'image/jpeg' },
        { data: broken, name: 'b.jpg', type: 'image/jpeg' },
    ]);
    assert.equal(result.status, 400);
    assert.match(String(result.json.message), /could not be read/);
    assert.equal(sent.length, 0);
});

test('a video goes up exactly as sent', async () => {
    sent.length = 0;
    const mp4 = Buffer.concat([Buffer.from([0, 0, 0, 0x18]), Buffer.from('ftypisom', 'latin1'), Buffer.alloc(64, 7)]);
    const result = await upload('/media', [{ data: mp4, name: 'clip.mp4', type: 'video/mp4' }]);
    assert.equal(result.status, 200);
    assert.equal(sent.length, 1);
    assert.equal(sent[0].ContentType, 'video/mp4');
    assert.ok(sent[0].Key.endsWith('.mp4'));
    assert.ok(Buffer.from(sent[0].Body).equals(mp4));
});
