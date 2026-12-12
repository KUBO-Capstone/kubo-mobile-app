import { before, test } from "node:test";
import assert from "node:assert/strict";
import { createHmac } from "node:crypto";

type TokenModule = typeof import("#utils/token");
let token: TokenModule;
const SECRET = 'token-test-secret-that-is-long-enough-1234';

before(async () => {
    process.env.AUTH_SECRET = SECRET;
    token = await import("#utils/token");
});

test('a missing, example or short AUTH_SECRET is called out', () => {
    assert.equal(token.authSecretProblem({}), 'AUTH_SECRET is not set');
    assert.equal(token.authSecretProblem({ AUTH_SECRET: '   ' }), 'AUTH_SECRET is not set');
    assert.equal(token.authSecretProblem({ AUTH_SECRET: 'change-me-to-a-long-random-string' }), 'AUTH_SECRET is still the example value');
    assert.equal(token.authSecretProblem({ AUTH_SECRET: 'kubo-dev-secret-change-me' }), 'AUTH_SECRET is still the example value');
    assert.match(token.authSecretProblem({ AUTH_SECRET: 'x'.repeat(31) }) ?? '', /shorter than 32/);
    assert.equal(token.authSecretProblem({ AUTH_SECRET: 'x'.repeat(32) }), undefined);
});

test('the server refuses to start on a weak secret unless in development', (t) => {
    const warn = t.mock.method(console, 'warn', () => undefined);
    assert.throws(() => token.checkAuthSecret({}), /AUTH_SECRET is not set/);
    assert.throws(() => token.checkAuthSecret({ NODE_ENV: 'production', AUTH_SECRET: 'short' }), /shorter than 32/);
    assert.throws(() => token.checkAuthSecret({ NODE_ENV: 'staging' }), /AUTH_SECRET is not set/);
    assert.doesNotThrow(() => token.checkAuthSecret({ NODE_ENV: 'development' }));
    assert.doesNotThrow(() => token.checkAuthSecret({ NODE_ENV: 'test', AUTH_SECRET: 'short' }));
    assert.equal(warn.mock.callCount(), 2, 'development is allowed, but loudly');
    assert.doesNotThrow(() => token.checkAuthSecret({ NODE_ENV: 'production', AUTH_SECRET: 'y'.repeat(40) }));
});

test('a token carries the session version it was issued under', () => {
    const payload = token.verifyToken(token.signToken(7, 'farmer', 3));
    assert.equal(payload?.sub, 7);
    assert.equal(payload?.ver, 3);
});

test('tokens issued before versions existed count as version 0', () => {
    const encoded = Buffer.from(JSON.stringify({ sub: 7, role: 'farmer', exp: Math.floor(Date.now() / 1000) + 60 })).toString('base64url');
    const signature = createHmac('sha256', SECRET).update(encoded).digest('base64url');
    assert.equal(token.verifyToken(`${encoded}.${signature}`)?.ver, 0);
});

test('a token signed with another secret is refused', () => {
    const encoded = Buffer.from(JSON.stringify({ sub: 1, role: 'admin', exp: 9e9, ver: 0 })).toString('base64url');
    const signature = createHmac('sha256', 'kubo-dev-secret-change-me').update(encoded).digest('base64url');
    assert.equal(token.verifyToken(`${encoded}.${signature}`), undefined);
});
