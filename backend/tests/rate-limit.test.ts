import { after, before, test } from "node:test";
import assert from "node:assert/strict";
import type { AddressInfo } from "node:net";
import type { Server } from "node:http";

type Limits = typeof import("#middleware/rateLimiter");
let limits: Limits;
let signToken: typeof import("#utils/token")['signToken'];
let server: Server;
let base: string;

before(async () => {
    // Small limits so the tests reach them quickly; read when the module loads.
    process.env.AUTH_SECRET ??= 'rate-limit-test-secret';
    process.env.RATE_LIMIT_IP_PER_MINUTE = '40';
    process.env.RATE_LIMIT_USER_PER_MINUTE = '3';
    process.env.RATE_LIMIT_LOGIN_PER_ACCOUNT = '4';
    process.env.RATE_LIMIT_LOGIN_PER_IP = '1000';
    limits = await import("#middleware/rateLimiter");
    ({ signToken } = await import("#utils/token"));
    const express = (await import("express")).default;

    const app = express();
    app.use(limits.ipLimiter, limits.userLimiter);
    app.use(express.json());
    app.get('/ping', (_req, res) => { res.json({ ok: true }); });
    // Stands in for the real login: the password "right" succeeds.
    app.post('/login', limits.loginIpLimiter, limits.loginAccountLimiter, (req, res) => {
        res.status(req.body.password === 'right' ? 200 : 401).json({});
    });
    await new Promise<void>((ok) => { server = app.listen(0, '127.0.0.1', ok); });
    base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
});

after(() => new Promise<void>((ok) => server.close(() => ok())));

const get = (token?: string) => fetch(`${base}/ping`, { headers: token ? { authorization: `Bearer ${token}` } : {} });
const login = (email: string, password: string) => fetch(`${base}/login`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ email, password }),
});

test('each signed-in account has its own per-minute budget', async () => {
    const alice = signToken(1, 'consumer');
    const bob = signToken(2, 'consumer');
    for (let i = 0; i < 3; i++) assert.equal((await get(alice)).status, 200);
    const limited = await get(alice);
    assert.equal(limited.status, 429);
    assert.deepEqual(await limited.json(), { success: false, message: 'Too many requests. Please wait a moment and try again.' });
    assert.ok(Number(limited.headers.get('retry-after')) > 0, 'a 429 says how long to wait');
    // Bob, on the same IP, is unaffected.
    assert.equal((await get(bob)).status, 200);
});

test('a forged token gets no per-account budget, only the IP one', async () => {
    const forged = `${Buffer.from(JSON.stringify({ sub: 3, role: 'admin', exp: 9e9 })).toString('base64url')}.AAAA`;
    for (let i = 0; i < 5; i++) assert.equal((await get(forged)).status, 200);
});

test('wrong passwords for one account are cut off; email case does not reset the count', async () => {
    for (let i = 0; i < 4; i++) assert.equal((await login(i % 2 ? 'Victim@Example.com' : 'victim@example.com ', 'wrong')).status, 401);
    const limited = await login('victim@example.com', 'right');
    assert.equal(limited.status, 429);
    assert.match((await limited.json()).message, /Too many sign-in attempts/);
    // Other accounts can still sign in.
    assert.equal((await login('someone@example.com', 'right')).status, 200);
});

test('successful sign-ins do not use up the account budget', async () => {
    for (let i = 0; i < 8; i++) assert.equal((await login('regular@example.com', 'right')).status, 200);
});

test('the per-IP ceiling covers every request, signed in or not', async () => {
    const statuses: number[] = [];
    for (let i = 0; i < 45; i++) statuses.push((await get()).status);
    assert.ok(statuses.includes(429), 'the IP limit is reached');
});

test('socket handshakes are limited per account per minute', () => {
    const t0 = 1_000_000;
    for (let i = 0; i < 30; i++) assert.equal(limits.socketHandshakeAllowed(42, t0 + i), true);
    assert.equal(limits.socketHandshakeAllowed(42, t0 + 31), false);
    assert.equal(limits.socketHandshakeAllowed(43, t0 + 31), true);
    assert.equal(limits.socketHandshakeAllowed(42, t0 + 60_001), true);
});
