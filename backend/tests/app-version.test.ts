import { after, before, test } from "node:test";
import assert from "node:assert/strict";
import type { AddressInfo } from "node:net";
import type { Server } from "node:http";
import { readAppRelease } from "#config/app-release";

test('a release needs both the version and the APK key, each in its form', () => {
    assert.deepEqual(readAppRelease({}), { release: null });
    assert.match(readAppRelease({ APP_APK_KEY: 'app/kubo.apk' }).problem ?? '', /APP_LATEST_VERSION/);
    assert.match(readAppRelease({ APP_LATEST_VERSION: '1.0.1' }).problem ?? '', /APP_LATEST_VERSION/);
    assert.match(readAppRelease({ APP_LATEST_VERSION: '1.0.1+2' }).problem ?? '', /APP_APK_KEY/);
    // Only the app/ folder, so these settings cannot hand out a user's photo.
    assert.match(readAppRelease({ APP_LATEST_VERSION: '1.0.1+2', APP_APK_KEY: 'profiles/a.apk' }).problem ?? '', /APP_APK_KEY/);
    assert.match(readAppRelease({ APP_LATEST_VERSION: '1.0.1+2', APP_APK_KEY: 'app/../x.apk' }).problem ?? '', /APP_APK_KEY/);

    assert.deepEqual(readAppRelease({ APP_LATEST_VERSION: ' 1.0.1+2 ', APP_APK_KEY: 'app/kubo-1.0.1-2.apk' }), {
        release: { version: '1.0.1', build: 2, minimumBuild: 0, notes: '', apkKey: 'app/kubo-1.0.1-2.apk' },
    });
});

test('the minimum build is never above the latest, so the latest always passes', () => {
    const release = (minimum: string) =>
        readAppRelease({ APP_LATEST_VERSION: '1.2.0+7', APP_APK_KEY: 'app/k.apk', APP_MINIMUM_BUILD: minimum }).release;
    assert.equal(release('5')?.minimumBuild, 5);
    assert.equal(release('9')?.minimumBuild, 7);
    assert.equal(release('abc')?.minimumBuild, 0);
    assert.equal(release('-1')?.minimumBuild, 0);
});

let server: Server;
let base: string;

before(async () => {
    // Signing a link is done here with these keys; S3 is never called.
    process.env.AWS_REGION = 'ap-southeast-1';
    process.env.S3_BUCKET = 'kubo-test-bucket';
    process.env.AWS_ACCESS_KEY_ID = 'AKIAIOSFODNN7EXAMPLE';
    process.env.AWS_SECRET_ACCESS_KEY = 'wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY';
    const { getAppVersion, downloadApp } = await import("#controllers/app-version.controller");
    const express = (await import("express")).default;
    const app = express();
    app.get('/api/app/version', getAppVersion);
    app.get('/app/download', downloadApp);
    await new Promise<void>((ok) => { server = app.listen(0, '127.0.0.1', () => ok()); });
    base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
});

after(() => new Promise<void>((ok) => server.close(() => ok())));

const withRelease = async (env: Record<string, string>, run: () => Promise<void>) => {
    Object.assign(process.env, env);
    try {
        await run();
    } finally {
        for (const key of Object.keys(env)) delete process.env[key];
    }
};

test('with no release set, the app is told there is none and the download is a 404', async () => {
    const response = await fetch(`${base}/api/app/version`);
    assert.deepEqual(await response.json(), { success: true, data: null });
    assert.equal((await fetch(`${base}/app/download`, { redirect: 'manual' })).status, 404);
});

test('the app gets the latest version and a signed link that downloads it as kubo.apk', async () => {
    await withRelease({
        APP_LATEST_VERSION: '1.0.1+2',
        APP_APK_KEY: 'app/kubo-1.0.1-2.apk',
        APP_MINIMUM_BUILD: '1',
        APP_RELEASE_NOTES: 'Clearer message when the server is starting.',
    }, async () => {
        const response = await fetch(`${base}/api/app/version`);
        assert.equal(response.headers.get('cache-control'), 'no-store');
        const { data } = await response.json() as { data: Record<string, unknown> };
        assert.equal(data.version, '1.0.1');
        assert.equal(data.build, 2);
        assert.equal(data.minimumBuild, 1);
        assert.equal(data.notes, 'Clearer message when the server is starting.');
        const url = new URL(String(data.downloadUrl));
        assert.equal(url.host, 'kubo-test-bucket.s3.ap-southeast-1.amazonaws.com');
        assert.equal(url.pathname, '/app/kubo-1.0.1-2.apk');
        assert.equal(url.searchParams.get('X-Amz-Expires'), '3600');
        assert.equal(url.searchParams.get('response-content-type'), 'application/vnd.android.package-archive');
        assert.equal(url.searchParams.get('response-content-disposition'), 'attachment; filename="kubo.apk"');

        const download = await fetch(`${base}/app/download`, { redirect: 'manual' });
        assert.equal(download.status, 302);
        assert.equal(new URL(download.headers.get('location') ?? '').pathname, '/app/kubo-1.0.1-2.apk');
    });
});
