import sharp from "sharp";
import { MAX_CONCURRENT_HASHES } from "#utils/password";

// Every uploaded photo is stored as a WebP no larger than MAX_EDGE on its
// longest side, with nothing but the pixels kept:
//   * Lighter: on the app's own uploads (1600 px wide JPEGs, often 2133 px
//     tall) about 64% smaller, so feeds and chats load faster on mobile data.
//   * No metadata: phone photos carry EXIF, which can hold the GPS position
//     the photo was taken at (often the farm or home), the phone model and
//     the time. sharp writes none of it unless asked. The orientation is
//     applied to the pixels first, so nothing comes out sideways.
// WebP, not AVIF: AVIF is ~40% smaller again, but took ~4x longer to encode
// (about 1 s a photo, measured) and Flutter only shows it on Android 12+ /
// iOS 16+ or with an extra plugin. Flutter shows WebP everywhere.

export const MAX_EDGE = 1600;
export const WEBP_QUALITY = 80;

// A phone photo is 12-50 MP. The pixel count is read from the header before
// anything is decoded, so a small file claiming a huge picture (a
// "decompression bomb") is refused without using the memory.
export const MAX_INPUT_PIXELS = 50_000_000;

// Each upload is a different photo, so sharp's operation cache only holds memory.
sharp.cache(false);

// sharp works on libuv's thread pool, the same one password hashing uses
// (utils/password.ts takes all but one of its threads). One conversion at a
// time takes the remaining thread, and libvips spreads that one photo over
// the CPU cores itself. Uploads waiting here are already bounded by
// receiveImages' memory budget.
const threadPoolSize = Number(process.env.UV_THREADPOOL_SIZE) || 4;
export const MAX_CONCURRENT_CONVERSIONS = Math.max(1, threadPoolSize - MAX_CONCURRENT_HASHES);

let running = 0;
const waiting: Array<() => void> = [];

async function withConversionSlot<T>(work: () => Promise<T>): Promise<T> {
    if (running >= MAX_CONCURRENT_CONVERSIONS) {
        // A finishing conversion hands its slot straight to the next in line.
        await new Promise<void>((resolve) => waiting.push(resolve));
    } else {
        running++;
    }
    try {
        return await work();
    } finally {
        const next = waiting.shift();
        if (next) next();
        else running--;
    }
}

/** A photo that passed the format check but could not be read or is too big in pixels. */
export class UnreadableImageError extends Error {
    readonly status = 400;
}

export const webpType = { extension: '.webp', contentType: 'image/webp' } as const;

/**
 * The stored form of an uploaded photo (already checked to be a still JPEG,
 * PNG or WebP): upright, at most MAX_EDGE px on its longest side (never
 * enlarged), WebP, without metadata. Transparency is kept.
 */
export const optimizeImage = (data: Buffer): Promise<Buffer> => withConversionSlot(async () => {
    try {
        return await sharp(data, { limitInputPixels: MAX_INPUT_PIXELS, failOn: 'error' })
            .rotate()
            .resize({ width: MAX_EDGE, height: MAX_EDGE, fit: 'inside', withoutEnlargement: true })
            .webp({ quality: WEBP_QUALITY })
            .toBuffer();
    } catch (error) {
        const message = error instanceof Error ? error.message : String(error);
        throw new UnreadableImageError(/pixel limit/i.test(message)
            ? 'This photo is too large. Please choose a smaller one.'
            : 'This photo could not be read. Please choose another one.');
    }
});
