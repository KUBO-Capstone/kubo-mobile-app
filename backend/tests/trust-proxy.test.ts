import { after, before, test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import type { AddressInfo } from "node:net";
import type { Server } from "node:http";

// TRUST_PROXY (app.ts) with the real app: which address the per-IP limits
// count a request under. Two proxies here, as an example of a CDN in front of
// a host's own load balancer.
const PHONE = '203.0.113.7';
const OTHER_PHONE = '203.0.113.8';
const CDN = '198.51.100.20';

let server: Server;
let base: string;

before(async () => {
    process.env.AUTH_SECRET = 'trust-proxy-test-secret-at-least-32-chars';
    // Never connected to: the page asked for below needs no database or AWS.
    Object.assign(process.env, {
        PGHOST: '127.0.0.1', PGPORT: '1', PGDATABASE: 'none', PGUSER: 'none', PGPASSWORD: 'none', PGSSLMODE: 'disable',
        AWS_REGION: 'ap-southeast-1', S3_BUCKET: 'none', DDB_MESSAGES_TABLE: 'none',
    });
    process.env.TRUST_PROXY = '2';
    const { default: app } = await import("../src/app");
    await new Promise<void>((ok) => { server = app.listen(0, '127.0.0.1', () => ok()); });
    base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
});

after(() => new Promise<void>((ok) => server.close(() => ok())));

/** The key the server counted the request under: RateLimit-Policy carries a short hash of it. */
const countedAs = async (forwardedFor: string): Promise<string | undefined> => {
    const response = await fetch(`${base}/legal/privacy`, { headers: { 'x-forwarded-for': forwardedFor } });
    assert.equal(response.status, 200);
    return /pk=:([^:]+):/.exec(response.headers.get('ratelimit-policy') ?? '')?.[1];
};
const keyOf = (address: string): string =>
    Buffer.from(createHash('sha256').update(address).digest('hex').slice(0, 12)).toString('base64');

test('a request is counted under the phone\'s address, not a proxy\'s', async () => {
    assert.equal(await countedAs(`${PHONE}, ${CDN}`), keyOf(PHONE));
    assert.equal(await countedAs(`${OTHER_PHONE}, ${CDN}`), keyOf(OTHER_PHONE));
});

test('the same phone is counted together whichever proxy it came through', async () => {
    assert.equal(await countedAs(`${PHONE}, ${CDN}`), await countedAs(`${PHONE}, 198.51.100.99`));
});

test('an address the client made up is ignored', async () => {
    // The proxies add the real address after whatever the client sent.
    assert.equal(await countedAs(`1.2.3.4, ${PHONE}, ${CDN}`), keyOf(PHONE));
});
